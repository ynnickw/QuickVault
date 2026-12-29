import XCTest
@testable import QuickVaultCore

private actor ProtonFixtureRunner: CommandRunning {
    nonisolated let isInstalled = true
    private let outputs: [Data]
    private(set) var calls: [[String]] = []
    private let duringView: @Sendable () throws -> Void
    init(_ outputs: [String], duringView: @escaping @Sendable () throws -> Void = {}) {
        self.outputs = outputs.map { Data($0.utf8) }
        self.duringView = duringView
    }
    func run(_ arguments: [String], maximumBytes: Int) async throws -> Data {
        let index = calls.count
        calls.append(arguments)
        if arguments.starts(with: ["item", "view"]) { try duringView() }
        guard outputs.indices.contains(index) else { throw ProviderError.commandFailed }
        return outputs[index]
    }
}

final class ProtonPassTests: XCTestCase {
    private let info = #"{"id":"person1","username":"example","email":"demo@example.invalid","session_has_lock":false}"#
    private let vaults = #"{"vaults":[{"name":"Work","share_id":"share_A=","vault_id":"vault1"}]}"#
    private let logins = """
    {"items":[
      {"id":"item_1=","share_id":"share_A=","vault_id":"vault1","title":"Example","state":"Active","item_type":"login","flags":["Pinned"],"content":{"secret":"ignored"}},
      {"id":"bad","share_id":"unrelated","vault_id":"vault1","title":"Foreign","state":"Active","item_type":"login","flags":[]},
      {"id":"trashed","share_id":"share_A=","vault_id":"vault1","title":"Archived","state":"Trashed","item_type":"login","flags":[]},
      {"id":"note","share_id":"share_A=","vault_id":"vault1","title":"Note","state":"Active","item_type":"note","flags":[]}
    ]}
    """
    private let switched = #"{"id":"person2","email":"other@example.invalid"}"#

    func testLiveContractWithMetadataOnlyAndExactCopy() async throws {
        let runner = ProtonFixtureRunner([info, info, vaults, logins, info, info, "  synthetic\r\n", info])
        let provider = ProtonPassProvider(runner: runner)
        let accounts = try await provider.accounts()
        let items = try await provider.items(account: accounts[0])
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(items[0].domains.isEmpty)
        XCTAssertTrue(items[0].favorite)
        XCTAssertEqual(items[0].fields, [.password, .username, .email])
        let value = try await provider.value(.email, for: items[0])
        XCTAssertEqual(value, "  synthetic\r")
        let calls = await runner.calls
        XCTAssertEqual(calls, [
            ["info", "--output", "json"], ["info", "--output", "json"],
            ["vault", "list", "--output", "json"],
            ["item", "list", "--share-id=share_A=", "--filter-type", "login", "--filter-state", "active", "--output", "json"],
            ["info", "--output", "json"], ["info", "--output", "json"],
            ["item", "view", "--share-id=share_A=", "--item-id=item_1=", "--field", "email", "--output", "human"],
            ["info", "--output", "json"]
        ])
    }

    func testInitialDiscoveryReusesFirstCheckAndRejectsAccountSwitch() async throws {
        let runner = ProtonFixtureRunner([info, vaults, logins, switched])
        let provider = ProtonPassProvider(runner: runner)
        let accounts = try await provider.accounts()
        XCTAssertTrue(accounts[0].canResumeCatalogue)
        do {
            _ = try await provider.initialItems(account: accounts[0])
            XCTFail("Session changed during initial load")
        } catch {
            XCTAssertEqual(error as? ProviderError, .accountChanged)
        }
        let calls = await runner.calls
        XCTAssertEqual(calls.map { $0[0] }, ["info", "vault", "item", "info"])
    }

    func testLockedSessionRequiresFullReload() async throws {
        let runner = ProtonFixtureRunner([#"{"id":"test","session_has_lock":true}"#])
        let accounts = try await ProtonPassProvider(runner: runner).accounts()
        XCTAssertFalse(accounts[0].canResumeCatalogue)
    }

    func testSessionChangeRejectedBeforeRead() async throws {
        let runner = ProtonFixtureRunner([switched])
        let provider = ProtonPassProvider(runner: runner)
        let account = ProviderAccount(providerID: "protonpass", accountID: "person1", label: "Example")
        let item = VaultItem(account: account, vaultID: "share_A=", vaultName: "Work", itemID: "item1", title: "Demo")
        do { _ = try await provider.value(.password, for: item); XCTFail("Expected changed account rejection") }
        catch { XCTAssertEqual(error as? ProviderError, .accountChanged) }
        let calls = await runner.calls
        XCTAssertEqual(calls, [["info", "--output", "json"]])
    }

    private func fixtureSession() throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("synthetic".utf8).write(to: file, options: .atomic)
        addTeardownBlock { try FileManager.default.removeItem(at: file) }
        return file
    }

    func testStableVerifiedSessionOnlyRequestsSelectedField() async throws {
        let file = try fixtureSession()
        let runner = ProtonFixtureRunner([info, vaults, logins, info, "  sample \n", "other\n"])
        let provider = ProtonPassProvider(runner: runner, sessionFile: file)
        let account = try await provider.accounts()[0]
        let item = try await provider.initialItems(account: account)[0]
        XCTAssertTrue(provider.canReuseClipboard(for: account))
        let first = try await provider.value(.password, for: item)
        let second = try await provider.value(.password, for: item)
        XCTAssertEqual(first, "  sample ")
        XCTAssertEqual(second, "other")
        let calls = await runner.calls
        XCTAssertEqual(calls.map { $0[0] }, ["info", "vault", "item", "info", "item", "item"])
        XCTAssertTrue(calls.suffix(2).allSatisfy { $0.contains("password") && $0.contains("--item-id=item_1=") })
    }

    func testReplacedSessionRequiresLiveCheckBeforeField() async throws {
        let file = try fixtureSession()
        let runner = ProtonFixtureRunner([info, switched])
        let provider = ProtonPassProvider(runner: runner, sessionFile: file)
        let account = try await provider.accounts()[0]
        let item = VaultItem(account: account, vaultID: "share_A=", vaultName: "Work", itemID: "item1", title: "Demo")
        try Data("different".utf8).write(to: file, options: .atomic)
        XCTAssertFalse(provider.canReuseClipboard(for: account))
        do { _ = try await provider.value(.password, for: item); XCTFail("Expected changed account rejection") }
        catch { XCTAssertEqual(error as? ProviderError, .accountChanged) }
        let calls = await runner.calls
        XCTAssertEqual(calls.map { $0[0] }, ["info", "info"])
    }

    func testSessionReplacedDuringReadDiscardsResult() async throws {
        let file = try fixtureSession()
        let runner = ProtonFixtureRunner([info, "ignored\n"]) {
            try Data("different".utf8).write(to: file, options: .atomic)
        }
        let provider = ProtonPassProvider(runner: runner, sessionFile: file)
        let account = try await provider.accounts()[0]
        let item = VaultItem(account: account, vaultID: "share_A=", vaultName: "Work", itemID: "item1", title: "Demo")
        do { _ = try await provider.value(.password, for: item); XCTFail("Expected changed session rejection") }
        catch { XCTAssertEqual(error as? ProviderError, .accountChanged) }
    }

    func testCLILockKeepsBothLiveChecksEvenWithStableFile() async throws {
        let file = try fixtureSession()
        let locked = #"{"id":"person1","session_has_lock":true}"#
        let runner = ProtonFixtureRunner([locked, locked, "test", locked])
        let provider = ProtonPassProvider(runner: runner, sessionFile: file)
        let account = try await provider.accounts()[0]
        XCTAssertFalse(provider.canReuseClipboard(for: account))
        let item = VaultItem(account: account, vaultID: "share_A=", vaultName: "Work", itemID: "item1", title: "Demo")
        _ = try await provider.value(.password, for: item)
        let calls = await runner.calls
        XCTAssertEqual(calls.map { $0[0] }, ["info", "info", "item", "info"])
    }

    func testSessionChangeRejectedAfterRead() async throws {
        let runner = ProtonFixtureRunner([info, "synthetic\n", switched])
        let provider = ProtonPassProvider(runner: runner)
        let account = ProviderAccount(providerID: "protonpass", accountID: "person1", label: "Example")
        let item = VaultItem(account: account, vaultID: "share_A=", vaultName: "Work", itemID: "item1", title: "Demo")
        do { _ = try await provider.value(.password, for: item); XCTFail("Expected changed account rejection") }
        catch { XCTAssertEqual(error as? ProviderError, .accountChanged) }
    }

    func testWrongProviderAndMalformedIDRejected() async throws {
        let runner = ProtonFixtureRunner([])
        let provider = ProtonPassProvider(runner: runner)
        let account = ProviderAccount(providerID: "onepassword", accountID: "person1", label: "Example")
        let item = VaultItem(account: account, vaultID: "share1", vaultName: "Work", itemID: "item1", title: "Demo")
        do { _ = try await provider.value(.password, for: item); XCTFail("Foreign provider accepted") }
        catch { XCTAssertEqual(error as? ProviderError, .invalidIdentifier) }
        let correct = ProviderAccount(providerID: "protonpass", accountID: "person1", label: "Example")
        let malformed = VaultItem(account: correct, vaultID: "--bad/argument", vaultName: "Work", itemID: "item1", title: "Demo")
        do { _ = try await provider.value(.password, for: malformed); XCTFail("Malformed ID accepted") }
        catch { XCTAssertEqual(error as? ProviderError, .invalidIdentifier) }
        let calls = await runner.calls
        XCTAssertTrue(calls.isEmpty)
    }

    /// Opt-in metadata-only acceptance on a developer's already signed-in CLI.
    /// Do not print titles, accounts, identifiers or any actual secret values.
    func testLiveProtonMetadataIfRequested() async throws {
        guard ProcessInfo.processInfo.environment["QUICKVAULT_LIVE_PROTON"] == "1" else {
            throw XCTSkip("Optional already-authenticated Proton Pass integration not requested")
        }
        let provider = ProtonPassProvider()
        XCTAssertTrue(provider.isInstalled)
        let accounts = try await provider.accounts()
        XCTAssertEqual(accounts.count, 1)
        let items = try await provider.initialItems(account: accounts[0])
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        print("Session eligible for instant copies: \(provider.canReuseClipboard(for: accounts[0]))")
        print("Live Proton metadata: \(items.count) active logins across \(Set(items.map(\.vaultID)).count) non-empty vaults.")
    }
}
