import AppKit
import XCTest
@testable import QuickVaultCore
@testable import QuickVaultUI

private actor SessionRunner: CommandRunning {
    nonisolated let isInstalled = true
    private(set) var calls: [[String]] = []
    var duringList: (@Sendable () throws -> Void)?
    var restricted = false
    var locked = false
    var delay = false
    var fieldError: ProviderError?
    private var revision = 0

    func configure(restricted: Bool = false, locked: Bool = false, delay: Bool = false,
                   error: ProviderError? = nil, duringList: (@Sendable () throws -> Void)? = nil) {
        self.restricted = restricted
        self.locked = locked
        self.delay = delay
        self.fieldError = error
        self.duringList = duringList
    }

    func run(_ arguments: [String], maximumBytes: Int) async throws -> Data {
        calls.append(arguments)
        let output: String
        switch arguments.prefix(2).joined(separator: " ") {
        case "info --output":
            output = #"{"id":"demo","session_has_lock":\#(locked)}"#
        case "vault list":
            output = #"{"vaults":[{"name":"Work","share_id":"share","vault_id":"vault"}]}"#
        case "item list" where arguments.contains("--show-secrets"):
            if restricted { throw ProviderError.commandFailed }
            revision += 1
            try duringList?()
            if delay { try? await Task.sleep(for: .seconds(3)) }
            output = #"""
            {"items":[
              {"id":"first","share_id":"share","vault_id":"vault","state":"Active","flags":["Pinned"],
               "content":{"title":"Example","note":"ignored","content":{"Login":{
                 "username":"alex","password":"  sample \#(revision)\r\n","email":"","totp_uri":"ignored"}}}},
              {"id":"second","share_id":"share","vault_id":"vault","state":"Active",
               "content":{"title":"Second","content":{"Login":{
                 "username":"","password":"other","email":"alex@example.invalid"}}}},
              {"id":"first","share_id":"share","vault_id":"vault","state":"Active",
               "content":{"title":"Duplicate","content":{"Login":{"username":"","password":"ignored","email":""}}}},
              {"id":"third","share_id":"foreign","vault_id":"vault","state":"Active",
               "content":{"title":"Foreign","content":{"Login":{"username":"","password":"ignored","email":""}}}},
              {"id":"fourth","share_id":"share","vault_id":"vault","state":"Trashed",
               "content":{"title":"Archived","content":{"Login":{"username":"","password":"ignored","email":""}}}}
            ]}
            """#
        case "item list":
            output = #"{"items":[{"id":"first","share_id":"share","vault_id":"vault","state":"Active","flags":["Pinned"],"title":"Example","item_type":"login"}]}"#
        case "item view":
            if let fieldError { throw fieldError }
            output = "single field\n"
        default: throw ProviderError.invalidResponse
        }
        return Data(output.utf8)
    }
}

@MainActor private final class SessionAuth: DeviceAuthenticating {
    var allowed = true
    func authenticate() async throws -> Bool { allowed }
    func cancel() {}
}

@MainActor final class SessionCacheTests: XCTestCase {
    private let runner = SessionRunner()
    private let auth = SessionAuth()
    private let sessionFile = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let board = NSPasteboard.withUniqueName()

    private func makeModel(duration: TimeInterval = 300) throws -> VaultModel {
        let file = sessionFile
        try Data("fixture".utf8).write(to: file, options: .atomic)
        let provider = ProtonPassProvider(runner: runner, sessionFile: file)
        let model = VaultModel(registry: ProviderRegistry([provider, OnePasswordProvider()]),
                               authenticator: auth, clipboard: ExpiringClipboard(board: board),
                               sessionDuration: duration)
        addTeardownBlock { @MainActor [board] in
            model.lock()
            board.releaseGlobally()
            try FileManager.default.removeItem(at: file)
        }
        var settings = VaultOptions()
        settings.instantCopies = true
        model.configure(settings)
        return model
    }

    private func waitFor(_ condition: () async -> Bool) async throws {
        for _ in 0..<200 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Timed out waiting for session transition")
    }

    func testFirstCopyAndSwitchingFieldsAndLoginsAreLocal() async throws {
        let model = try makeModel()
        let opened = await model.connectFromSettings()
        XCTAssertTrue(opened)
        let first = try XCTUnwrap(model.items.first)
        let second = try XCTUnwrap(model.items.last)
        XCTAssertEqual(model.items.count, 2)
        XCTAssertTrue(first.favorite)
        XCTAssertEqual(model.fields(for: first), [.password, .username])
        XCTAssertEqual(model.fields(for: second), [.password, .email])
        let before = await runner.calls
        XCTAssertEqual(before.filter { $0.contains("--show-secrets") }, [
            ["item", "list", "--share-id=share", "--filter-type", "login", "--filter-state", "active",
             "--output", "json", "--show-secrets"]
        ])
        let start = ContinuousClock.now
        model.quickCopy(.password, item: first)
        print("Cached first password on private pasteboard: \(start.duration(to: .now))")
        XCTAssertNil(model.operation)
        XCTAssertEqual(board.string(forType: .string), "  sample 1\r\n")
        model.panelClosed()
        model.open()
        board.clearContents()
        board.setString("external", forType: .string)
        model.quickCopy(.username, item: first)
        XCTAssertEqual(board.string(forType: .string), "alex")
        model.quickCopy(.email, item: second)
        XCTAssertEqual(board.string(forType: .string), "alex@example.invalid")
        model.quickCopy(.password, item: second)
        XCTAssertEqual(board.string(forType: .string), "other")
        model.quickCopy(.password, item: first)
        XCTAssertEqual(board.string(forType: .string), "  sample 1\r\n")
        let after = await runner.calls
        XCTAssertEqual(before, after)
        model.refresh()
        try await waitFor { model.operation == nil }
        model.quickCopy(.password, item: first)
        XCTAssertEqual(board.string(forType: .string), "  sample 2\r\n")
        model.switchProvider("onepassword")
        XCTAssertFalse(model.unlocked)
        XCTAssertNil(board.string(forType: .string))
        XCTAssertEqual(model.fields(for: first), first.fields)
    }

    func testTimeoutRevokesKeyAndResumesOnlyMetadata() async throws {
        let model = try makeModel(duration: 0.3)
        let opened = await model.connectFromSettings()
        XCTAssertTrue(opened)
        let first = try XCTUnwrap(model.items.first)
        model.quickCopy(.password, item: first)
        try await waitFor { !model.unlocked }
        XCTAssertNil(board.string(forType: .string))
        XCTAssertEqual(model.fields(for: first), first.fields)
        await runner.configure(delay: true)
        model.unlock()
        try await waitFor { !model.items.isEmpty }
        XCTAssertEqual(model.fields(for: first), first.fields)
        try await waitFor { await self.runner.calls.filter { $0.contains("--show-secrets") }.count == 2 }
        model.lock()
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertEqual(model.fields(for: first), first.fields)
        XCTAssertNil(board.string(forType: .string))
    }

    func testRevocationWorksEvenForLateWrites() async throws {
        let account = ProviderAccount(providerID: "demo", accountID: "one", label: "Account")
        let item = VaultItem(account: account, vaultID: "v", vaultName: "Work", itemID: "1", title: "Test")
        let cache = SessionCache()
        cache.store("fixture", field: .password, item: item)
        cache.store("", field: .username, item: item)
        XCTAssertEqual(try cache.value(.password, for: item), "fixture")
        XCTAssertThrowsError(try cache.value(.username, for: item))
        cache.invalidate()
        cache.store("late", field: .password, item: item)
        XCTAssertNil(try cache.value(.password, for: item))
        XCTAssertEqual(cache.fields(for: item), item.fields)
        board.releaseGlobally()
    }

    func testChangedSessionCannotCopy() async throws {
        let model = try makeModel()
        _ = await model.connectFromSettings()
        let first = try XCTUnwrap(model.items.first)
        try Data("different".utf8).write(to: sessionFile, options: .atomic)
        model.quickCopy(.password, item: first)
        XCTAssertFalse(model.unlocked)
        XCTAssertNil(board.string(forType: .string))
        XCTAssertEqual(model.fields(for: first), first.fields)
    }

    func testChangeDuringLoadDiscardsData() async throws {
        let model = try makeModel()
        await runner.configure { [sessionFile] in
            try Data("different".utf8).write(to: sessionFile, options: .atomic)
        }
        let opened = await model.connectFromSettings()
        XCTAssertFalse(opened)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.unlocked)
    }

    func testDeniedAuthenticationAndLockedCLINeverPreload() async throws {
        let model = try makeModel()
        auth.allowed = false
        _ = await model.connectFromSettings()
        let denied = await runner.calls
        XCTAssertTrue(denied.isEmpty)
        auth.allowed = true
        await runner.configure(locked: true)
        _ = await model.connectFromSettings()
        let first = try XCTUnwrap(model.items.first)
        model.quickCopy(.password, item: first)
        try await waitFor { model.operation == nil }
        XCTAssertEqual(board.string(forType: .string), "single field")
        let calls = await runner.calls
        XCTAssertFalse(calls.contains { $0.contains("--show-secrets") })
    }

    func testDisableClearsFieldsImmediately() async throws {
        let model = try makeModel()
        _ = await model.connectFromSettings()
        let first = try XCTUnwrap(model.items.first)
        model.configure(VaultOptions())
        XCTAssertEqual(model.fields(for: first), first.fields)
        model.quickCopy(.password, item: first)
        try await waitFor { model.operation == nil }
        XCTAssertEqual(board.string(forType: .string), "single field")
    }

    func testRestrictedVaultFallsBackAndFailureIsInline() async throws {
        let model = try makeModel()
        await runner.configure(restricted: true, error: .commandFailed)
        _ = await model.connectFromSettings()
        let first = try XCTUnwrap(model.items.first)
        let size = model.panelSize
        model.quickCopy(.username, item: first)
        try await waitFor { model.operation == nil }
        XCTAssertTrue(model.connectionReady)
        XCTAssertFalse(model.isError)
        XCTAssertEqual(model.failedField, .username)
        XCTAssertEqual(model.status, "Try again")
        XCTAssertEqual(model.panelSize, size)
        XCTAssertNil(board.string(forType: .string))
        await runner.configure(restricted: true, error: .emptyField)
        model.quickCopy(.email, item: first)
        try await waitFor { model.operation == nil }
        XCTAssertEqual(model.status, "No email")
        XCTAssertFalse(model.isError)
        await runner.configure(restricted: true)
        model.quickCopy(.password, item: first)
        try await waitFor { model.operation == nil }
        XCTAssertNil(model.failedField)
        XCTAssertEqual(board.string(forType: .string), "single field")
    }
}
