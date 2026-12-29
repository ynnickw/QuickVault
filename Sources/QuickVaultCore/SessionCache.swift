import CryptoKit
import Foundation
import os

/// This is a separate opt-in from catalogue reuse. Providers must be able to
/// validate the current, unlocked session locally before every cache hit.
package protocol SessionCachingProvider: PasswordProvider {
    func sessionItems(account: ProviderAccount, cache: SessionCache) async throws -> [VaultItem]
}

/// One per unlock or refresh. Neither the key nor sealed values enter the
/// catalogue, observable state, or preferences. Invalidation also revokes
/// access for any vault requests which are still winding down.
package final class SessionCache: Sendable {
    private struct Entry {
        var values: [CredentialField: AES.GCM.SealedBox] = [:]
        var empty: Set<CredentialField> = []
    }
    private struct State {
        var key: SymmetricKey? = SymmetricKey(size: .bits256)
        var entries: [VaultItem: Entry] = [:]
        var remaining = 16 * 1024 * 1024
    }
    private let state = OSAllocatedUnfairLock(initialState: State())
    package init() {}

    package func invalidate() {
        state.withLock {
            $0.key = nil
            $0.entries.removeAll()
        }
    }

    package func store(_ value: String, field: CredentialField, item: VaultItem) {
        state.withLock { state in
            guard let key = state.key, item.fields.contains(field),
                  state.entries[item]?.values[field] == nil else { return }
            if value.isEmpty {
                state.entries[item, default: Entry()].empty.insert(field)
                return
            }
            let length = value.utf8.count
            guard length < 65_536, length + 28 <= state.remaining,
                  let box = try? AES.GCM.seal(Data(value.utf8), using: key) else { return }
            state.remaining -= length + 28
            state.entries[item, default: Entry()].values[field] = box
            state.entries[item]?.empty.remove(field)
        }
    }

    package func fields(for item: VaultItem) -> [CredentialField] {
        state.withLock { state in
            guard let entry = state.entries[item] else { return item.fields }
            return item.fields.filter { !entry.empty.contains($0) }
        }
    }

    package func value(_ field: CredentialField, for item: VaultItem) throws -> String? {
        try state.withLock { state in
            guard let key = state.key, let entry = state.entries[item] else { return nil }
            if entry.empty.contains(field) { throw ProviderError.emptyField }
            guard let box = entry.values[field],
                  var bytes = try? AES.GCM.open(box, using: key) else { return nil }
            defer { bytes.resetBytes(in: bytes.indices) }
            return String(data: bytes, encoding: .utf8)
        }
    }
}
