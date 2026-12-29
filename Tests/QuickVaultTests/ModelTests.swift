import XCTest
import AppKit
import SwiftUI
import QuickVaultCore
@testable import QuickVaultUI

@MainActor final class TestAuthentication: DeviceAuthenticating {
    var result: Bool
    init(_ result: Bool = true) { self.result = result }
    func authenticate() async throws -> Bool { result }
    func cancel() {}
}

actor DemoProvider: PasswordProvider, SessionCachingProvider {
    nonisolated let descriptor: ProviderDescriptor
    nonisolated let isInstalled: Bool
    nonisolated let demoAccount: ProviderAccount
    private(set) var reads: [(CredentialField, VaultItem)] = []
    private(set) var catalogueReads = 0
    private(set) var identityChecks = 0
    private var alternateAccount: ProviderAccount?
    private var accountList: [ProviderAccount]?
    private let extraItems: Int
    let delay: UInt64
    let accountDelay: Duration
    init(delay: UInt64 = 0, isProton: Bool = false, extraItems: Int = 0,
         customDescriptor: ProviderDescriptor? = nil, installed: Bool = true, accountDelay: Duration = .zero) {
        self.accountDelay = accountDelay
        self.delay = delay
        self.extraItems = extraItems
        isInstalled = installed
        descriptor = customDescriptor ?? (isProton ? ProtonPassProvider().descriptor : OnePasswordProvider().descriptor)
        demoAccount = ProviderAccount(providerID: descriptor.id, accountID: "demo", label: "demo@example.invalid",
                                      canResumeCatalogue: isProton)
    }
    nonisolated func canReuseClipboard(for account: ProviderAccount) -> Bool {
        account == demoAccount && account.canResumeCatalogue
    }
    func changeIdentity() {
        alternateAccount = ProviderAccount(providerID: descriptor.id, accountID: "other", label: "other@example.invalid")
    }
    func setAccounts(_ accounts: [ProviderAccount]) { accountList = accounts }
    func sessionItems(account: ProviderAccount, cache: SessionCache) async throws -> [VaultItem] {
        let rows = try await items(account: account)
        for item in rows {
            cache.store("fixture", field: .password, item: item)
            cache.store(item.vaultID == "work" ? "" : "alex", field: .username, item: item)
            cache.store(item.vaultID == "work" ? "alex@example.com" : "", field: .email, item: item)
        }
        return rows
    }
    func accounts() async throws -> [ProviderAccount] {
        identityChecks += 1
        if accountDelay > .zero { try await Task.sleep(for: accountDelay) }
        return accountList ?? [alternateAccount ?? demoAccount]
    }
    func items(account: ProviderAccount) async throws -> [VaultItem] {
        catalogueReads += 1
        var rows = [
            VaultItem(account: account, vaultID: "work", vaultName: "Work", itemID: "1", title: "GitHub",
                      domains: ["github.example.invalid"], favorite: true),
            VaultItem(account: account, vaultID: "work", vaultName: "Work", itemID: "2", title: "Figma", domains: ["figma.example.invalid"]),
            VaultItem(account: account, vaultID: "personal", vaultName: "Personal", itemID: "3", title: "Google", domains: ["google.example.invalid"]),
            VaultItem(account: account, vaultID: "personal", vaultName: "Personal", itemID: "4", title: "Notion", domains: ["notion.example.invalid"]),
            VaultItem(account: account, vaultID: "work", vaultName: "Work", itemID: "5", title: "Stripe", domains: ["stripe.example.invalid"]),
            VaultItem(account: account, vaultID: "personal", vaultName: "Personal", itemID: "6", title: "Spotify", domains: ["spotify.example.invalid"]),
            VaultItem(account: account, vaultID: "work", vaultName: "Work", itemID: "7", title: "Google Workspace", domains: ["workspace.example.invalid"])
        ]
        for index in 0..<extraItems {
            rows.append(VaultItem(account: account, vaultID: "work", vaultName: "Work",
                                  itemID: "test\(index)", title: "Example \(index)"))
        }
        guard descriptor.id == "protonpass" else { return rows }
        return rows.map {
            VaultItem(account: account, vaultID: $0.vaultID, vaultName: $0.vaultName, itemID: $0.itemID,
                      title: $0.vaultName + " · " + $0.title + " · " + ($0.vaultID == "work" ? "alex@example.com" : "alex"),
                      favorite: $0.favorite, fields: [.password, .username, .email])
        }
    }
    func value(_ field: CredentialField, for item: VaultItem) async throws -> String {
        reads.append((field, item))
        if delay > 0 { try await Task.sleep(nanoseconds: delay) }
        return "  synthetic-value-only  "
    }
}

@MainActor final class ModelTests: XCTestCase {
    private var resources: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources")
    }

    func testEveryBuiltInProviderHasLocalArtwork() async throws {
        let registry = ProviderRegistry.builtIn
        let artwork = ProviderArtwork(resources: resources)
        XCTAssertFalse(registry.descriptors.isEmpty)
        for provider in registry.descriptors {
            XCTAssertEqual(registry.provider(id: provider.id)?.descriptor, provider)
            let image = try XCTUnwrap(artwork.image(for: provider), "Add Providers/\(provider.logoResource).png")
            XCTAssertTrue(image.isValid)
            XCTAssertTrue(artwork.image(for: provider) === image)
        }
    }

    func testThirdProviderUsesRegistryDefaultsAndSwitchesWithoutArtwork() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let extra = ProviderDescriptor(id: "sample", name: "Sample",
            setupURL: try XCTUnwrap(URL(string: "https://example.invalid/guide")), setupInstructions: "Sample setup")
        let registry = ProviderRegistry([DemoProvider(installed: false), DemoProvider(isProton: true),
                                         DemoProvider(customDescriptor: extra)])
        XCTAssertEqual(registry.descriptors.map(\.id), ["onepassword", "protonpass", "sample"])
        XCTAssertEqual(registry.installedIDs, ["protonpass", "sample"])
        XCTAssertEqual(extra.logoResource, extra.id)
        XCTAssertNil(extra.appBundleID)
        XCTAssertFalse(extra.supportsCatalogueResume)
        let model = VaultModel(registry: registry, authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board), resources: resources)
        XCTAssertTrue(model.provider.descriptor.supportsCatalogueResume)
        XCTAssertNil(model.artwork.image(for: extra))
        var persisted: String?
        model.onProviderChanged = { persisted = $0 }
        model.switchProvider(extra.id)
        XCTAssertEqual(persisted, extra.id)
        XCTAssertEqual(model.provider.descriptor, extra)
        model.unlock()
        try await waitUntil { model.operation == nil }
        XCTAssertEqual(model.account?.providerID, extra.id)
        XCTAssertFalse(model.items.isEmpty)
        model.switchProvider("onepassword")
        XCTAssertFalse(model.installed)
        XCTAssertFalse(model.unlocked)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("Timed out")
    }

    func testConnectionRequiresInstallationAndMacAuthentication() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        for installed in [false, true] {
            let provider = DemoProvider(installed: installed)
            let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(!installed),
                                   clipboard: ExpiringClipboard(board: board))
            let connected = await model.connectFromSettings()
            XCTAssertFalse(connected)
            XCTAssertFalse(model.connectionReady)
            XCTAssertFalse(model.unlocked)
            let checks = await provider.identityChecks
            XCTAssertEqual(checks, 0)
        }
    }

    func testConnectionOpensExistingSessionWithoutRefetchingOrReadingSecrets() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider()
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        XCTAssertFalse(model.connectionReady)
        for _ in 0..<2 {
            let connected = await model.connectFromSettings()
            XCTAssertTrue(connected)
            model.open()
            XCTAssertTrue(model.connectionReady)
            XCTAssertFalse(model.items.isEmpty)
        }
        let counts = await (provider.identityChecks, provider.catalogueReads, provider.reads.count)
        XCTAssertEqual([counts.0, counts.1, counts.2], [1, 1, 0])
        model.lock()
        XCTAssertFalse(model.connectionReady)
    }

    func testConnectionRejectsInvalidAccountsAndWaitsForExplicitChoice() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider()
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        let first = provider.demoAccount
        let foreign = ProviderAccount(providerID: "other", accountID: "demo", label: "Foreign")
        let second = ProviderAccount(providerID: first.providerID, accountID: "work", label: "Work")
        for invalid in [[], [first, first], [foreign]] {
            await provider.setAccounts(invalid)
            let connected = await model.connectFromSettings()
            XCTAssertFalse(connected)
            XCTAssertTrue(model.isError)
            XCTAssertTrue(model.accounts.isEmpty)
        }
        await provider.setAccounts([first, second])
        let connected = await model.connectFromSettings()
        XCTAssertTrue(connected)
        XCTAssertNil(model.account)
        XCTAssertEqual(model.accounts, [first, second])
        let reads = await provider.catalogueReads
        XCTAssertEqual(reads, 0)
        model.lock()
    }

    func testUnlockSearchCopyAndLock() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider()
        let model = VaultModel(registry: ProviderRegistry([provider]),
                               authenticator: TestAuthentication(), clipboard: ExpiringClipboard(board: board))
        let items = try await provider.items(account: provider.demoAccount)
        model.selected = items[0]
        model.copy(.password, item: items[0])
        let blocked = await provider.reads
        XCTAssertTrue(blocked.isEmpty)
        var busyTransitions: [Bool] = []
        model.onBusyChanged = { busyTransitions.append($0) }
        model.unlock()
        try await waitUntil { model.operation == nil }
        XCTAssertTrue(model.unlocked)
        XCTAssertEqual(model.items.count, 7)
        XCTAssertEqual(busyTransitions, [true, false], "Panel must stay pinned during both auth and provider loading")
        model.query = "GOOGLE"
        XCTAssertEqual(model.filtered.count, 2)
        XCTAssertLessThan(model.panelSize.height, VaultModel.fullPanelSize.height)
        let pairHeight = model.panelSize.height
        model.vaultID = "work"
        XCTAssertEqual(model.filtered.count, 1)
        XCTAssertLessThan(model.panelSize.height, pairHeight)
        model.selected = items[0]
        model.copy(.password, item: items[0])
        try await waitUntil { model.operation == nil }
        let reads = await provider.reads
        XCTAssertEqual(reads.count, 1)
        XCTAssertEqual(reads.first?.0, .password)
        XCTAssertEqual(board.string(forType: .string), "  synthetic-value-only  ")
        XCTAssertTrue(board.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true)
        model.lock()
        XCTAssertNil(board.string(forType: .string))
        XCTAssertFalse(model.unlocked)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertTrue(model.accounts.isEmpty)
    }

    func testSwitchingProvidersLocksAndClearsPreviousData() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let onePassword = DemoProvider()
        let proton = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([onePassword, proton]),
            authenticator: TestAuthentication(), clipboard: ExpiringClipboard(board: board),
            preferredProviderID: "protonpass")
        XCTAssertEqual(model.providerID, "protonpass")
        model.unlock()
        try await waitUntil { model.operation == nil }
        let item = try XCTUnwrap(model.items.first)
        model.selected = item
        model.copy(.password, item: item)
        try await waitUntil { model.operation == nil }
        XCTAssertNotNil(board.string(forType: .string))
        model.switchProvider("onepassword")
        XCTAssertEqual(model.providerID, "onepassword")
        XCTAssertFalse(model.unlocked)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertNil(model.account)
        XCTAssertNil(model.selected)
        XCTAssertNil(board.string(forType: .string))
        model.unlock()
        try await waitUntil { model.operation == nil }
        XCTAssertTrue(model.items.allSatisfy { $0.account.providerID == "onepassword" })
        model.selected = item
        model.copy(.password, item: item)
        let reads = await onePassword.reads
        XCTAssertTrue(reads.isEmpty)
        model.lock()
    }

    func testLoginLabelsKeepServiceRoleProjectAndAccountDistinct() {
        let account = ProviderAccount(providerID: "sample", accountID: "1", label: "Sample")
        func label(_ title: String) -> LoginLabel {
            LoginLabel(VaultItem(account: account, vaultID: "work", vaultName: "Work", itemID: "1", title: title))
        }
        let current = label("Work · Console · Production · Default · name+team@example.com")
        XCTAssertEqual(current.service, "Console · Production · Default")
        XCTAssertEqual(current.shownEmail, "name+team@example.com")
        XCTAssertEqual(current.subtitle, current.shownEmail)
        let legacy = label("Console · sample@example.com · Entry 2 · Work")
        XCTAssertEqual(legacy.service, "Console · Entry 2")
        XCTAssertEqual(legacy.shownEmail, "sample@example.com")
        XCTAssertEqual(label("Console · alias · Entry 2 · Work").subtitle, "alias")
        XCTAssertEqual(label("Console · alias · Entry 2 · Work").copyableText, "alias")
        XCTAssertNil(label("Work · Console · Account ending in 1234").copyableText)
        XCTAssertNil(label("Work · Console · https://example.invalid").copyableText)
        XCTAssertNil(LoginLabel(VaultItem(account: account, vaultID: "work", vaultName: "Work", itemID: "2",
                                          title: "Example", domains: ["example.com"])).copyableText)
        XCTAssertNil(label("Console · me@example.com (review) · Work").shownEmail)
        XCTAssertNil(label("Console · https://me@example.com · Work").shownEmail)
        XCTAssertNil(label("Console").subtitle)
    }

    func testCopyDisplayedEmailImmediatelyWithoutReadingProvider() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        let item = try XCTUnwrap(model.items.first)
        var copies = 0
        model.onCopied = { copies += 1 }
        model.vaultID = "personal"
        model.copyDisplayedText(item)
        XCTAssertEqual(copies, 0)
        model.vaultID = "work"
        model.copyDisplayedText(item)
        XCTAssertEqual(copies, 1)
        XCTAssertTrue(model.waitingForPassword)
        XCTAssertEqual(model.selected, item)
        XCTAssertEqual(board.string(forType: .string), "alex@example.com")
        model.lock()
        XCTAssertFalse(model.waitingForPassword)
        model.copyDisplayedText(item)
        XCTAssertEqual(copies, 1)
        XCTAssertNil(board.string(forType: .string))
        let reads = await provider.reads
        XCTAssertTrue(reads.isEmpty)
    }

    func testWaitingForPasswordEndsOnClipboardExpiryDismissalAndPasswordCopy() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let clipboard = ExpiringClipboard(board: board)
        let model = VaultModel(registry: ProviderRegistry([DemoProvider(isProton: true)]),
                               authenticator: TestAuthentication(), clipboard: clipboard)
        defer { model.lock() }
        model.unlock()
        try await waitUntil { model.operation == nil }
        let item = try XCTUnwrap(model.filtered.first)
        model.quickCopy(.username, item: item)
        try await waitUntil { model.waitingForPassword }
        clipboard.setLifetime(0.1)
        try await waitUntil { !model.waitingForPassword }
        XCTAssertTrue(model.unlocked)
        XCTAssertNil(board.string(forType: .string))
        clipboard.setLifetime(30)
        model.quickCopy(.email, item: item)
        try await waitUntil { model.waitingForPassword }
        model.panelClosed()
        XCTAssertFalse(model.waitingForPassword)
        model.open()
        model.quickCopy(.email, item: item)
        XCTAssertTrue(model.waitingForPassword) // Reused the same unexpired copy.
        XCTAssertEqual(model.selected, item)
        model.quickCopy(.password, item: item)
        try await waitUntil { model.operation == nil }
        XCTAssertFalse(model.waitingForPassword)
    }

    func testExplicitCopySupersedesPendingReadWithoutDuplicateRequests() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(delay: 150_000_000, isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        defer { model.lock() }
        let first = try XCTUnwrap(model.filtered.first)
        let second = model.filtered[1]
        model.quickCopy(.username, item: first)
        model.quickCopy(.username, item: first)
        XCTAssertFalse(model.waitingForPassword)
        try await Task.sleep(for: .milliseconds(35))
        model.quickCopy(.password, item: second)
        XCTAssertEqual(model.operation, .copying(.password))
        try await Task.sleep(for: .milliseconds(35))
        let start = ContinuousClock.now
        model.copyDisplayedText(second)
        print("Immediate displayed text on private pasteboard: \(start.duration(to: .now))")
        XCTAssertNil(model.operation)
        XCTAssertEqual(board.string(forType: .string), "alex")
        try await Task.sleep(for: .milliseconds(190))
        XCTAssertEqual(board.string(forType: .string), "alex")
        let reads = await provider.reads
        XCTAssertEqual(reads.map(\.0), [.username, .password])
        XCTAssertEqual(reads.map(\.1), [first, second])
    }

    func testReuseOnlyUnchangedClipboardForSameLoginAndField() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(delay: 50_000_000, isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        defer { model.lock() }
        let first = try XCTUnwrap(model.filtered.first)
        let second = model.filtered[1]
        var copies = 0
        model.onCopied = { copies += 1 }
        model.quickCopy(.password, item: first)
        try await waitUntil { copies == 1 }
        let change = board.changeCount
        model.panelClosed()
        model.open()
        let start = ContinuousClock.now
        model.quickCopy(.password, item: first)
        print("Same field on unchanged private pasteboard: \(start.duration(to: .now))")
        XCTAssertEqual(copies, 2)
        XCTAssertEqual(board.changeCount, change)
        XCTAssertNil(model.operation)
        board.clearContents()
        board.setString("other data", forType: .string)
        model.quickCopy(.password, item: first)
        XCTAssertEqual(model.operation, .copying(.password))
        try await waitUntil { copies == 3 }
        model.quickCopy(.username, item: first)
        try await waitUntil { copies == 4 }
        model.quickCopy(.username, item: second)
        try await waitUntil { copies == 5 }
        model.refresh()
        try await waitUntil { model.operation == nil }
        model.quickCopy(.username, item: second)
        try await waitUntil { copies == 6 }
        let reads = await provider.reads
        XCTAssertEqual(reads.map(\.0), [.password, .password, .username, .username, .username])
        XCTAssertEqual(reads.map(\.1), [first, first, first, second, second])
    }

    func testExpiredClipboardAndUnverifiedSessionsCannotRenew() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let clipboard = ExpiringClipboard(board: board, lifetime: 0.05)
        try clipboard.copy("example")
        let change = board.changeCount
        try await Task.sleep(for: .milliseconds(110))
        XCTAssertFalse(clipboard.renewIfOwned(changeCount: change))
        let provider = DemoProvider()
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(), clipboard: clipboard)
        model.unlock()
        try await waitUntil { model.operation == nil }
        defer { model.lock() }
        let first = try XCTUnwrap(model.filtered.first)
        for _ in 0..<2 {
            model.quickCopy(.password, item: first)
            try await waitUntil { model.operation == nil }
        }
        let count = await provider.reads.count
        XCTAssertEqual(count, 2)
    }

    func testCancelAndNewerClipboardDataWinOverPendingCopy() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(delay: 100_000_000, isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        let item = try XCTUnwrap(model.items.first)
        model.quickCopy(.password, item: item)
        model.cancelCopy()
        XCTAssertNil(model.operation)
        XCTAssertTrue(model.unlocked)
        model.quickCopy(.email, item: item)
        board.clearContents()
        board.setString("more recent", forType: .string)
        try await waitUntil { model.operation == nil }
        XCTAssertTrue(model.isError)
        model.lock()
        XCTAssertEqual(board.string(forType: .string), "more recent")
    }

    func testProjectIconPersistsLocallyAndIsScopedToName() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let icons = ProjectIcons(directory: directory)
        let artwork = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/QuickVault.png")
        try icons.set(artwork, for: "../Demo")
        XCTAssertNotNil(icons.image(for: "../Demo"))
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(files.count, 1)
        let reopened = ProjectIcons(directory: directory)
        XCTAssertNotNil(reopened.image(for: "../demo"))
        XCTAssertNil(reopened.image(for: "Demo"))
    }

    func testCancelledAuthNeverLoads() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = VaultModel(registry: ProviderRegistry([DemoProvider()]),
            authenticator: TestAuthentication(false), clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        XCTAssertFalse(model.unlocked)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertTrue(model.isError)
    }

    func testLockCancelsInFlightCopy() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(delay: 1_000_000_000)
        let model = VaultModel(registry: ProviderRegistry([provider]),
            authenticator: TestAuthentication(), clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        let item = try XCTUnwrap(model.items.first)
        model.selected = item
        model.copy(.password, item: item)
        model.lock()
        try await Task.sleep(nanoseconds: 1_100_000_000)
        XCTAssertNil(board.string(forType: .string))
        XCTAssertFalse(model.unlocked)
    }

    func testClipboardExpirationAndPreserveNewerValue() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let clip = ExpiringClipboard(board: board, lifetime: 0.08)
        try clip.copy("synthetic")
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNil(board.string(forType: .string))
        try clip.copy("synthetic")
        board.clearContents()
        board.setString("new unrelated clipboard data", forType: .string)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(board.string(forType: .string), "new unrelated clipboard data")
    }

    func testLocalSessionExpires() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = VaultModel(registry: ProviderRegistry([DemoProvider()]), authenticator: TestAuthentication(),
            clipboard: ExpiringClipboard(board: board), sessionDuration: 0.12)
        model.unlock()
        try await waitUntil { model.unlocked }
        try await waitUntil { !model.unlocked }
        XCTAssertTrue(model.items.isEmpty)
    }

    func testReopenAndDirectCopyPreserveSelectionWithoutReadingAgain() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true, extraItems: 546)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { model.operation == nil }
        model.query = "Google"
        let item = try XCTUnwrap(model.filtered.last)
        var copies = 0
        model.onCopied = { copies += 1; model.panelClosed() }
        model.quickCopy(.email, item: item)
        try await waitUntil { copies == 1 }
        XCTAssertEqual(board.string(forType: .string), "  synthetic-value-only  ")
        let start = ContinuousClock.now
        model.open()
        print("Reopen to searchable model (\(model.items.count) synthetic logins): \(start.duration(to: .now))")
        XCTAssertEqual(model.query, "Google")
        XCTAssertEqual(model.selected, item)
        XCTAssertNil(model.operation)
        model.quickCopy(.password, item: item)
        try await waitUntil { copies == 2 }
        let reads = await provider.reads
        XCTAssertEqual(reads.map(\.0), [.email, .password])
        let count = await provider.catalogueReads
        XCTAssertEqual(count, 1)
        model.lock()
    }

    func testIdleResumeRechecksIdentityAndManualLockDiscardsCatalogue() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board), sessionDuration: 0.3)
        model.unlock()
        try await waitUntil { !model.items.isEmpty }
        try await waitUntil { !model.unlocked }
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertTrue(model.filtered.isEmpty)
        model.unlock()
        try await waitUntil { !model.items.isEmpty }
        let checks = await provider.identityChecks
        let count = await provider.catalogueReads
        XCTAssertEqual(checks, 2)
        XCTAssertEqual(count, 1)
        model.lock()
        model.unlock()
        try await waitUntil { !model.items.isEmpty }
        let afterLock = await provider.catalogueReads
        XCTAssertEqual(afterLock, 2)
        try await waitUntil { !model.unlocked }
        await provider.changeIdentity()
        model.unlock()
        try await waitUntil { !model.items.isEmpty }
        XCTAssertTrue(model.items.allSatisfy { $0.account.accountID == "other" })
        let afterSwitch = await provider.catalogueReads
        XCTAssertEqual(afterSwitch, 3)
        model.lock()
    }

    func testTurningOffResumeDropsIndexAndReopeningCanResetFilters() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board), sessionDuration: 0.3)
        model.unlock()
        try await waitUntil { !model.items.isEmpty }
        var options = VaultOptions()
        options.fastResume = false
        options.rememberSearch = false
        options.clearAfter = 15
        model.configure(options)
        XCTAssertEqual(model.clipboardDuration, "15 seconds")
        model.vaultID = "work"
        model.query = "GitHub"
        model.favoritesOnly = true
        model.selected = model.filtered.first
        model.open()
        XCTAssertTrue(model.query.isEmpty)
        XCTAssertFalse(model.favoritesOnly)
        XCTAssertNil(model.vaultID)
        XCTAssertNil(model.selected)
        XCTAssertEqual(model.filtered.count, 7)
        XCTAssertEqual(model.vaults.map(\.name), ["Personal", "Work"])
        try await waitUntil { !model.unlocked }
        XCTAssertTrue(model.vaults.isEmpty)
        model.unlock()
        try await waitUntil { !model.items.isEmpty }
        let loads = await provider.catalogueReads
        XCTAssertEqual(loads, 2)
        model.lock()
    }

    // Some AppKit buttons track the mouse until release inside mouseDown.
    // Queue the release first, then deliver it ourselves if SwiftUI didn't consume it.
    private func click(_ window: NSWindow, at point: NSPoint) async throws {
        try await Task.sleep(for: .milliseconds(160))
        func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        let down = try mouse(.leftMouseDown)
        let up = try mouse(.leftMouseUp)
        NSApp.postEvent(up, atStart: true)
        window.sendEvent(down)
        if let pending = NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .default, dequeue: true) {
            NSApp.sendEvent(pending)
        }
        try await Task.sleep(for: .milliseconds(90))
    }

    func testUnlockPanelReturnCancelAndSetup() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let auth = TestAuthentication(false)
        let provider = DemoProvider(isProton: true, accountDelay: .seconds(3))
        let missing = DemoProvider(installed: false)
        let model = VaultModel(registry: ProviderRegistry([provider, missing]), authenticator: auth,
                               clipboard: ExpiringClipboard(board: board))
        defer { model.lock() }
        let size = model.panelSize
        var settings = false
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: .titled, backing: .buffered, defer: false)
        let panel = QuickVaultView(model: model, onOpenSettings: { settings = true })
        window.contentViewController = NSHostingController(rootView: panel)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        func key(_ text: String, _ code: UInt16) async throws {
            try await Task.sleep(for: .milliseconds(100))
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
            if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
        }
        try await key("\r", 36)
        try await waitUntil { model.isError }
        XCTAssertEqual(model.panelSize, size)
        auth.result = true
        try await key("\r", 36)
        try await waitUntil { model.operation == .connecting }
        XCTAssertEqual(model.panelSize, size)
        try await key("\u{1b}", 53)
        try await waitUntil { model.operation == nil }
        XCTAssertFalse(model.unlocked)
        let action = NSPoint(x: size.width / 2, y: 35)
        try await click(window, at: action)
        XCTAssertEqual(model.operation, .connecting)
        try await click(window, at: action)
        XCTAssertNil(model.operation)
        XCTAssertFalse(model.unlocked)
        model.switchProvider(missing.descriptor.id)
        try await key("\r", 36)
        try await waitUntil { settings }
        XCTAssertFalse(model.unlocked)
    }

    func testRowClicksSelectCopyAndShowDetails() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { !model.filtered.isEmpty }
        defer { model.lock() }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: model.panelSize),
                              styleMask: .titled, backing: .buffered, defer: false)
        window.contentViewController = NSHostingController(rootView: QuickVaultView(model: model))
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            try await self.click(window, at: NSPoint(x: x, y: model.panelSize.height - y))
        }
        let target = model.filtered[1]
        try await click(220, 183) // Empty space in the second row.
        XCTAssertEqual(model.selected, target)
        let initial = await provider.reads
        XCTAssertTrue(initial.isEmpty)
        try await click(100, 183) // Newly expanded username action.
        try await click(268, 183)
        let reads = await provider.reads
        XCTAssertEqual(reads.map(\.0), [.username, .password])
        XCTAssertTrue(reads.allSatisfy { $0.1 == target })
        try await click(72, 147) // Displayed handle on the selected login.
        XCTAssertEqual(board.string(forType: .string), "alex")
        try await click(32, 82) // First row avatar.
        XCTAssertEqual(model.selected, model.filtered.first)
        try await click(350, 185) // Project column.
        XCTAssertEqual(model.selected, target)
        try await click(112, 128) // Selected title opens details.
        try await click(125, 312) // Details username action.
        let last = await provider.reads
        XCTAssertEqual(last.map(\.0), [.username, .password, .username])
        XCTAssertTrue(last.allSatisfy { $0.1 == target })
    }

    func testCachedRowClickForEmailOnlyLogin() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        var options = VaultOptions()
        options.instantCopies = true
        model.configure(options)
        model.unlock()
        try await waitUntil { !model.filtered.isEmpty }
        defer { model.lock() }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: model.panelSize),
                              styleMask: .titled, backing: .buffered, defer: false)
        window.contentViewController = NSHostingController(rootView: QuickVaultView(model: model))
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        for (x, expected) in [(105.0, "alex@example.com"), (313.0, "fixture")] {
            try await click(window, at: NSPoint(x: x, y: model.panelSize.height - 128))
            try await waitUntil { board.string(forType: .string) == expected }
            XCTAssertEqual(model.waitingForPassword, x == 105)
            XCTAssertFalse(model.isError)
        }
        let reads = await provider.reads
        XCTAssertTrue(reads.isEmpty)
    }

    func testKeyboardSelectionDetailsAndCopyStayOnSameLogin() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let provider = DemoProvider(isProton: true)
        let model = VaultModel(registry: ProviderRegistry([provider]), authenticator: TestAuthentication(),
                               clipboard: ExpiringClipboard(board: board))
        model.unlock()
        try await waitUntil { !model.filtered.isEmpty }
        defer { model.lock() }
        var settings = false
        var dismissed = false
        let panel = QuickVaultView(model: model, onDismiss: { dismissed = true }, onOpenSettings: { settings = true })
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: model.panelSize), styleMask: .titled,
                              backing: .buffered, defer: false)
        window.contentViewController = NSHostingController(rootView: panel)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        func send(_ key: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [.command]) async throws {
            try await Task.sleep(for: .milliseconds(80))
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
            if !window.performKeyEquivalent(with: event) { window.sendEvent(event) }
        }
        try await send("\u{f701}", 125, [.function, .numericPad])
        let target = model.filtered[1]
        try await waitUntil { model.selected == target }
        try await send("k", 40)
        XCTAssertEqual(model.selected, target)
        try await send("u", 32)
        try await waitUntil { model.operation == nil }
        try await send("f", 3)
        try await send("e", 14)
        try await waitUntil { model.operation == nil }
        try await send("\r", 36, [])
        try await waitUntil { model.operation == nil }
        let reads = await provider.reads
        XCTAssertEqual(reads.map(\.0), [.username, .email, .password])
        XCTAssertTrue(reads.allSatisfy { $0.1 == target })
        try await send(",", 43)
        XCTAssertTrue(settings)
        try await send("\u{1b}", 53, [])
        XCTAssertTrue(dismissed)
    }

    // A separate test-only render; the released executable has no synthetic sign-in path.
    func testRenderNativePanelsIfRequested() async throws {
        guard let directory = ProcessInfo.processInfo.environment["QUICKVAULT_PREVIEW_DIR"] else {
            throw XCTSkip("Optional preview directory not supplied")
        }
        _ = NSApplication.shared
        let out = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = VaultModel(registry: ProviderRegistry([DemoProvider(), DemoProvider(isProton: true)]),
            authenticator: TestAuthentication(), clipboard: ExpiringClipboard(board: board), preferredProviderID: "protonpass",
            resources: resources)
        func render<Content: View>(_ name: String, content: Content, light: Bool = false) throws {
            let view = NSHostingView(rootView: content.background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, light ? .light : .dark))
            view.frame = NSRect(origin: .zero, size: model.panelSize)
            let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
            window.contentView = view
            try capture(name, window: window, view: view)
            window.contentView = nil
        }
        func capture(_ name: String, window: NSWindow, view: NSView) throws {
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: out.appendingPathComponent(name + ".png"))
        }
        try render("locked", content: QuickVaultView(model: model))
        model.unlock()
        try await waitUntil { model.operation == nil }
        try render("search", content: QuickVaultView(model: model))
        try render("light", content: QuickVaultView(model: model), light: true)
        model.selected = model.items[0]
        try render("detail", content: QuickVaultView(model: model, showingDetails: true))
        if ProcessInfo.processInfo.environment["QUICKVAULT_DEMO"] == "1" {
            model.selected = model.items[1]
            try render("expanded", content: QuickVaultView(model: model))
            model.copyDisplayedText(model.items[1])
            try render("handle", content: QuickVaultView(model: model))
            model.dismissMessage()
            model.selected = nil
            for query in ["g", "gi", "git", "github"] {
                model.query = query
                try render(query, content: QuickVaultView(model: model))
            }
            let login = try XCTUnwrap(model.filtered.first)
            model.quickCopy(.username, item: login)
            try render("progress", content: QuickVaultView(model: model))
            try await waitUntil { model.operation == nil }
            try render("username", content: QuickVaultView(model: model))
            model.quickCopy(.password, item: login)
            try await waitUntil { model.operation == nil }
            XCTAssertEqual(model.status, "Password copied")
            try render("copied", content: QuickVaultView(model: model))
        }
        model.switchProvider("onepassword")
        model.unlock()
        try await waitUntil { model.operation == nil }
        try render("onepassword", content: QuickVaultView(model: model))
        model.lock()
        model.switchProvider("protonpass")
        let controller = SettingsWindowController(model: model, preferences: VaultPreferences(), shortcuts: VaultShortcuts())
        let window = try XCTUnwrap(controller.window)
        window.appearance = NSAppearance(named: .darkAqua)
        for pane in SettingsPane.allCases {
            controller.select(pane)
            XCTAssertEqual(window.toolbar?.selectedItemIdentifier, pane.identifier)
            let frame = try XCTUnwrap(window.contentView?.superview)
            try capture(pane == .general ? "settings" : pane.rawValue.lowercased(), window: window, view: frame)
        }
    }
}
