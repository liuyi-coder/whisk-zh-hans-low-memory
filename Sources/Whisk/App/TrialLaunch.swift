import AppKit

enum TrialLaunch {
    static let installedID = "com.nathanponcet.whisk"
    static let trialID = "com.liuyicoder.whisk.trial"
    static let directory = "Whisk-Trial-1.0.7"

    static func canStart(bundleID: String?, running: [String]) -> Bool {
        bundleID == trialID && !running.contains(installedID)
    }

    static func check() {
        let identity = Bundle.main.bundleIdentifier
        let running = NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        let allowed = canStart(bundleID: identity, running: running)
        // Check packaged resources and isolation without creating a controller or polling.
        if CommandLine.arguments.contains("--smoke-test") {
            guard identity == trialID, !Distribution.current.checksForUpdates,
                (try? HistoryStorage.defaultDirectory().lastPathComponent) == directory,
                Bundle.whiskResources.bundleURL.path.hasPrefix(Bundle.main.bundleURL.path + "/Contents/Resources/"),
                localized("Clipboard Access", language: .simplifiedChinese) == "剪贴板访问权限",
                CopySoundOption.allCases.allSatisfy({
                    CopySoundFeedback.soundURL(for: $0) != nil
                })
            else { exit(1) }
            print("Trial smoke passed. Launch allowed: \(allowed)")
            exit(0)
        }
        guard allowed else {
            let alert = NSAlert()
            alert.messageText =
                identity == trialID
                ? localized("Quit the installed Whisk first") : localized("Invalid trial application identifier")
            alert.informativeText = localized(
                "Only Whisk Trial will quit. Your existing history and settings will stay unchanged.")
            alert.addButton(withTitle: localized("Quit Whisk Trial"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            exit(0)
        }
    }
}
