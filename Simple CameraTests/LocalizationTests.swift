import Testing
import Foundation
@testable import Simple_Camera

/// Ogni lingua ha gli stessi testi: una chiave mancante mostra l'italiano a chi usa un'altra lingua.
struct LocalizationTests {
    private static let languages = ["en", "it", "fr", "es", "de", "ru", "zh-Hans", "zh-HK"]

    private static func table(_ name: String, _ language: String) throws -> [String: String] {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "strings",
                                               subdirectory: nil, localization: language))
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    private static func placeholders(_ text: String) -> [String] {
        text.matches(of: #/%(\d+\$)?[@d]/#).map { String($0.output.0) }.sorted()
    }

    @Test(arguments: languages)
    func everyTextIsTranslated(language: String) throws {
        let italian = try Self.table("Localizable", "it")
        let other = try Self.table("Localizable", language)
        #expect(Set(italian.keys).symmetricDifference(other.keys).isEmpty)
        for (key, text) in other {
            #expect(!text.isEmpty, "\(key)")
            // Un segnaposto in più o in meno fa saltare `String(format:)`
            #expect(Self.placeholders(text) == Self.placeholders(italian[key] ?? ""), "\(key)")
        }
    }

    @Test(arguments: languages)
    func everyPermissionReasonIsTranslated(language: String) throws {
        let table = try Self.table("InfoPlist", language)
        for key in ["NSCameraUsageDescription", "NSMicrophoneUsageDescription",
                    "NSPhotoLibraryAddUsageDescription", "NSPhotoLibraryUsageDescription"] {
            #expect(table[key]?.isEmpty == false, "\(key)")
        }
    }
}
