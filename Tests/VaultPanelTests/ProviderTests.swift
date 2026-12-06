import XCTest
@testable import VaultPanelCore

private actor FixtureRunner: CommandRunning {
    nonisolated let isInstalled = true
    private let outputs: [Data]
    private(set) var calls: [[String]] = []
    init(_ outputs: [String]) { self.outputs = outputs.map { Data($0.utf8) } }
    func run(_ arguments: [String], maximumBytes: Int) async throws -> Data {
        let index = calls.count
        calls.append(arguments)
        guard outputs.indices.contains(index) else { throw ProviderError.commandFailed }
        return outputs[index]
    }
}

final class ProviderTests: XCTestCase {
    private let accountsJSON = """
    [{"account_uuid":"account1","user_uuid":"user1","url":"example.1password.com","email":"demo@example.invalid"}]
    """
    private let itemsJSON = """
    [
      {"id":"item1","title":"GitHub","category":"LOGIN","vault":{"id":"vault1","name":"Work"},"favorite":true,"urls":[{"href":"https://github.example.invalid/login?private=demo"},{"href":"https://github.example.invalid/other"}],"additional_information":"ignore-me"},
      {"id":"item2","title":"GitHub","category":"LOGIN","vault":{"id":"vault2","name":"Personal"},"favorite":false,"urls":[]},
      {"id":"item3","title":"Example PIN","category":"PASSWORD","vault":{"id":"vault2","name":"Personal"}},
      {"id":"item4","title":"Unrelated","category":"SECURE_NOTE","vault":{"id":"vault1","name":"Work"}},
      {"id":"../invalid","title":"Invalid","category":"LOGIN","vault":{"id":"vault1","name":"Work"}}
    ]
    """
    func testProviderCatalogueAndSingleFieldScope() async throws {
        let runner = FixtureRunner([accountsJSON, itemsJSON, "  sample only \n"])
        let provider = OnePasswordProvider(runner: runner)
        let accounts = try await provider.accounts()
        XCTAssertEqual(accounts.count, 1)
        XCTAssertEqual(accounts[0].accountID, "user1")
        let items = try await provider.items(account: accounts[0])
        XCTAssertEqual(items.count, 3)
        XCTAssertEqual(items[0].domains, ["github.example.invalid"])
        XCTAssertNotEqual(items[0].id, items[1].id)
        XCTAssertEqual(items[2].fields, [.password])
        let copied = try await provider.value(.password, for: items[0])
        XCTAssertEqual(copied, "  sample only \n")
        let calls = await runner.calls
        XCTAssertEqual(calls, [
            ["account", "list", "--format=json"],
            ["item", "list", "--categories=Login,Password", "--format=json", "--account=user1"],
            ["read", "op://vault1/item1/password", "--no-newline", "--account=user1"]
        ])
    }

    func testInvalidIDsAndForeignAccountsFailBeforeExecuting() async throws {
        let runner = FixtureRunner([])
        let provider = OnePasswordProvider(runner: runner)
        let account = ProviderAccount(providerID: "other", accountID: "user1", label: "Other")
        do { _ = try await provider.items(account: account); XCTFail("Foreign account accepted") }
        catch { XCTAssertEqual(error as? ProviderError, .invalidIdentifier) }
        let item = VaultItem(account: ProviderAccount(providerID: "onepassword", accountID: "user1", label: "Demo"),
                             vaultID: "bad/argument", vaultName: "Demo", itemID: "item1", title: "Demo")
        do { _ = try await provider.value(.password, for: item); XCTFail("Malformed ID accepted") }
        catch { XCTAssertEqual(error as? ProviderError, .invalidIdentifier) }
        let calls = await runner.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testEmptyAccountsAndMalformedOutput() async throws {
        let provider = OnePasswordProvider(runner: FixtureRunner(["[]", "not json"]))
        do { _ = try await provider.accounts(); XCTFail("Expected no accounts") }
        catch { XCTAssertEqual(error as? ProviderError, .noAccounts) }
        do { _ = try await provider.accounts(); XCTFail("Expected invalid data") }
        catch { XCTAssertEqual(error as? ProviderError, .invalidResponse) }
    }

    func testSearchAcrossTitlesHostsAndVaults() async throws {
        let provider = OnePasswordProvider(runner: FixtureRunner([accountsJSON, itemsJSON]))
        let accounts = try await provider.accounts()
        let items = try await provider.items(account: accounts[0])
        XCTAssertEqual(ItemSearch.filter(items, query: "GItHub WORK").map(\.itemID), ["item1"])
        XCTAssertEqual(ItemSearch.filter(items, query: "github.example").map(\.itemID), ["item1"])
        XCTAssertEqual(ItemSearch.filter(items, query: "github", vaultID: "vault2").map(\.itemID), ["item2"])
        XCTAssertEqual(ItemSearch.filter(items, query: "", favoritesOnly: true).map(\.itemID), ["item1"])
        XCTAssertTrue(ItemSearch.filter(items, query: "ignore-me").isEmpty)
    }

    func testRegistryUsesProviderIdentity() {
        let registry = ProviderRegistry([OnePasswordProvider(runner: FixtureRunner([]))])
        XCTAssertEqual(registry.provider(id: "onepassword")?.descriptor.name, "1Password")
        XCTAssertNil(registry.provider(id: "unknown"))
    }
}

final class CommandRunnerTests: XCTestCase {
    func testSignedAppleUtilityAndBoundedOutput() async throws {
        let runner = SignedCommandRunner(paths: ["/usr/bin/printf"], requirement: "anchor apple")
        let output = try await runner.run(["%s", "fixture"], maximumBytes: 64)
        XCTAssertEqual(String(data: output, encoding: .utf8), "fixture")
        do { _ = try await runner.run(["%s", "fixture"], maximumBytes: 2); XCTFail("Size limit ignored") }
        catch { XCTAssertEqual(error as? ProviderError, .outputTooLarge) }
    }

    func testUntrustedExecutableRejected() async throws {
        let runner = SignedCommandRunner(paths: ["/usr/bin/printf"], requirement: OnePasswordProvider.signatureRequirement)
        do { _ = try await runner.run(["fixture"], maximumBytes: 64); XCTFail("Signature accepted") }
        catch { XCTAssertEqual(error as? ProviderError, .untrustedBinary) }
    }

    func testTimeoutAndCancellation() async throws {
        let runner = SignedCommandRunner(paths: ["/bin/sleep"], requirement: "anchor apple", timeout: 0.1)
        do { _ = try await runner.run(["3"], maximumBytes: 64); XCTFail("Timeout ignored") }
        catch { XCTAssertEqual(error as? ProviderError, .timedOut) }
        let longer = SignedCommandRunner(paths: ["/bin/sleep"], requirement: "anchor apple", timeout: 10)
        let task = Task { try await longer.run(["5"], maximumBytes: 64) }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancellation ignored") }
        catch { XCTAssertTrue(error is CancellationError) }
    }

    func testOfficialCLISignatureIfProvided() throws {
        guard let path = ProcessInfo.processInfo.environment["VAULTPANEL_TEST_SIGNED_OP"] else {
            throw XCTSkip("Optional official CLI binary not supplied")
        }
        XCTAssertTrue(SignedCommandRunner.verifiesSignature(at: URL(fileURLWithPath: path),
                                                            requirement: OnePasswordProvider.signatureRequirement))
    }
}
