import AppKit
import SwiftUI

public enum VaultAppearance: String, CaseIterable, Codable {
    case system, light, dark

    public var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// Only presentation and timing options are persisted. Search and selection
/// belong to the authenticated session.
public struct VaultOptions: Equatable, Codable {
    public var showInDock = false
    public var appearance = VaultAppearance.system
    public var rememberSearch = true
    public var closeAfterCopy = true
    public var fastResume = true
    // Optional on disk so upgrading preserves existing timers and preferences.
    private var cacheLogins: Bool?
    public var instantCopies: Bool {
        get { cacheLogins ?? false }
        set { cacheLogins = newValue ? true : nil }
    }
    public var lockAfter = 300
    public var clearAfter = 30
    public init() {}

    static let lockIntervals = [60, 120, 300, 600, 900]
    static let clearIntervals = [10, 15, 30, 60, 120]

    func validated() -> Self {
        var copy = self
        if !Self.lockIntervals.contains(lockAfter) { copy.lockAfter = 300 }
        if !Self.clearIntervals.contains(clearAfter) { copy.clearAfter = 30 }
        return copy
    }

    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) seconds" }
        return seconds == 60 ? "1 minute" : "\(seconds / 60) minutes"
    }
}

@MainActor public final class VaultPreferences: ObservableObject {
    private static let key = "quickVaultOptions"
    private let defaults: UserDefaults?
    @Published public var options: VaultOptions {
        didSet {
            guard oldValue != options else { return }
            if let data = try? JSONEncoder().encode(options.validated()) {
                defaults?.set(data, forKey: Self.key)
            }
            onChange?(options.validated())
        }
    }
    public var onChange: ((VaultOptions) -> Void)?

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        options = defaults?.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(VaultOptions.self, from: $0) }?.validated() ?? VaultOptions()
    }
}
