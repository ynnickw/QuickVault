import Foundation
import Darwin

/// A local change detector for the CLI session last verified by signed 'info'.
/// Only stat the file. Never open, decode or copy the CLI's session data.
struct SessionRevision: Hashable, Sendable {
    private let volume: dev_t
    private let inode: ino_t
    private let size: off_t
    private let seconds, nanoseconds, modified, modifiedNanos: Int

    init?(file: URL?) {
        var attributes = stat()
        guard let file, lstat(file.path, &attributes) == 0,
              attributes.st_mode & S_IFMT == S_IFREG,
              attributes.st_uid == geteuid(), attributes.st_size > 0 else { return nil }
        volume = attributes.st_dev
        inode = attributes.st_ino
        size = attributes.st_size
        seconds = attributes.st_ctimespec.tv_sec
        nanoseconds = attributes.st_ctimespec.tv_nsec
        modified = attributes.st_mtimespec.tv_sec
        modifiedNanos = attributes.st_mtimespec.tv_nsec
    }
}

/// Read-only access to the user's existing Proton Pass CLI session. The desktop
/// application is not required; sign-in and any CLI session lock remain with Proton.
public struct ProtonPassProvider: PasswordProvider, SessionCachingProvider {
    public static let id = "protonpass"
    public static let signatureRequirement = #"anchor apple generic and identifier "pass_cli" and certificate leaf[subject.OU] = "2SB5Z68H26""#
    public let descriptor = ProviderDescriptor(
        id: id, name: "Proton Pass",
        setupURL: URL(string: "https://protonpass.github.io/pass-cli/get-started/installation/")!,
        setupInstructions: "Run this in Terminal and sign in using your browser. If the CLI is locked, unlock it in Terminal.",
        installCommand: "brew install protonpass/tap/pass-cli", signInCommand: "pass-cli login",
        appBundleID: "me.proton.pass.electron", supportsCatalogueResume: true
    )
    private let runner: any CommandRunning
    private let sessionFile: URL?

    public init() {
        runner = SignedCommandRunner(paths: ["/opt/homebrew/bin/pass-cli", "/usr/local/bin/pass-cli"],
                                     requirement: Self.signatureRequirement)
        sessionFile = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library/Application Support/proton-pass-cli/.session/session.json")
    }
    public init(runner: any CommandRunning) { self.init(runner: runner, sessionFile: nil) }
    init(runner: any CommandRunning, sessionFile: URL?) {
        self.runner = runner
        self.sessionFile = sessionFile
    }
    public var isInstalled: Bool { runner.isInstalled }

    private struct InfoDTO: Decodable {
        let id: String
        let username: String?
        let email: String?
        let session_has_lock: Bool?
    }
    private struct VaultDTO: Decodable {
        let name: String
        let share_id: String
        let vault_id: String
    }
    private struct VaultsDTO: Decodable { let vaults: [VaultDTO] }
    private struct ItemDTO: Decodable {
        let id: String
        let share_id: String
        let vault_id: String
        let title: String
        let state: String
        let item_type: String
        let flags: [String]?
        // Never decode item contents, URLs, notes or fields from a catalogue.
        func item(in vault: VaultDTO, account: ProviderAccount, seen: inout Set<String>) -> VaultItem? {
            guard ProtonPassProvider.validID(id), share_id == vault.share_id, vault_id == vault.vault_id,
                  state.lowercased() == "active", item_type.lowercased() == "login",
                  seen.insert(id).inserted else { return nil }
            return VaultItem(account: account, vaultID: vault.share_id, vaultName: vault.name,
                             itemID: id, title: title,
                             favorite: (flags ?? []).contains { $0.lowercased() == "pinned" },
                             fields: [.password, .username, .email])
        }
    }
    private struct ItemsDTO: Decodable { let items: [ItemDTO] }

    // The CLI returns full records in this mode. Decode only the fields we copy.
    private struct SessionDTO: Decodable {
        struct Login: Decodable { let username, email, password: String }
        struct Content: Decodable {
            let login: Login
            enum CodingKeys: String, CodingKey { case login = "Login" }
        }
        struct Payload: Decodable { let title: String; let content: Content }
        struct Item: Decodable {
            let id, share_id, vault_id, state: String
            let flags: [String]?
            let content: Payload
            var summary: ItemDTO {
                ItemDTO(id: id, share_id: share_id, vault_id: vault_id, title: content.title,
                        state: state, item_type: "login", flags: flags)
            }
        }
        let items: [Item]
    }

    private static func validID(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf8.count <= 256 else { return false }
        let parts = value.split(separator: "=", omittingEmptySubsequences: false)
        guard parts.count <= 3, !parts[0].isEmpty, parts.dropFirst().allSatisfy(\.isEmpty) else { return false }
        return parts[0].utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }

    private func currentAccount() async throws -> ProviderAccount {
        let before = SessionRevision(file: sessionFile)
        let data = try await runner.run(["info", "--output", "json"], maximumBytes: 1_048_576)
        guard let info = try? JSONDecoder().decode(InfoDTO.self, from: data),
              !info.id.isEmpty, info.id.utf8.count <= 256 else { throw ProviderError.invalidResponse }
        let label = [info.email, info.username].compactMap { $0 }.first(where: { !$0.isEmpty }) ?? "Account"
        var account = ProviderAccount(providerID: descriptor.id, accountID: info.id, label: label,
                                      canResumeCatalogue: info.session_has_lock == false)
        if account.canResumeCatalogue, let before, before == SessionRevision(file: sessionFile) {
            account.sessionRevision = before
        }
        return account
    }

    private func verifyAccount(_ account: ProviderAccount, requireSameSession: Bool = false) async throws {
        guard account.providerID == descriptor.id, !account.accountID.isEmpty else {
            throw ProviderError.invalidIdentifier
        }
        let current = try await currentAccount()
        guard current.accountID == account.accountID,
              !requireSameSession || (current.sessionRevision != nil && current.sessionRevision == account.sessionRevision) else {
            throw ProviderError.accountChanged
        }
    }

    public func accounts() async throws -> [ProviderAccount] {
        // Proton's CLI uses one currently active session, not a per-command account flag.
        [try await currentAccount()]
    }

    public func items(account: ProviderAccount) async throws -> [VaultItem] {
        try await verifyAccount(account)
        return try await initialItems(account: account)
    }

    public func initialItems(account: ProviderAccount) async throws -> [VaultItem] {
        try await load(account: account, cache: nil)
    }

    package func sessionItems(account: ProviderAccount, cache: SessionCache) async throws -> [VaultItem] {
        guard canReuseClipboard(for: account) else { throw ProviderError.accountChanged }
        return try await load(account: account, cache: cache)
    }

    private func load(account: ProviderAccount, cache: SessionCache?) async throws -> [VaultItem] {
        // The initial discovery already made a signed info request. Always recheck before delivery.
        guard account.providerID == descriptor.id, !account.accountID.isEmpty else {
            throw ProviderError.invalidIdentifier
        }
        let data = try await runner.run(["vault", "list", "--output", "json"], maximumBytes: 4_194_304)
        guard let response = try? JSONDecoder().decode(VaultsDTO.self, from: data) else {
            throw ProviderError.invalidResponse
        }
        var seen = Set<String>()
        let vaults = response.vaults.filter {
            Self.validID($0.share_id) && Self.validID($0.vault_id) && seen.insert($0.share_id).inserted
        }
        // Keep a bounded queue moving even when one large vault is slow.
        let items = try await withThrowingTaskGroup(of: [VaultItem].self) { group in
            var pending = vaults.makeIterator()
            for _ in 0..<min(4, vaults.count) {
                guard let vault = pending.next() else { break }
                group.addTask { try await list(vault: vault, account: account, cache: cache) }
            }
            var result: [VaultItem] = []
            for try await entries in group {
                result.append(contentsOf: entries)
                try Task.checkCancellation()
                if let vault = pending.next() {
                    group.addTask { try await list(vault: vault, account: account, cache: cache) }
                }
            }
            return result
        }
        try await verifyAccount(account, requireSameSession: cache != nil)
        return items
    }

    private func list(vault: VaultDTO, account: ProviderAccount, cache: SessionCache?) async throws -> [VaultItem] {
        let arguments = [
            "item", "list", "--share-id=\(vault.share_id)", "--filter-type", "login",
            "--filter-state", "active", "--output", "json"
        ]
        if let cache {
            guard canReuseClipboard(for: account) else { throw ProviderError.accountChanged }
            do {
                var data = try await runner.run(arguments + ["--show-secrets"], maximumBytes: 16_777_216)
                defer { data.resetBytes(in: data.indices) }
                try Task.checkCancellation()
                guard canReuseClipboard(for: account) else { throw ProviderError.accountChanged }
                if let entries = try? JSONDecoder().decode(SessionDTO.self, from: data) {
                    var seen = Set<String>()
                    var items = [VaultItem]()
                    for entry in entries.items {
                        try Task.checkCancellation()
                        guard let item = entry.summary.item(in: vault, account: account, seen: &seen) else { continue }
                        let login = entry.content.content.login
                        cache.store(login.password, field: .password, item: item)
                        cache.store(login.username, field: .username, item: item)
                        cache.store(login.email, field: .email, item: item)
                        items.append(item)
                    }
                    return items
                }
            } catch ProviderError.commandFailed, ProviderError.outputTooLarge {
                // Restricted shares and older clients may only allow summaries.
            }
            try Task.checkCancellation()
            guard canReuseClipboard(for: account) else { throw ProviderError.accountChanged }
        }
        let data = try await runner.run(arguments, maximumBytes: 16_777_216)
        guard let entries = try? JSONDecoder().decode(ItemsDTO.self, from: data) else {
            throw ProviderError.invalidResponse
        }
        var seen = Set<String>()
        return entries.items.compactMap { $0.item(in: vault, account: account, seen: &seen) }
    }

    public func canReuseClipboard(for account: ProviderAccount) -> Bool {
        guard account.providerID == descriptor.id, account.canResumeCatalogue,
              let revision = account.sessionRevision else { return false }
        return revision == SessionRevision(file: sessionFile)
    }

    public func value(_ field: CredentialField, for item: VaultItem) async throws -> String {
        guard item.account.providerID == descriptor.id, Self.validID(item.vaultID),
              Self.validID(item.itemID), item.fields.contains(field) else { throw ProviderError.invalidIdentifier }
        // Only the signed CLI can read the selected field. Skip redundant network
        // round trips when the verified, unlocked CLI session is still identical.
        let revision = item.account.sessionRevision
        let sameSession = canReuseClipboard(for: item.account)
        if !sameSession { try await verifyAccount(item.account) }
        try Task.checkCancellation()
        var data = try await runner.run([
            "item", "view", "--share-id=\(item.vaultID)", "--item-id=\(item.itemID)",
            "--field", field.rawValue, "--output", "human"
        ], maximumBytes: 65_536)
        try Task.checkCancellation()
        if sameSession {
            guard revision == SessionRevision(file: sessionFile) else { throw ProviderError.accountChanged }
        } else {
            try await verifyAccount(item.account)
        }
        // Rust println adds exactly one LF. Remove the byte rather than a Swift
        // grapheme so passwords ending in CR, LF or spaces remain exact.
        if data.last == 0x0a { data.removeLast() }
        guard let value = String(data: data, encoding: .utf8), !value.isEmpty else { throw ProviderError.emptyField }
        return value
    }
}
