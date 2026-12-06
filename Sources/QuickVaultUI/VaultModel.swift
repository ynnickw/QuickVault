import Foundation
import AppKit
import Combine
import LocalAuthentication
import QuickVaultCore

@MainActor public protocol DeviceAuthenticating: AnyObject {
    func authenticate() async throws -> Bool
    func cancel()
}

@MainActor public final class MacAuthentication: DeviceAuthenticating {
    private var context: LAContext?
    public init() {}
    public func authenticate() async throws -> Bool {
        let context = LAContext()
        self.context = context
        defer { if self.context === context { self.context = nil } }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication,
            localizedReason: "Unlock QuickVault to access your chosen password manager.")
    }
    public func cancel() { context?.invalidate(); context = nil }
}

@MainActor public final class VaultModel: ObservableObject {
    public enum Operation: Equatable {
        case authenticating, connecting, loading, copying(CredentialField)
        public var message: String {
            switch self {
            case .authenticating: return "Waiting for macOS authentication…"
            case .connecting: return "Finding provider accounts…"
            case .loading: return "Loading logins…"
            case .copying(let field): return "Requesting \(field.rawValue)…"
            }
        }
    }
    public let registry: ProviderRegistry
    @Published public private(set) var providerID: String
    @Published public private(set) var installed = false
    @Published public private(set) var unlocked = false
    @Published public private(set) var accounts: [ProviderAccount] = []
    @Published public private(set) var account: ProviderAccount?
    @Published public private(set) var items: [VaultItem] = []
    @Published public private(set) var operation: Operation? {
        didSet {
            if (oldValue == nil) != (operation == nil) { onBusyChanged?(operation != nil) }
        }
    }
    @Published public private(set) var status: String?
    @Published public private(set) var isError = false
    @Published public var query = ""
    @Published public var selected: VaultItem?
    @Published public var vaultID: String?
    @Published public var favoritesOnly = false
    public var onBusyChanged: ((Bool) -> Void)?
    public var onProviderChanged: ((String) -> Void)?

    private let auth: any DeviceAuthenticating
    private let clipboard: ExpiringClipboard
    private let sessionDuration: TimeInterval
    private var generation = UUID()
    private var expiresAt = Date.distantPast
    private var task: Task<Void, Never>?
    private var expiryTask: Task<Void, Never>?

    public init(registry: ProviderRegistry, authenticator: any DeviceAuthenticating,
                clipboard: ExpiringClipboard, sessionDuration: TimeInterval = 300, preferredProviderID: String? = nil) {
        precondition(!registry.providers.isEmpty)
        self.registry = registry
        self.auth = authenticator
        self.clipboard = clipboard
        self.sessionDuration = sessionDuration
        let initial = preferredProviderID.flatMap { registry.provider(id: $0) }
            ?? registry.providers.first(where: { $0.isInstalled }) ?? registry.providers[0]
        providerID = initial.descriptor.id
        installed = initial.isInstalled
    }

    public convenience init(registry: ProviderRegistry, preferredProviderID: String? = nil) {
        self.init(registry: registry, authenticator: MacAuthentication(), clipboard: ExpiringClipboard(),
                  preferredProviderID: preferredProviderID)
    }

    public var provider: any PasswordProvider {
        // providerID can only be set through the registry.
        registry.provider(id: providerID)!
    }
    public var filtered: [VaultItem] {
        ItemSearch.filter(items, query: query, vaultID: vaultID, favoritesOnly: favoritesOnly)
    }
    public var vaults: [(id: String, name: String)] {
        var unique: [String: String] = [:]
        for item in items { unique[item.vaultID] = item.vaultName }
        return unique.map { (id: $0.key, name: $0.value) }.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    public func checkInstallation() { installed = provider.isInstalled }
    public func open() {
        if unlocked && Date() >= expiresAt { lock() }
        checkInstallation()
    }
    public func switchProvider(_ id: String) {
        guard id != providerID, registry.provider(id: id) != nil else { return }
        lock()
        providerID = id
        onProviderChanged?(id)
        checkInstallation()
    }

    public func unlock() {
        guard operation == nil, !unlocked else { return }
        checkInstallation()
        guard installed else { return }
        let token = generation
        status = nil
        operation = .authenticating
        task = Task { [self] in
            do {
                guard try await auth.authenticate() else { throw AuthError.denied }
                guard valid(token) else { return }
                unlocked = true
                expiresAt = Date().addingTimeInterval(sessionDuration)
                expiryTask = Task { [weak self, sessionDuration] in
                    do { try await Task.sleep(nanoseconds: UInt64(sessionDuration * 1_000_000_000)) }
                    catch { return }
                    self?.lock()
                }
                operation = .connecting
                let found = try await provider.accounts()
                guard valid(token) else { return }
                accounts = found
                if found.count == 1 {
                    try await load(found[0], token: token)
                } else {
                    status = "Choose an account to continue."
                }
            } catch {
                guard valid(token) else { return }
                if !unlocked {
                    status = "Authentication cancelled or unavailable."
                    isError = true
                } else { showError(error) }
            }
            if valid(token) { operation = nil }
        }
    }

    public func chooseAccount(_ account: ProviderAccount) {
        guard unlocked, operation == nil, expiresAt > Date(), accounts.contains(account) else { return }
        let token = generation
        operation = .loading
        task = Task {
            do { try await load(account, token: token) }
            catch { if valid(token) { showError(error) } }
            if valid(token) { operation = nil }
        }
    }

    public func refresh() {
        guard unlocked, operation == nil else { return }
        if expiresAt <= Date() { lock(); return }
        if let account { chooseAccount(account); return }
        let token = generation
        operation = .connecting
        task = Task {
            do {
                let found = try await provider.accounts()
                guard valid(token) else { return }
                accounts = found
                if found.count == 1 { try await load(found[0], token: token) }
                else { status = "Choose an account to continue."; isError = false }
            } catch { if valid(token) { showError(error) } }
            if valid(token) { operation = nil }
        }
    }

    private func load(_ selectedAccount: ProviderAccount, token: UUID) async throws {
        guard valid(token) else { return }
        // Clear the prior account before accessing another one.
        account = selectedAccount
        selected = nil; items = []; vaultID = nil; favoritesOnly = false; query = ""
        clipboard.clearIfOwned()
        status = nil; isError = false; operation = .loading
        let loaded = try await provider.items(account: selectedAccount)
        guard valid(token), unlocked, expiresAt > Date() else { return }
        items = loaded.filter { $0.account == selectedAccount }
    }

    public func copy(_ field: CredentialField, item: VaultItem) {
        // Membership and selection checks prevent a stale/foreign item being read.
        guard unlocked, expiresAt > Date(), operation == nil, selected == item,
              account == item.account, items.contains(item), item.fields.contains(field) else { return }
        let token = generation
        operation = .copying(field); status = nil; isError = false
        task = Task {
            do {
                let value = try await provider.value(field, for: item)
                guard valid(token), unlocked, expiresAt > Date(), selected == item else {
                    if valid(token) { operation = nil }
                    return
                }
                try clipboard.copy(value)
                status = "\(field.title) copied · clears in 30s"
            } catch { if valid(token) { showError(error) } }
            if valid(token) { operation = nil }
        }
    }

    public func lock() {
        generation = UUID()
        auth.cancel(); task?.cancel(); expiryTask?.cancel()
        unlocked = false; expiresAt = .distantPast
        accounts = []; account = nil; items = []; query = ""; selected = nil
        vaultID = nil; favoritesOnly = false; status = nil; isError = false
        clipboard.clearIfOwned(); operation = nil
    }

    public func panelClosed() {
        guard operation == nil else { return }
        query = ""; selected = nil
        if !isError { status = nil }
    }

    private func valid(_ token: UUID) -> Bool { generation == token && !Task.isCancelled }

    private func showError(_ error: Error) {
        // Never surface arbitrary provider error descriptions or subprocess output.
        if (error as? ProviderError) == .accountChanged { lock() }
        status = (error as? ProviderError)?.localizedDescription ?? "Unable to complete the request. Please retry."
        isError = true
    }
    private enum AuthError: Error { case denied }
}
