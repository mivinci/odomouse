import Foundation

enum Localization {
    private static let resources: (bundle: Bundle, language: String) = {
        // The packaged app exposes its languages directly to macOS.
        let main = Bundle.main
        if main.url(forResource: "Localizable", withExtension: "strings") != nil {
            return (main, main.preferredLocalizations.first ?? "en")
        }

        // SwiftPM executables may have no language metadata in their main bundle.
        let module = Bundle.module
        let fallback = module.developmentLocalization ?? "en"
        let available = [fallback] + module.localizations.filter { $0 != fallback }
        let preferred = Bundle.preferredLocalizations(from: available, forPreferences: Locale.preferredLanguages)
        let language = preferred.first ?? fallback
        let directory = module.url(forResource: language, withExtension: "lproj")
        return (directory.flatMap(Bundle.init(url:)) ?? module, language)
    }()

    static func text(_ value: String.LocalizationValue) -> String {
        String(localized: value, bundle: resources.bundle)
    }

    static var dateLocale: Locale {
        let current = Locale.autoupdatingCurrent
        var components = Locale.Components(locale: current)
        components.languageComponents = Locale.Language.Components(identifier: resources.language)
        components.languageComponents.region = current.region
        return Locale(components: components)
    }
}
