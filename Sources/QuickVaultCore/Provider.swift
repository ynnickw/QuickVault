import Foundation

public struct ProviderDescriptor: Equatable, Sendable {
    public let id: String
    public let name: String
    public let logoResource: String
    public let setupURL: URL
    public let setupInstructions: String
    public let appBundleID: String
    public let supportsDomainSearch: Bool

    public init(id: String, name: String, logoResource: String, setupURL: URL,
                setupInstructions: String, appBundleID: String, supportsDomainSearch: Bool = false) {
        self.id = id; self.name = name; self.logoResource = logoResource
        self.setupURL = setupURL; self.setupInstructions = setupInstructions
        self.appBundleID = appBundleID; self.supportsDomainSearch = supportsDomainSearch
    }
}

public struct ProviderAccount: Hashable, Identifiable, Sendable {
    public let providerID: String
    public let accountID: String
    public let label: String
    /// Opt in only if account discovery confirms the current provider session.
    public let canResumeCatalogue: Bool
    // Bound to this specific account discovery. Discarded with the in-memory catalogue.
    var sessionRevision: SessionRevision?
    public var id: String { providerID + ":" + accountID }

    public init(providerID: String, accountID: String, label: String, canResumeCatalogue: Bool = false) {
        self.providerID = providerID; self.accountID = accountID; self.label = label
        self.canResumeCatalogue = canResumeCatalogue
    }
}

public enum CredentialField: String, CaseIterable, Sendable {
    case password, username, email
    public var title: String { rawValue.capitalized }
}

public struct VaultItem: Hashable, Identifiable, Sendable {
    public let account: ProviderAccount
    public let vaultID: String
    public let vaultName: String
    public let itemID: String
    public let title: String
    public let domains: [String]
    public let favorite: Bool
    public let fields: [CredentialField]
    public var id: String { account.id + ":" + vaultID + ":" + itemID }

    public init(account: ProviderAccount, vaultID: String, vaultName: String,
                itemID: String, title: String, domains: [String] = [],
                favorite: Bool = false, fields: [CredentialField] = [.username, .password]) {
        self.account = account; self.vaultID = vaultID; self.vaultName = vaultName
        self.itemID = itemID; self.title = title; self.domains = domains
        self.favorite = favorite; self.fields = fields
    }
}

/// Only metadata crosses the catalogue boundary. Values are retrieved individually
/// after a local user action. New providers are reviewed, compiled-in adapters.
public protocol PasswordProvider: Sendable {
    var descriptor: ProviderDescriptor { get }
    var isInstalled: Bool { get }
    func accounts() async throws -> [ProviderAccount]
    func items(account: ProviderAccount) async throws -> [VaultItem]
    /// Called only for the sole account just returned by accounts(), without an intervening selection.
    func initialItems(account: ProviderAccount) async throws -> [VaultItem]
    func value(_ field: CredentialField, for item: VaultItem) async throws -> String
}

public extension PasswordProvider {
    func initialItems(account: ProviderAccount) async throws -> [VaultItem] {
        try await items(account: account)
    }
}

public struct ProviderRegistry: Sendable {
    public let providers: [any PasswordProvider]
    public init(_ providers: [any PasswordProvider]) { self.providers = providers }
    public func provider(id: String) -> (any PasswordProvider)? {
        providers.first { $0.descriptor.id == id }
    }
}

public enum ProviderError: LocalizedError, Equatable {
    case notInstalled, untrustedBinary, noAccounts, invalidResponse, invalidIdentifier
    case commandFailed, timedOut, outputTooLarge, emptyField, accountChanged
    public var errorDescription: String? {
        switch self {
        case .notInstalled: return "The provider's official CLI is not installed."
        case .untrustedBinary: return "The CLI's signature could not be verified. Install it from the official provider."
        case .noAccounts: return "No accounts are configured. Follow the selected provider’s official CLI setup instructions."
        case .invalidResponse: return "The provider returned an unexpected response. Try updating its CLI."
        case .invalidIdentifier: return "This item or account is not available from the selected provider."
        case .commandFailed: return "The provider couldn't complete this request. Check the provider’s CLI session and any authentication prompt, then retry."
        case .timedOut: return "The provider did not respond in time. Try again."
        case .outputTooLarge: return "The provider response exceeded the safe size limit."
        case .emptyField: return "That field is empty or unavailable."
        case .accountChanged: return "The provider session changed. Unlock again to reconnect to the current account."
        }
    }
}

public enum ItemSearch {
    public static func filter(_ items: [VaultItem], query: String, vaultID: String? = nil,
                              favoritesOnly: Bool = false) -> [VaultItem] {
        matching(items, query: query, vaultID: vaultID, favoritesOnly: favoritesOnly).sorted(by: ordered)
    }

    public static func ordered(_ lhs: VaultItem, _ rhs: VaultItem) -> Bool {
        if lhs.favorite != rhs.favorite { return lhs.favorite }
        let comparison = lhs.title.localizedStandardCompare(rhs.title)
        if comparison != .orderedSame { return comparison == .orderedAscending }
        return lhs.id < rhs.id
    }

    public static func matching(_ items: [VaultItem], query: String, vaultID: String?,
                                favoritesOnly: Bool) -> [VaultItem] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        if terms.isEmpty && vaultID == nil && !favoritesOnly { return items }
        return items.filter { item in
            (vaultID == nil || item.vaultID == vaultID)
                && (!favoritesOnly || item.favorite)
                && terms.allSatisfy { term in
                    ([item.title, item.vaultName] + item.domains).contains { $0.localizedStandardContains(term) }
                }
        }
    }
}
