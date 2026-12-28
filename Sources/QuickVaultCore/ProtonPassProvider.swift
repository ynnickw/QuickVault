import Foundation

/// Read-only access to the user's existing Proton Pass CLI session. The desktop
/// application is not required; sign-in and any CLI session lock remain with Proton.
public struct ProtonPassProvider: PasswordProvider {
    public static let id = "protonpass"
    public static let signatureRequirement = #"anchor apple generic and identifier "pass_cli" and certificate leaf[subject.OU] = "2SB5Z68H26""#
    public let descriptor = ProviderDescriptor(
        id: id, name: "Proton Pass", logoResource: "protonpass",
        setupURL: URL(string: "https://protonpass.github.io/pass-cli/get-started/installation/")!,
        setupInstructions: "Install the official Proton Pass CLI (pass-cli), then sign in using pass-cli login. If the CLI session is locked, unlock it in your terminal. The Proton Pass desktop app is optional.",
        appBundleID: "me.proton.pass.electron"
    )
    private let runner: any CommandRunning

    public init() {
        runner = SignedCommandRunner(paths: ["/opt/homebrew/bin/pass-cli", "/usr/local/bin/pass-cli"],
                                     requirement: Self.signatureRequirement)
    }
    public init(runner: any CommandRunning) { self.runner = runner }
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
    }
    private struct ItemsDTO: Decodable { let items: [ItemDTO] }

    private static func validID(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf8.count <= 256 else { return false }
        let parts = value.split(separator: "=", omittingEmptySubsequences: false)
        guard parts.count <= 3, !parts[0].isEmpty, parts.dropFirst().allSatisfy(\.isEmpty) else { return false }
        return parts[0].utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }

    private func currentAccount() async throws -> ProviderAccount {
        let data = try await runner.run(["info", "--output", "json"], maximumBytes: 1_048_576)
        guard let info = try? JSONDecoder().decode(InfoDTO.self, from: data),
              !info.id.isEmpty, info.id.utf8.count <= 256 else { throw ProviderError.invalidResponse }
        let label = [info.email, info.username].compactMap { $0 }.first(where: { !$0.isEmpty }) ?? "Proton Pass account"
        return ProviderAccount(providerID: descriptor.id, accountID: info.id, label: label,
                               canResumeCatalogue: info.session_has_lock == false)
    }

    private func verifyAccount(_ account: ProviderAccount) async throws {
        guard account.providerID == descriptor.id, !account.accountID.isEmpty else {
            throw ProviderError.invalidIdentifier
        }
        guard try await currentAccount().accountID == account.accountID else {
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
                group.addTask { try await list(vault: vault, account: account) }
            }
            var result: [VaultItem] = []
            for try await entries in group {
                result.append(contentsOf: entries)
                try Task.checkCancellation()
                if let vault = pending.next() {
                    group.addTask { try await list(vault: vault, account: account) }
                }
            }
            return result
        }
        try await verifyAccount(account)
        return items
    }

    private func list(vault: VaultDTO, account: ProviderAccount) async throws -> [VaultItem] {
        let data = try await runner.run([
            "item", "list", "--share-id=\(vault.share_id)", "--filter-type", "login",
            "--filter-state", "active", "--output", "json"
        ], maximumBytes: 16_777_216)
        guard let entries = try? JSONDecoder().decode(ItemsDTO.self, from: data) else {
            throw ProviderError.invalidResponse
        }
        var seen = Set<String>()
        return entries.items.compactMap { entry in
            guard Self.validID(entry.id), entry.share_id == vault.share_id,
                  entry.vault_id == vault.vault_id, entry.state.lowercased() == "active",
                  entry.item_type.lowercased() == "login", seen.insert(entry.id).inserted else { return nil }
            return VaultItem(account: account, vaultID: vault.share_id, vaultName: vault.name,
                             itemID: entry.id, title: entry.title,
                             favorite: (entry.flags ?? []).contains { $0.lowercased() == "pinned" },
                             fields: [.password, .username, .email])
        }
    }

    public func value(_ field: CredentialField, for item: VaultItem) async throws -> String {
        guard item.account.providerID == descriptor.id, Self.validID(item.vaultID),
              Self.validID(item.itemID), item.fields.contains(field) else { throw ProviderError.invalidIdentifier }
        try await verifyAccount(item.account)
        var data = try await runner.run([
            "item", "view", "--share-id=\(item.vaultID)", "--item-id=\(item.itemID)",
            "--field", field.rawValue, "--output", "human"
        ], maximumBytes: 65_536)
        // Rust println adds exactly one LF. Remove the byte rather than a Swift
        // grapheme so passwords ending in CR, LF or spaces remain exact.
        if data.last == 0x0a { data.removeLast() }
        guard let value = String(data: data, encoding: .utf8), !value.isEmpty else { throw ProviderError.emptyField }
        try await verifyAccount(item.account)
        return value
    }
}
