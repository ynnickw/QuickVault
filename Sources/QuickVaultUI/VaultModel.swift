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
        var isCopying: Bool {
            if case .copying = self { return true }
            return false
        }
        public var message: String {
            switch self {
            case .authenticating: return "Waiting for macOS authentication…"
            case .connecting: return "Finding accounts…"
            case .loading: return "Loading logins…"
            case .copying(let field): return "Requesting \(field.rawValue)…"
            }
        }
    }
    public let registry: ProviderRegistry
    let artwork: ProviderArtwork
    @Published public private(set) var providerID: String
    @Published public private(set) var installed = false
    @Published public private(set) var unlocked = false
    @Published public private(set) var accounts: [ProviderAccount] = []
    @Published public private(set) var account: ProviderAccount?
    @Published public private(set) var items: [VaultItem] = [] {
        didSet {
            var unique: [String: String] = [:]
            for item in items { unique[item.vaultID] = item.vaultName }
            vaults = unique.map { (id: $0.key, name: $0.value) }.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            updateResults()
        }
    }
    public private(set) var vaults: [(id: String, name: String)] = []
    @Published public private(set) var filtered: [VaultItem] = []
    @Published public private(set) var opening = 0
    @Published public private(set) var operation: Operation? {
        didSet {
            if (oldValue == nil) != (operation == nil) { onBusyChanged?(operation != nil) }
        }
    }
    @Published public private(set) var status: String?
    @Published public private(set) var isError = false
    @Published private(set) var failedField: CredentialField?
    @Published public var query = "" { didSet { updateResults() } }
    @Published public var selected: VaultItem?
    @Published public private(set) var waitingForPassword = false
    @Published public var vaultID: String? { didSet { updateResults() } }
    @Published public var favoritesOnly = false { didSet { updateResults() } }
    public var onBusyChanged: ((Bool) -> Void)?
    public var onProviderChanged: ((String) -> Void)?
    public var onCopied: (() -> Void)?

    private let auth: any DeviceAuthenticating
    private let clipboard: ExpiringClipboard
    private var sessionDuration: TimeInterval
    private var options = VaultOptions()
    private var unlockedAt = Date.distantPast
    private var feedbackTask: Task<Void, Never>?
    private var lastCopy: (item: VaultItem, field: CredentialField, change: Int)?
    public var clipboardDuration: String { VaultOptions.duration(Int(clipboard.lifetime)) }
    private var generation = UUID()
    private var expiresAt = Date.distantPast
    private var task: Task<Void, Never>?
    private var expiryTask: Task<Void, Never>?
    private var catalogueExpiry: Task<Void, Never>?
    private var catalogue: (account: ProviderAccount, items: [VaultItem], expires: Date)?
    private var sessionCache: SessionCache?
    private var warmup: Task<Void, Never>?
    @Published private var cacheReady = false

    public init(registry: ProviderRegistry, authenticator: any DeviceAuthenticating,
                clipboard: ExpiringClipboard, sessionDuration: TimeInterval = 300, preferredProviderID: String? = nil,
                resources: URL? = Bundle.main.resourceURL) {
        precondition(!registry.providers.isEmpty)
        self.registry = registry
        self.artwork = ProviderArtwork(resources: resources)
        self.auth = authenticator
        self.clipboard = clipboard
        self.sessionDuration = sessionDuration
        let initial = preferredProviderID.flatMap { registry.provider(id: $0) }
            ?? registry.providers.first(where: { $0.isInstalled }) ?? registry.providers[0]
        providerID = initial.descriptor.id
        installed = initial.isInstalled
        clipboard.onClear = { [weak self] in
            if self?.waitingForPassword == true { self?.waitingForPassword = false }
        }
    }

    public convenience init(registry: ProviderRegistry, preferredProviderID: String? = nil) {
        self.init(registry: registry, authenticator: MacAuthentication(), clipboard: ExpiringClipboard(),
                  preferredProviderID: preferredProviderID)
    }

    public var provider: any PasswordProvider {
        // providerID can only be set through the registry.
        registry.provider(id: providerID)!
    }
    private func updateResults() {
        filtered = ItemSearch.matching(items, query: query, vaultID: vaultID, favoritesOnly: favoritesOnly)
        if let selected, !filtered.contains(selected) {
            cancelCopy()
            self.selected = nil
            dismissMessage()
        }
    }

    public func checkInstallation() {
        let available = provider.isInstalled
        if installed != available { installed = available }
    }

    public func configure(_ settings: VaultOptions) {
        let previous = options
        options = settings.validated()
        if previous.lockAfter != options.lockAfter { sessionDuration = TimeInterval(options.lockAfter) }
        clipboard.setLifetime(TimeInterval(options.clearAfter))
        if !options.fastResume { forgetCatalogue() }
        // Shortening either timer takes effect now. Never extend a live session.
        if unlocked && unlockedAt.addingTimeInterval(sessionDuration) < expiresAt {
            scheduleLock()
        }
        if previous.instantCopies != options.instantCopies {
            discardCache()
            if unlocked, operation != nil { lock() }
            else if unlocked, let account { warmCache(for: account) }
        }
    }

    private func scheduleLock() {
        expiryTask?.cancel()
        expiresAt = unlockedAt.addingTimeInterval(sessionDuration)
        let delay = expiresAt.timeIntervalSinceNow
        guard delay > 0 else { endSession(); return }
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            self?.endSession()
        }
    }

    public func open() {
        if unlocked && Date() >= expiresAt { endSession() }
        if sessionCache != nil, let account, !provider.canReuseClipboard(for: account) { lock() }
        if unlocked && !options.rememberSearch {
            query = ""
            selected = nil
            favoritesOnly = false
            vaultID = nil
        }
        checkInstallation()
        opening += 1
    }
    public func switchProvider(_ id: String) {
        guard id != providerID, registry.provider(id: id) != nil else { return }
        lock()
        providerID = id
        onProviderChanged?(id)
        checkInstallation()
    }

    public var connectionReady: Bool {
        installed && unlocked && expiresAt > Date() && operation == nil && !isError &&
            !accounts.isEmpty && (account != nil || accounts.count > 1)
    }

    /// Use the normal authenticated path. An installed CLI alone does not
    /// establish access. Multiple accounts still require an explicit choice.
    public func connectFromSettings() async -> Bool {
        guard operation == nil else { return false }
        checkInstallation()
        guard installed else { return false }
        if connectionReady { return true }
        if unlocked && expiresAt <= Date() { lock() }
        let token = generation
        if unlocked { refresh() } else { unlock() }
        await task?.value
        return valid(token) && connectionReady
    }

    public func unlock() {
        guard operation == nil, !unlocked else { return }
        checkInstallation()
        guard installed else { return }
        let token = generation
        status = nil
        isError = false
        operation = .authenticating
        task = Task { [self] in
            do {
                guard try await auth.authenticate() else { throw AuthError.denied }
                guard valid(token) else { return }
                unlocked = true
                unlockedAt = Date()
                scheduleLock()
                guard valid(token) else { return }
                operation = .connecting
                let found = try await discoverAccounts()
                guard valid(token) else { return }
                accounts = found
                if found.count == 1 {
                    try await load(found[0], token: token, allowResume: true)
                } else {
                    forgetCatalogue()
                    status = "Choose an account to continue."
                }
            } catch {
                guard valid(token) else { return }
                if !unlocked {
                    status = "Couldn’t unlock. Try again."
                    isError = true
                } else {
                    forgetCatalogue()
                    showError(error)
                }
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

    private func discoverAccounts() async throws -> [ProviderAccount] {
        let current = provider
        let found = try await current.accounts()
        guard !found.isEmpty else { throw ProviderError.noAccounts }
        guard found.allSatisfy({ $0.providerID == current.descriptor.id && !$0.accountID.isEmpty }),
              Set(found.map(\.accountID)).count == found.count else { throw ProviderError.invalidResponse }
        return found
    }

    public func refresh() {
        guard unlocked, operation == nil else { return }
        if expiresAt <= Date() { lock(); return }
        if let account { chooseAccount(account); return }
        let token = generation
        operation = .connecting
        task = Task {
            do {
                let found = try await discoverAccounts()
                guard valid(token) else { return }
                accounts = found
                if found.count == 1 { try await load(found[0], token: token) }
                else { status = "Choose an account to continue."; isError = false }
            } catch { if valid(token) { showError(error) } }
            if valid(token) { operation = nil }
        }
    }

    private func load(_ selectedAccount: ProviderAccount, token: UUID, allowResume: Bool = false) async throws {
        guard valid(token), unlocked, expiresAt > Date() else { return }
        discardCache()
        dismissMessage()
        lastCopy = nil
        if let account, account != selectedAccount {
            selected = nil
            items = []
            vaultID = nil
            favoritesOnly = false
            query = ""
            clipboard.clearIfOwned()
        }
        account = selectedAccount
        // Only a fresh Mac unlock and matching live provider identity can resume an idle catalogue.
        if allowResume, let catalogue, catalogue.account == selectedAccount, catalogue.expires > Date() {
            items = catalogue.items
            warmCache(for: selectedAccount)
            return
        }
        forgetCatalogue()
        operation = .loading
        let loaded: [VaultItem]
        if let source = cacheProvider(for: selectedAccount) {
            let cache = SessionCache()
            sessionCache = cache
            do {
                loaded = try await source.sessionItems(account: selectedAccount, cache: cache)
            } catch {
                if sessionCache === cache { discardCache() }
                throw error
            }
            guard valid(token), sessionCache === cache, expiresAt > Date() else { return }
            cacheReady = true
        } else if allowResume {
            loaded = try await provider.initialItems(account: selectedAccount)
        } else {
            loaded = try await provider.items(account: selectedAccount)
        }
        guard valid(token), unlocked, expiresAt > Date() else { return }
        items = loaded.filter { $0.account == selectedAccount }.sorted(by: ItemSearch.ordered)
        if let vaultID, !items.contains(where: { $0.vaultID == vaultID }) { self.vaultID = nil }
        if options.fastResume && provider.descriptor.supportsCatalogueResume &&
            selectedAccount.canResumeCatalogue && !items.isEmpty {
            let lifetime: TimeInterval = 30 * 60
            catalogue = (selectedAccount, items, Date().addingTimeInterval(lifetime))
            catalogueExpiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(lifetime)) } catch { return }
                self?.forgetCatalogue()
            }
        }
    }

    private func forgetCatalogue() {
        catalogueExpiry?.cancel()
        catalogueExpiry = nil
        catalogue = nil
    }

    var supportsInstantCopies: Bool { provider is any SessionCachingProvider }

    private func cacheProvider(for account: ProviderAccount) -> (any SessionCachingProvider)? {
        guard options.instantCopies, unlocked, expiresAt > Date(),
              provider.canReuseClipboard(for: account) else { return nil }
        return provider as? any SessionCachingProvider
    }

    // Resume the metadata immediately. Never reuse a key from the previous unlock.
    private func warmCache(for account: ProviderAccount) {
        guard let source = cacheProvider(for: account) else { return }
        let cache = SessionCache()
        sessionCache = cache
        warmup = Task { [weak self] in
            do {
                _ = try await source.sessionItems(account: account, cache: cache)
                guard let self, !Task.isCancelled, self.sessionCache === cache,
                      self.expiresAt > Date(), self.account == account else { return }
                self.cacheReady = true
            } catch {
                guard let self, self.sessionCache === cache else { return }
                self.discardCache()
                if (error as? ProviderError) == .accountChanged { self.lock() }
            }
        }
    }

    private func discardCache() {
        sessionCache?.invalidate()
        sessionCache = nil
        warmup?.cancel()
        warmup = nil
        cacheReady = false
    }

    func fields(for item: VaultItem) -> [CredentialField] {
        guard cacheReady, let sessionCache else { return item.fields }
        return sessionCache.fields(for: item)
    }

    public func quickCopy(_ field: CredentialField, item: VaultItem) {
        guard unlocked, expiresAt > Date(), account == item.account, filtered.contains(item),
              item.fields.contains(field) else { return }
        if selected == item && operation == .copying(field) { return }
        cancelCopy()
        guard operation == nil else { return }
        selected = item
        copy(field, item: item)
    }

    public func copyDisplayedText(_ item: VaultItem) {
        guard unlocked, expiresAt > Date(), account == item.account, filtered.contains(item),
              let text = LoginLabel(item).copyableText else { return }
        if sessionCache != nil, !provider.canReuseClipboard(for: item.account) { lock(); return }
        cancelCopy()
        guard operation == nil else { return }
        selected = item
        lastCopy = nil
        do {
            try clipboard.copy(text)
            copied(nil)
        } catch { showError(error) }
    }

    public func copy(_ field: CredentialField, item: VaultItem) {
        // Membership and selection checks prevent a stale/foreign item being read.
        guard unlocked, expiresAt > Date(), operation == nil, selected == item,
              account == item.account, items.contains(item), item.fields.contains(field) else { return }
        if let sessionCache {
            guard provider.canReuseClipboard(for: item.account) else { lock(); return }
            do {
                if cacheReady, let value = try sessionCache.value(field, for: item) {
                    try clipboard.copy(value)
                    lastCopy = nil
                    copied(field)
                    return
                }
            } catch {
                copyFailed(field, error: error)
                return
            }
        }
        if let lastCopy, lastCopy.item == item, lastCopy.field == field,
           provider.canReuseClipboard(for: item.account), clipboard.renewIfOwned(changeCount: lastCopy.change) {
            copied(field)
            return
        }
        lastCopy = nil
        let token = generation
        let changeCount = clipboard.changeCount
        dismissMessage()
        operation = .copying(field)
        task = Task {
            do {
                let value = try await provider.value(field, for: item)
                guard valid(token), unlocked, expiresAt > Date(), selected == item else {
                    if valid(token) { operation = nil }
                    return
                }
                guard clipboard.changeCount == changeCount else {
                    status = "Clipboard changed. Copy again to replace it."
                    isError = true
                    operation = nil
                    return
                }
                try clipboard.copy(value)
                if cacheReady { sessionCache?.store(value, field: field, item: item) }
                lastCopy = (item, field, clipboard.changeCount)
                operation = nil
                copied(field)
                return
            } catch {
                guard valid(token) else { return }
                copyFailed(field, error: error)
            }
            if valid(token) { operation = nil }
        }
    }

    private func copyFailed(_ field: CredentialField, error: Error) {
        switch error as? ProviderError {
        case .emptyField: feedback("No \(field.rawValue)", failed: field)
        case .commandFailed, .timedOut: feedback("Try again", failed: field)
        default: showError(error)
        }
    }

    // Displayed text (nil), usernames and emails are usually the first half
    // of a login. Keep that row available through the switch to the other app.
    private func copied(_ field: CredentialField?) {
        waitingForPassword = field != .password
        feedback("\(field?.title ?? "Text") copied")
        onCopied?()
    }

    private func feedback(_ message: String, failed: CredentialField? = nil) {
        feedbackTask?.cancel()
        failedField = failed
        isError = false
        status = message
        feedbackTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
            guard let self, !self.isError, self.status == message else { return }
            self.dismissMessage()
        }
    }

    public func dismissMessage() {
        feedbackTask?.cancel()
        failedField = nil
        status = nil
        isError = false
    }

    public func cancelCopy() {
        guard case .copying = operation else { return }
        task?.cancel()
        task = nil
        operation = nil
    }

    public func lock() {
        forgetCatalogue()
        endSession()
    }

    private func endSession() {
        generation = UUID()
        discardCache()
        failedField = nil
        lastCopy = nil
        auth.cancel(); task?.cancel(); expiryTask?.cancel(); feedbackTask?.cancel()
        task = nil
        expiryTask = nil
        unlocked = false; expiresAt = .distantPast
        accounts = []; account = nil; items = []; query = ""; selected = nil
        vaultID = nil; favoritesOnly = false; status = nil; isError = false
        clipboard.clearIfOwned(); operation = nil
    }

    public func panelClosed() {
        guard operation == nil else { return }
        if waitingForPassword { waitingForPassword = false }
        if !isError { dismissMessage() }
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
