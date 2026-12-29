import AppKit
import Carbon.HIToolbox
import XCTest
@testable import QuickVaultUI

@MainActor final class PreferencesTests: XCTestCase {
    func testOptionsPersistAndRejectOutOfRangeTimers() async throws {
        let suite = "QuickVaultTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = VaultPreferences(defaults: defaults)
        XCTAssertFalse(preferences.options.showInDock)
        XCTAssertFalse(preferences.options.instantCopies)
        XCTAssertEqual(preferences.options.appearance, .system)
        var applied: VaultOptions?
        preferences.onChange = { applied = $0 }
        preferences.options.appearance = .dark
        preferences.options.showInDock = true
        preferences.options.closeAfterCopy = false
        preferences.options.rememberSearch = false
        preferences.options.lockAfter = 60
        preferences.options.clearAfter = 15
        XCTAssertFalse(VaultPreferences(defaults: defaults).options.instantCopies)
        preferences.options.instantCopies = true
        XCTAssertTrue(VaultPreferences(defaults: defaults).options.instantCopies)
        XCTAssertEqual(applied, preferences.options)
        XCTAssertEqual(VaultPreferences(defaults: defaults).options, applied)
        preferences.options.lockAfter = -1
        preferences.options.clearAfter = 86_400
        XCTAssertEqual(applied?.lockAfter, 300)
        XCTAssertEqual(VaultPreferences(defaults: defaults).options.clearAfter, 30)
    }

    func testShortcutRecordingRemovalAndCollisionPreservePreviousChoice() async throws {
        let suite = "QuickVaultTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let shortcuts = VaultShortcuts(defaults: defaults)
        XCTAssertEqual(shortcuts.bindings[.toggle]?.display, "⌃⇧Space")
        XCTAssertNil(shortcuts.bindings[.lock])
        let lock = KeyCombination(key: UInt32(kVK_ANSI_L), modifiers: UInt32(optionKey | cmdKey), label: "L")
        XCTAssertTrue(shortcuts.assign(lock, to: .lock))
        XCTAssertFalse(shortcuts.assign(GlobalAction.toggle.standard, to: .lock))
        XCTAssertNotNil(shortcuts.errors[.lock])
        XCTAssertEqual(shortcuts.bindings[.lock], lock)
        XCTAssertFalse(shortcuts.assign(.init(key: 42, modifiers: UInt32(cmdKey), label: "L"), to: .lock))
        XCTAssertEqual(VaultShortcuts(defaults: defaults).bindings[.lock], lock)
        func key(_ code: Int, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ",
                isARepeat: false, keyCode: UInt16(code)))
        }
        shortcuts.recording = .toggle
        shortcuts.handle(try key(kVK_Space, [.command]), action: .toggle)
        XCTAssertEqual(shortcuts.recording, .toggle)
        shortcuts.handle(try key(kVK_Escape), action: .toggle)
        XCTAssertNil(shortcuts.recording)
        XCTAssertEqual(shortcuts.bindings[.toggle], GlobalAction.toggle.standard)
        shortcuts.recording = .toggle
        shortcuts.handle(try key(kVK_Space, [.control, .option]), action: .toggle)
        XCTAssertEqual(VaultShortcuts(defaults: defaults).bindings[.toggle]?.display, "⌃⌥Space")
        shortcuts.recording = .toggle
        shortcuts.handle(try key(kVK_Delete), action: .toggle)
        XCTAssertNil(VaultShortcuts(defaults: defaults).bindings[.toggle])
        XCTAssertNil(shortcuts.recording)
    }

    func testChangingClipboardTimeoutCannotProlongAnExistingCopy() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let clipboard = ExpiringClipboard(board: board, lifetime: 2)
        try clipboard.copy("fixture")
        clipboard.setLifetime(0.05)
        clipboard.setLifetime(2)
        clipboard.setLifetime(1)
        try await Task.sleep(for: .milliseconds(160))
        XCTAssertNil(board.string(forType: .string))
        try clipboard.copy("fixture")
        board.clearContents()
        board.setString("newer", forType: .string)
        clipboard.setLifetime(0.001)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(board.string(forType: .string), "newer")
    }
}
