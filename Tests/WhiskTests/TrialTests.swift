import Darwin
import Foundation
import Testing

@testable import Whisk

@Suite struct TrialTests {
    @Test func trial_only_starts_with_its_own_identity_and_no_installed_whisk() {
        #expect(TrialLaunch.canStart(bundleID: TrialLaunch.trialID, running: [TrialLaunch.trialID]))
        #expect(!TrialLaunch.canStart(bundleID: TrialLaunch.trialID, running: [TrialLaunch.installedID]))
        #expect(!TrialLaunch.canStart(bundleID: TrialLaunch.installedID, running: []))
        #expect(!TrialLaunch.canStart(bundleID: nil, running: []))
    }

    @Test func large_history_navigation_search_and_unabridged_paste() throws {
        let board = ScriptedPasteboard()
        let store = InMemoryHistoryStore()
        let long = String(repeating: "测试内容", count: 50000)
        store.stored = (0..<1500).map { anItem(.text("record " + String($0))) }
        store.stored.append(anItem(.text(long)))
        let capacity = try #require(HistoryCapacity(2000))
        var state = HistoryViewState.empty
        let controller = ClipboardController(
            pasteboard: board, store: store, clock: FakeClock(),
            retention: RetentionPolicy(capacity: capacity), present: { state = $0 }
        )
        #expect(state.cards.count == 1501)
        controller.moveSelection(.next)
        #expect(state.cards[1].isSelected)
        controller.search("测试内容")
        try #require(state.cards.count == 1)
        #expect(state.cards[0].expandedText?.count == 100000)
        #expect(controller.activateSelected())
        #expect(board.written.last == .text(long))

        // Diagnostic only. The test host includes Swift Testing and does not render the UI.
        var usage = rusage()
        if getrusage(RUSAGE_SELF, &usage) == 0 {
            print("Synthetic history test host peak RSS (bytes): \(usage.ru_maxrss)")
        }
    }
}
