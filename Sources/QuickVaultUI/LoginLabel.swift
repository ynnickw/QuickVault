import QuickVaultCore
import Foundation

/// Display only. CLI references always use the provider's original identifiers.
struct LoginLabel {
    let service: String
    let subtitle: String?
    let shownEmail: String?
    /// A shortcut to the exact visible text. Never substitute it for a saved field.
    let copyableText: String?

    init(_ item: VaultItem) {
        var parts = item.title.components(separatedBy: " · ")
        let matchesProject: (String?) -> Bool = { $0?.caseInsensitiveCompare(item.vaultName) == .orderedSame }
        if parts.count > 1, matchesProject(parts.first) {
            parts.removeFirst()
        } else if parts.count > 1, matchesProject(parts.last) {
            parts.removeLast()
        }
        // Both "Project · Service · Role · Account" and older
        // "Service · Account · Entry 2 · Project" titles occur in the same vault.
        let emailIndex = parts.indices.dropFirst().last { index in
            let part = parts[index]
            return part.range(of: #"^[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[a-zA-Z]{2,}$"#,
                              options: .regularExpression) != nil
        }
        if let emailIndex {
            let email = parts.remove(at: emailIndex)
            shownEmail = email
            subtitle = email
            copyableText = email
        } else {
            shownEmail = nil
            let hasLabel = parts.count > 1
            if parts.count > 2, parts.last?.hasPrefix("Entry ") == true {
                subtitle = parts.remove(at: parts.count - 2)
            } else {
                subtitle = parts.count > 1 ? parts.removeLast() : item.domains.first
            }
            if hasLabel, let subtitle,
               subtitle.range(of: #"\A[\p{L}\p{N}_+.-]{1,128}\z"#, options: .regularExpression) != nil {
                copyableText = subtitle
            } else {
                copyableText = nil
            }
        }
        service = parts.joined(separator: " · ")
    }
}
