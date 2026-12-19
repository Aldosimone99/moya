import Testing
import UIKit
@testable import Simple_Camera

/// Rullino automatico: profilo della scena, scelta del filtro, ricetta e didascalia.
struct AutoRollTests {

    /// Immagine sintetica: cielo in alto, "terra" in basso, con un colore dominante
    static func scene(sky: UIColor, ground: UIColor, size: CGSize = CGSize(width: 300, height: 200)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            sky.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height / 2))
            ground.setFill(); ctx.fill(CGRect(x: 0, y: size.height / 2, width: size.width, height: size.height / 2))
            // Un po' di dettaglio e di gamma (neri e luci)
            UIColor(white: 0.04, alpha: 1).setFill(); ctx.fill(CGRect(x: 10, y: 150, width: 40, height: 40))
            UIColor(white: 0.97, alpha: 1).setFill(); ctx.fill(CGRect(x: 250, y: 10, width: 40, height: 40))
        }
    }

    static let warmScene = scene(sky: UIColor(red: 0.95, green: 0.70, blue: 0.45, alpha: 1),
                                 ground: UIColor(red: 0.55, green: 0.35, blue: 0.20, alpha: 1))
    static let coolScene = scene(sky: UIColor(red: 0.55, green: 0.70, blue: 0.95, alpha: 1),
                                 ground: UIColor(red: 0.20, green: 0.35, blue: 0.50, alpha: 1))
    static let darkScene = scene(sky: UIColor(red: 0.08, green: 0.08, blue: 0.15, alpha: 1),
                                 ground: UIColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1))
    static let grayScene = scene(sky: UIColor(white: 0.7, alpha: 1), ground: UIColor(white: 0.35, alpha: 1))

    @Test func catalogCoversEveryFilter() {
        let names = FilterManager.shared.filters
        #expect(FilmCatalog.entries.count == names.count - 1)
        for entry in FilmCatalog.entries {
            #expect(names[entry.index] == entry.name)
        }
    }

    @Test func statsReadWarmthAndLight() {
        let warm = AutoRoll.analyze(Self.warmScene, useVision: false).stats
        let cool = AutoRoll.analyze(Self.coolScene, useVision: false).stats
        let dark = AutoRoll.analyze(Self.darkScene, useVision: false).stats
        let gray = AutoRoll.analyze(Self.grayScene, useVision: false).stats
        #expect(warm.warmth > 0.15)
        #expect(cool.warmth < -0.15)
        #expect(dark.p50 < 0.2)
        #expect(gray.colorfulness < 0.02)
        #expect(warm.colorfulness > gray.colorfulness)
    }

    @Test(arguments: [AutoRollTests.warmScene, AutoRollTests.coolScene, AutoRollTests.darkScene, AutoRollTests.grayScene])
    func recommendsThreeDifferentFamilies(image: UIImage) {
        let profile = AutoRoll.analyze(image, useVision: false)
        let names = FilterManager.shared.filters
        let candidates = AutoRoll.recommend(for: profile, thumbnail: AutoRoll.thumbnail(image, side: 120))
        #expect(candidates.count == 3)
        let families = Set(candidates.map { AutoRoll.family(of: names[$0.filterIndex]) })
        #expect(families.count == candidates.count)
        // Mai "Normale", mai i filtri esclusi
        for c in candidates {
            #expect(c.filterIndex > 0)
            let traits = FilmCatalog.entries.first { $0.index == c.filterIndex }!.traits
            #expect(AutoRoll.isUsable(traits))
        }
    }

    @Test func colorScenesAreNotTurnedBlackAndWhite() {
        let names = FilterManager.shared.filters
        for image in [Self.warmScene, Self.coolScene] {
            let profile = AutoRoll.analyze(image, useVision: false)
            let first = AutoRoll.recommend(for: profile, thumbnail: AutoRoll.thumbnail(image, side: 120)).first!
            let traits = FilmCatalog.entries.first { $0.index == first.filterIndex }!.traits
            #expect(!traits.monochrome && traits.saturation > 0.3, "Scelto \(names[first.filterIndex])")
        }
    }

    @Test func warmPhotoGetsNoExtraWarmth() {
        // Su una foto già calda il primo filtro non deve scaldare più di un filtro "caldo" tipico
        let profile = AutoRoll.analyze(Self.warmScene, useVision: false)
        let first = AutoRoll.recommend(for: profile, thumbnail: AutoRoll.thumbnail(Self.warmScene, side: 120)).first!
        let traits = FilmCatalog.entries.first { $0.index == first.filterIndex }!.traits
        #expect(traits.warmth < 0.08)
    }

    @Test func recommendationIsDeterministic() {
        let profile = AutoRoll.analyze(Self.coolScene, useVision: false)
        let thumb = AutoRoll.thumbnail(Self.coolScene, side: 120)
        #expect(AutoRoll.recommend(for: profile, thumbnail: thumb) == AutoRoll.recommend(for: profile, thumbnail: thumb))
    }

    @Test func lookCorrectsExposureWithinLimits() {
        let dark = AutoRoll.look(for: AutoRoll.analyze(Self.darkScene, useVision: false))
        let warm = AutoRoll.look(for: AutoRoll.analyze(Self.warmScene, useVision: false))
        #expect(dark.exposure > 0.2 && dark.exposure <= 0.35)
        #expect(abs(warm.exposure) <= 0.35)
        #expect(dark.vignetteIntensity > 0 && dark.blackLift >= 0)
        #expect(dark.filmGrainIntensity == 0)
    }

    @Test func grainOnlyWhenTheFilterHasLittle() {
        let profile = AutoRoll.analyze(Self.darkScene, useVision: false)
        let grainy = FilmTraits(warmth: 0, tint: 0, contrast: 1, brightness: 0, saturation: 1, monochrome: false, skinShift: 0, grain: 0.011)
        let clean = FilmTraits(warmth: 0, tint: 0, contrast: 1, brightness: 0, saturation: 1, monochrome: false, skinShift: 0, grain: 0)
        #expect(AutoRoll.grain(for: profile, traits: grainy) == 0)
        #expect(AutoRoll.grain(for: profile, traits: clean) > 0.3)
    }

    @Test func subjectsFromVisionLabels() {
        #expect(AutoRoll.subjects(from: ["beach", "sky"]) == [.sea, .landscape])
        #expect(AutoRoll.subjects(from: ["food_dessert"]) == [.food])
        #expect(AutoRoll.subjects(from: ["document"]).isEmpty)
    }

    @Test func reasonKeysAreLocalizedAndShort() {
        var profile = AutoRoll.analyze(Self.darkScene, useVision: false)
        profile.subjects = [.city]
        let keys = AutoRoll.reasonKeys(for: profile)
        #expect(keys == ["auto_citta", "auto_luce_bassa"])
        for key in keys + ["auto_spento"] {
            #expect(key.loc != key, "Manca la traduzione di \(key)")
        }
    }

    @Test func portraitAvoidsStrongSkinShift() {
        let base = AutoRoll.analyze(Self.warmScene, useVision: false)
        var portrait = base
        portrait.faceCoverage = 0.2
        let soft = FilmTraits(warmth: 0.03, tint: 0, contrast: 0.95, brightness: 0, saturation: 1, monochrome: false, skinShift: 0.04, grain: 0)
        let strong = FilmTraits(warmth: 0.03, tint: 0, contrast: 0.95, brightness: 0, saturation: 1, monochrome: false, skinShift: 0.20, grain: 0)
        let gap = { (p: AutoRoll.SceneProfile) in
            AutoRoll.score(result: AutoRoll.predicted(p.stats, soft), traits: soft, profile: p)
            - AutoRoll.score(result: AutoRoll.predicted(p.stats, strong), traits: strong, profile: p)
        }
        #expect(gap(portrait) > gap(base) + 0.5)
    }
}
