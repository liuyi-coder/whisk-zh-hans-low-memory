import Foundation

extension Bundle {
    // A packaged app embeds the resources under Contents/Resources. The
    // native SwiftPM accessor otherwise falls back to the build directory.
    static let whiskResources: Bundle = {
        if let url = Bundle.main.url(forResource: "Whisk_Whisk", withExtension: "bundle"),
            let packaged = Bundle(url: url)
        {
            return packaged
        }
        return .module
    }()
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"
    case french = "fr"
    case system

    static let defaultsKey = "appLanguage"

    var id: String { rawValue }

    var usesSimplifiedChinese: Bool {
        if self == .simplifiedChinese { return true }
        guard self == .system else { return false }
        return Bundle.whiskResources.preferredLocalizations.first == AppLanguage.simplifiedChinese.rawValue
    }

    var label: String {
        switch self {
        case .simplifiedChinese: localized("Simplified Chinese")
        case .english: localized("English")
        case .french: localized("French")
        case .system: localized("Follow System")
        }
    }

    static func stored(in defaults: UserDefaults = .standard) -> AppLanguage {
        guard let value = defaults.string(forKey: defaultsKey) else { return .simplifiedChinese }
        return AppLanguage(rawValue: value) ?? .simplifiedChinese
    }
}

/// User-visible strings resolve through the module's catalogs —
/// `Resources/*.lproj/Localizable.strings`, plural forms in the
/// `.stringsdict` next to it. The selected catalog is bundled with Whisk,
/// so translated text does not depend on a network translation service.
func localized(_ key: String.LocalizationValue, language: AppLanguage = .stored()) -> String {
    guard language != .system,
        let stringsURL = Bundle.whiskResources.url(
            forResource: "Localizable",
            withExtension: "strings",
            subdirectory: nil,
            localization: language.rawValue
        ),
        let bundle = Bundle(url: stringsURL.deletingLastPathComponent())
    else {
        return String(localized: key, bundle: .whiskResources)
    }
    return String(localized: key, bundle: bundle, locale: Locale(identifier: language.rawValue))
}
