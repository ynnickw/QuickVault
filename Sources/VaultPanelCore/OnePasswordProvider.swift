import Foundation

public struct OnePasswordProvider: PasswordProvider {
    public static let id = "onepassword"
    public static let signatureRequirement = #"anchor apple generic and identifier "com.1password.op" and certificate leaf[subject.OU] = "2BUA8C4S2C""#
    public let descriptor = ProviderDescriptor(
        id: id, name: "1Password", logoResource: "onepassword",
        setupURL: URL(string: "https://developer.1password.com/docs/cli/app-integration/")!,
        setupInstructions: "Install the official 1Password CLI (op), sign in to 1Password for Mac, and enable Settings → Developer → Integrate with 1Password CLI.",
        appBundleID: "com.1password.1password", supportsDomainSearch: true
    )
    private let runner: any CommandRunning

    public init() {
        runner = SignedCommandRunner(paths: ["/opt/homebrew/bin/op", "/usr/local/bin/op"],
                                     requirement: Self.signatureRequirement,
                                     extraEnvironment: ["OP_BIOMETRIC_UNLOCK_ENABLED": "true"])
    }
    public init(runner: any CommandRunning) { self.runner = runner }
    public var isInstalled: Bool { runner.isInstalled }

    private struct AccountDTO: Decodable {
        let account_uuid: String
        let user_uuid: String?
        let url: String?
        let email: String?
    }
    private struct ItemDTO: Decodable {
        struct Vault: Decodable { let id: String; let name: String }
        struct Link: Decodable { let href: String? }
        let id: String
        let title: String
        let category: String
        let vault: Vault
        let urls: [Link]?
        let favorite: Bool?
        // No notes, individual fields, or additional_information are decoded.
    }

    /// Vendor-issued IDs only: no item title or URL is ever treated as a CLI argument.
    private static func validID(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 128 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
        }
    }

    private func assertAccount(_ account: ProviderAccount) throws {
        guard account.providerID == descriptor.id, Self.validID(account.accountID) else {
            throw ProviderError.invalidIdentifier
        }
    }

    public func accounts() async throws -> [ProviderAccount] {
        let data = try await runner.run(["account", "list", "--format=json"], maximumBytes: 1_048_576)
        guard let entries = try? JSONDecoder().decode([AccountDTO].self, from: data) else {
            throw ProviderError.invalidResponse
        }
        var seen = Set<String>()
        let accounts = entries.compactMap { entry -> ProviderAccount? in
            let id = entry.user_uuid ?? entry.account_uuid
            guard Self.validID(id), seen.insert(id).inserted else { return nil }
            let label = [entry.email, entry.url].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            return ProviderAccount(providerID: descriptor.id, accountID: id, label: label.isEmpty ? "1Password account" : label)
        }
        guard !accounts.isEmpty else { throw ProviderError.noAccounts }
        return accounts
    }

    public func items(account: ProviderAccount) async throws -> [VaultItem] {
        try assertAccount(account)
        let data = try await runner.run([
            "item", "list", "--categories=Login,Password", "--format=json", "--account=\(account.accountID)"
        ], maximumBytes: 16_777_216)
        guard let entries = try? JSONDecoder().decode([ItemDTO].self, from: data) else {
            throw ProviderError.invalidResponse
        }
        var seen = Set<String>()
        return entries.compactMap { entry -> VaultItem? in
            guard Self.validID(entry.id), Self.validID(entry.vault.id),
                  ["LOGIN", "PASSWORD"].contains(entry.category.uppercased()),
                  seen.insert(entry.vault.id + ":" + entry.id).inserted else { return nil }
            // Only hosts are kept, never full URLs, passwords, paths, query parameters or notes.
            let domains = Set((entry.urls ?? []).compactMap { link -> String? in
                guard let href = link.href, let url = URLComponents(string: href),
                      ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                      let host = url.host, !host.isEmpty else { return nil }
                return host.lowercased()
            }).sorted()
            let fields: [CredentialField] = entry.category.uppercased() == "PASSWORD" ? [.password] : [.username, .password]
            return VaultItem(account: account, vaultID: entry.vault.id, vaultName: entry.vault.name,
                             itemID: entry.id, title: entry.title, domains: domains,
                             favorite: entry.favorite ?? false, fields: fields)
        }
    }

    public func value(_ field: CredentialField, for item: VaultItem) async throws -> String {
        try assertAccount(item.account)
        guard Self.validID(item.vaultID), Self.validID(item.itemID), [.username, .password].contains(field), item.fields.contains(field) else {
            throw ProviderError.invalidIdentifier
        }
        let reference = "op://\(item.vaultID)/\(item.itemID)/\(field.rawValue)"
        let data = try await runner.run(["read", reference, "--no-newline", "--account=\(item.account.accountID)"],
                                        maximumBytes: 65_536)
        guard let value = String(data: data, encoding: .utf8), !value.isEmpty else { throw ProviderError.emptyField }
        return value
    }
}
