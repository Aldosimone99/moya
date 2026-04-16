import UIKit
import CoreImage
import Vision
import ImageIO

struct SmartVintageLook {
    let brightness: CGFloat
    let contrast: CGFloat
    let saturation: CGFloat
    let exposure: CGFloat
    let shadows: CGFloat
    let fade: CGFloat
    let blackLift: CGFloat
    let coolTint: CGFloat
    let vignetteIntensity: CGFloat
    let blurIntensity: CGFloat
    let filmGrainIntensity: CGFloat
    let filmGrainSize: CGFloat
    let skinProtection: CGFloat
    let smoothAreaProtection: CGFloat

    init(
        brightness: CGFloat,
        contrast: CGFloat,
        saturation: CGFloat,
        exposure: CGFloat,
        shadows: CGFloat,
        fade: CGFloat,
        blackLift: CGFloat,
        coolTint: CGFloat,
        vignetteIntensity: CGFloat,
        blurIntensity: CGFloat,
        filmGrainIntensity: CGFloat,
        filmGrainSize: CGFloat,
        skinProtection: CGFloat = 0.0,
        smoothAreaProtection: CGFloat = 0.0
    ) {
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.exposure = exposure
        self.shadows = shadows
        self.fade = fade
        self.blackLift = blackLift
        self.coolTint = coolTint
        self.vignetteIntensity = vignetteIntensity
        self.blurIntensity = blurIntensity
        self.filmGrainIntensity = filmGrainIntensity
        self.filmGrainSize = filmGrainSize
        self.skinProtection = skinProtection
        self.smoothAreaProtection = smoothAreaProtection
    }

    static let neutral = SmartVintageLook(
        brightness: 0.0,
        contrast: 1.0,
        saturation: 1.0,
        exposure: 0.0,
        shadows: 0.0,
        fade: 0.0,
        blackLift: 0.0,
        coolTint: 0.0,
        vignetteIntensity: 0.0,
        blurIntensity: 0.0,
        filmGrainIntensity: 0.0,
        filmGrainSize: 1.0,
        skinProtection: 0.0,
        smoothAreaProtection: 0.0
    )

    var isNeutral: Bool {
        abs(brightness) < 0.0001 &&
        abs(contrast - 1.0) < 0.0001 &&
        abs(saturation - 1.0) < 0.0001 &&
        abs(exposure) < 0.0001 &&
        abs(shadows) < 0.0001 &&
        abs(fade) < 0.0001 &&
        abs(blackLift) < 0.0001 &&
        abs(coolTint) < 0.0001 &&
        abs(vignetteIntensity) < 0.0001 &&
        abs(blurIntensity) < 0.0001 &&
        abs(filmGrainIntensity) < 0.0001 &&
        abs(filmGrainSize - 1.0) < 0.0001 &&
        abs(skinProtection) < 0.0001 &&
        abs(smoothAreaProtection) < 0.0001
    }

    func scaled(by amount: CGFloat) -> SmartVintageLook {
        let normalizedAmount = SmartVintageEngine.shared.clamped(amount, min: 0.0, max: 1.0)

        return SmartVintageLook(
            brightness: brightness * normalizedAmount,
            contrast: 1.0 + ((contrast - 1.0) * normalizedAmount),
            saturation: 1.0 + ((saturation - 1.0) * normalizedAmount),
            exposure: exposure * normalizedAmount,
            shadows: shadows * normalizedAmount,
            fade: fade * normalizedAmount,
            blackLift: blackLift * normalizedAmount,
            coolTint: coolTint * normalizedAmount,
            vignetteIntensity: vignetteIntensity * normalizedAmount,
            blurIntensity: blurIntensity * normalizedAmount,
            filmGrainIntensity: filmGrainIntensity * normalizedAmount,
            filmGrainSize: 1.0 + ((filmGrainSize - 1.0) * normalizedAmount),
            skinProtection: skinProtection * normalizedAmount,
            smoothAreaProtection: smoothAreaProtection * normalizedAmount
        )
    }
}

final class SmartVintageEngine {
    static let shared = SmartVintageEngine()

    private let context = CIContext(options: [
        .useSoftwareRenderer: false,
        .cacheIntermediates: false
    ])

    private init() {}

    func recommendLook(for image: UIImage, filterName: String?) -> SmartVintageLook {
        let analysis = analyze(image: image)
        let isStandalone = filterName == nil || filterName == "Normale"

        if isStandalone {
            return buildAutoLook(from: analysis)
        }

        let family = VintageFilterFamily(name: filterName, analysis: analysis)
        return buildLook(from: analysis, family: family, isStandalone: isStandalone)
    }

    private func buildAutoLook(from analysis: VintageImageAnalysis) -> SmartVintageLook {
        let portraitProtection = max(
            smoothstep(analysis.faceCoverage, lower: 0.015, upper: 0.11),
            smoothstep(analysis.centerLuminance - analysis.averageLuminance, lower: 0.05, upper: 0.18) * 0.45
        )
        let darkScene = smoothstep(0.48 - analysis.averageLuminance, lower: 0.0, upper: 0.24)
        let brightScene = smoothstep(analysis.averageLuminance - 0.62, lower: 0.0, upper: 0.24)
        let flatScene = smoothstep(0.34 - analysis.dynamicRange, lower: 0.0, upper: 0.20)
        let harshScene = smoothstep(analysis.dynamicRange - 0.58, lower: 0.0, upper: 0.18)
        let smoothScene = smoothstep(0.14 - analysis.detailScore, lower: 0.0, upper: 0.12) *
            smoothstep(analysis.averageLuminance, lower: 0.42, upper: 0.82)

        let exposure = clamped((0.09 * darkScene) - (0.05 * brightScene), min: -0.06, max: 0.10)
        let shadows = clamped((0.05 * darkScene) + (0.02 * flatScene), min: 0.0, max: 0.08)
        let contrast = clamped(1.0 + (0.04 * flatScene) - (0.05 * harshScene), min: 0.95, max: 1.04)
        let blackLift = clamped(
            0.016 + (0.020 * flatScene) + (0.010 * harshScene) - (0.010 * portraitProtection),
            min: 0.010,
            max: 0.040
        )
        let vignetteIntensity = clamped(
            0.016 + (0.018 * (1.0 - smoothScene)) + (0.006 * harshScene),
            min: 0.012,
            max: 0.045
        )

        return SmartVintageLook(
            brightness: 0.0,
            contrast: contrast,
            saturation: 1.0,
            exposure: exposure,
            shadows: shadows,
            fade: 0.0,
            blackLift: blackLift,
            coolTint: 0.0,
            vignetteIntensity: vignetteIntensity,
            blurIntensity: 0.0,
            filmGrainIntensity: 0.0,
            filmGrainSize: 1.0,
            skinProtection: 0.0,
            smoothAreaProtection: smoothScene
        )
    }

    private func buildLook(from analysis: VintageImageAnalysis, family: VintageFilterFamily, isStandalone: Bool) -> SmartVintageLook {
        let baseLook = baseLook(for: family)
        let portraitProtection = max(
            smoothstep(analysis.faceCoverage, lower: 0.015, upper: 0.11),
            smoothstep(analysis.centerLuminance - analysis.averageLuminance, lower: 0.05, upper: 0.18) * 0.45
        )
        let indoorProtection = smoothstep(0.50 - analysis.averageLuminance, lower: 0.02, upper: 0.22) *
            smoothstep(0.50 - analysis.dynamicRange, lower: 0.0, upper: 0.24)
        let warmPortraitProtection = smoothstep(analysis.centerWarmth, lower: 0.06, upper: 0.20) * portraitProtection
        let softSceneProtection = smoothstep(0.38 - analysis.dynamicRange, lower: 0.0, upper: 0.16)
        let mixedIndoorProtection = (indoorProtection * 0.8) + (warmPortraitProtection * 0.2)
        let rawSceneProtection = max(portraitProtection, mixedIndoorProtection)
        let sceneProtection = clamped(rawSceneProtection, min: 0.0, max: 1.0)
        let luminanceConfidence = smoothstep(analysis.averageLuminance, lower: 0.52, upper: 0.78)
        let dynamicRangeConfidence = smoothstep(analysis.dynamicRange, lower: 0.42, upper: 0.72)
        let portraitPenalty = 1.0 - (portraitProtection * 0.5)
        let outdoorConfidence = luminanceConfidence * dynamicRangeConfidence * portraitPenalty
        let subjectRichness = smoothstep(
            analysis.centerSaturation - analysis.averageSaturation,
            lower: -0.02,
            upper: 0.18
        )
        let faceWarmthRisk = smoothstep(analysis.faceWarmth, lower: 0.05, upper: 0.20)
        let faceSaturationRisk = smoothstep(analysis.faceSaturation, lower: 0.22, upper: 0.60)
        let orangeFaceRisk = faceWarmthRisk * (0.55 + (faceSaturationRisk * 0.45))
        let lowDetailProtection = smoothstep(0.14 - analysis.detailScore, lower: 0.0, upper: 0.12)
        let brightSmoothProtection = lowDetailProtection *
            smoothstep(analysis.averageLuminance, lower: 0.42, upper: 0.82)
        let smoothSceneProtection = clamped(
            max(softSceneProtection * 0.7, brightSmoothProtection),
            min: 0.0,
            max: 1.0
        )

        let standaloneMultiplier: CGFloat = isStandalone ? 1.0 : 0.74
        let sceneBalance = 0.42 +
            (outdoorConfidence * 0.32) +
            (subjectRichness * 0.10) -
            (sceneProtection * 0.34) -
            (softSceneProtection * 0.16) -
            (smoothSceneProtection * 0.18)
        let rawStyleStrength = baseStrength(for: family) * standaloneMultiplier * sceneBalance
        let minimumStyleStrength: CGFloat = isStandalone ? 0.18 : 0.10
        let maximumStyleStrength: CGFloat = isStandalone ? 0.72 : 0.50
        let styleStrength = clamped(rawStyleStrength, min: minimumStyleStrength, max: maximumStyleStrength)

        var look = scale(baseLook, amount: styleStrength)

        if analysis.averageLuminance < 0.34 {
            look = SmartVintageLook(
                brightness: look.brightness + 0.004,
                contrast: min(1.0, look.contrast + 0.02),
                saturation: min(1.0, look.saturation + 0.01),
                exposure: look.exposure + 0.05,
                shadows: look.shadows + 0.03,
                fade: max(0.0, look.fade - 0.02),
                blackLift: max(0.0, look.blackLift - 0.025),
                coolTint: look.coolTint * 0.75,
                vignetteIntensity: max(0.0, look.vignetteIntensity - 0.02),
                blurIntensity: 0.0,
                filmGrainIntensity: max(0.0, look.filmGrainIntensity - 0.01),
                filmGrainSize: look.filmGrainSize
            )
        } else if analysis.averageLuminance > 0.68 && outdoorConfidence > 0.2 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: max(0.90, look.contrast - 0.01),
                saturation: max(0.86, look.saturation - 0.015),
                exposure: look.exposure - 0.03,
                shadows: look.shadows + 0.015,
                fade: look.fade + 0.015,
                blackLift: look.blackLift + 0.01,
                coolTint: look.coolTint,
                vignetteIntensity: look.vignetteIntensity + 0.01,
                blurIntensity: look.blurIntensity,
                filmGrainIntensity: look.filmGrainIntensity + 0.008,
                filmGrainSize: look.filmGrainSize
            )
        }

        if analysis.dynamicRange < 0.34 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: min(1.0, look.contrast + 0.03),
                saturation: min(1.0, look.saturation + 0.015),
                exposure: look.exposure + 0.01,
                shadows: max(0.0, look.shadows - 0.01),
                fade: max(0.0, look.fade - 0.015),
                blackLift: max(0.0, look.blackLift - 0.02),
                coolTint: look.coolTint * 0.7,
                vignetteIntensity: max(0.0, look.vignetteIntensity - 0.01),
                blurIntensity: 0.0,
                filmGrainIntensity: max(0.0, look.filmGrainIntensity - 0.01),
                filmGrainSize: look.filmGrainSize
            )
        }

        if analysis.averageSaturation > 0.58 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: look.contrast,
                saturation: max(0.88, look.saturation - 0.03),
                exposure: look.exposure,
                shadows: look.shadows,
                fade: look.fade + 0.008,
                blackLift: look.blackLift,
                coolTint: look.coolTint,
                vignetteIntensity: look.vignetteIntensity,
                blurIntensity: look.blurIntensity,
                filmGrainIntensity: look.filmGrainIntensity,
                filmGrainSize: look.filmGrainSize
            )
        } else if analysis.averageSaturation < 0.16 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: min(1.0, look.contrast + 0.015),
                saturation: min(1.0, look.saturation + 0.03),
                exposure: look.exposure + 0.01,
                shadows: look.shadows,
                fade: max(0.0, look.fade - 0.01),
                blackLift: max(0.0, look.blackLift - 0.01),
                coolTint: look.coolTint,
                vignetteIntensity: look.vignetteIntensity,
                blurIntensity: 0.0,
                filmGrainIntensity: max(0.0, look.filmGrainIntensity - 0.005),
                filmGrainSize: look.filmGrainSize
            )
        }

        if analysis.centerWarmth > 0.10 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: look.contrast,
                saturation: look.saturation,
                exposure: look.exposure + 0.01,
                shadows: look.shadows,
                fade: max(0.0, look.fade - 0.01),
                blackLift: max(0.0, look.blackLift - 0.01),
                coolTint: look.coolTint + 0.035,
                vignetteIntensity: look.vignetteIntensity,
                blurIntensity: 0.0,
                filmGrainIntensity: max(0.0, look.filmGrainIntensity - 0.01),
                filmGrainSize: look.filmGrainSize
            )
        } else if analysis.warmth < -0.10 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: look.contrast,
                saturation: max(0.88, look.saturation - 0.01),
                exposure: look.exposure,
                shadows: look.shadows,
                fade: look.fade + 0.01,
                blackLift: look.blackLift,
                coolTint: look.coolTint + 0.012,
                vignetteIntensity: look.vignetteIntensity,
                blurIntensity: look.blurIntensity,
                filmGrainIntensity: look.filmGrainIntensity,
                filmGrainSize: look.filmGrainSize
            )
        }

        if sceneProtection > 0.22 {
            let reduction = clamped((sceneProtection - 0.22) / 0.78, min: 0.0, max: 1.0)
            look = SmartVintageLook(
                brightness: look.brightness + (0.004 * reduction),
                contrast: blend(look.contrast, to: 0.99, amount: 0.55 * reduction),
                saturation: blend(look.saturation, to: 0.98, amount: 0.60 * reduction),
                exposure: look.exposure + (0.035 * reduction),
                shadows: look.shadows * (1.0 - (0.45 * reduction)),
                fade: look.fade * (1.0 - (0.70 * reduction)),
                blackLift: look.blackLift * (1.0 - (0.72 * reduction)),
                coolTint: look.coolTint * (1.0 - (0.82 * reduction)),
                vignetteIntensity: look.vignetteIntensity * (1.0 - (0.75 * reduction)),
                blurIntensity: 0.0,
                filmGrainIntensity: look.filmGrainIntensity * (1.0 - (0.68 * reduction)),
                filmGrainSize: blend(look.filmGrainSize, to: 0.92, amount: 0.30 * reduction)
            )
        }

        if analysis.faceCoverage > 0.04 {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: min(1.0, look.contrast + 0.015),
                saturation: blend(look.saturation, to: 0.98, amount: 0.25),
                exposure: look.exposure + 0.02,
                shadows: max(0.0, look.shadows - 0.015),
                fade: max(0.0, look.fade - 0.008),
                blackLift: max(0.0, look.blackLift - 0.010),
                coolTint: look.coolTint * 0.7,
                vignetteIntensity: max(0.0, look.vignetteIntensity - 0.012),
                blurIntensity: 0.0,
                filmGrainIntensity: max(0.0, look.filmGrainIntensity - 0.01),
                filmGrainSize: max(0.80, look.filmGrainSize)
            )
        }

        if orangeFaceRisk > 0.04 {
            let faceExposureBias: CGFloat = analysis.faceLuminance > 0.56 ? -0.01 : 0.0
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: blend(look.contrast, to: 0.975, amount: 0.14 * orangeFaceRisk),
                saturation: blend(look.saturation, to: 0.86, amount: 0.82 * orangeFaceRisk),
                exposure: look.exposure + faceExposureBias,
                shadows: look.shadows,
                fade: look.fade * (1.0 - (0.45 * orangeFaceRisk)),
                blackLift: max(0.0, look.blackLift - (0.03 * orangeFaceRisk)),
                coolTint: look.coolTint + (0.018 + (0.028 * orangeFaceRisk)),
                vignetteIntensity: look.vignetteIntensity,
                blurIntensity: 0.0,
                filmGrainIntensity: look.filmGrainIntensity * (1.0 - (0.75 * orangeFaceRisk)),
                filmGrainSize: max(0.82, look.filmGrainSize)
            )
        }

        if isStandalone {
            let rawStandaloneBoost = 0.22 + (subjectRichness * 0.12) - (sceneProtection * 0.10)
            let standaloneBoost = clamped(rawStandaloneBoost, min: 0.12, max: 0.28)
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: blend(look.contrast, to: 0.93, amount: standaloneBoost * 0.42),
                saturation: blend(look.saturation, to: 0.91, amount: standaloneBoost * 0.55),
                exposure: look.exposure + (analysis.averageLuminance < 0.34 ? 0.01 : 0.0),
                shadows: look.shadows + 0.02,
                fade: look.fade + (0.028 * standaloneBoost),
                blackLift: look.blackLift + (0.022 * standaloneBoost),
                coolTint: max(look.coolTint, 0.018),
                vignetteIntensity: look.vignetteIntensity + (0.026 * standaloneBoost),
                blurIntensity: 0.0,
                filmGrainIntensity: look.filmGrainIntensity + (0.040 * standaloneBoost),
                filmGrainSize: blend(look.filmGrainSize, to: 0.82, amount: standaloneBoost * 0.72)
            )
        } else if family == .analogSunlight || family == .classic {
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: blend(look.contrast, to: 0.98, amount: 0.20),
                saturation: blend(look.saturation, to: 0.97, amount: 0.28),
                exposure: look.exposure + 0.005,
                shadows: max(0.0, look.shadows - 0.004),
                fade: max(0.0, look.fade - 0.006),
                blackLift: max(0.0, look.blackLift - 0.006),
                coolTint: look.coolTint * 0.55,
                vignetteIntensity: max(0.0, look.vignetteIntensity - 0.006),
                blurIntensity: 0.0,
                filmGrainIntensity: max(0.0, look.filmGrainIntensity - 0.008),
                filmGrainSize: max(0.84, look.filmGrainSize)
            )
        }

        if smoothSceneProtection > 0.16 {
            let reduction = clamped((smoothSceneProtection - 0.16) / 0.84, min: 0.0, max: 1.0)
            look = SmartVintageLook(
                brightness: look.brightness,
                contrast: blend(look.contrast, to: 0.97, amount: 0.12 * reduction),
                saturation: blend(look.saturation, to: 0.95, amount: 0.12 * reduction),
                exposure: look.exposure,
                shadows: look.shadows,
                fade: look.fade * (1.0 - (0.45 * reduction)),
                blackLift: look.blackLift * (1.0 - (0.42 * reduction)),
                coolTint: look.coolTint * (1.0 - (0.18 * reduction)),
                vignetteIntensity: look.vignetteIntensity * (1.0 - (0.22 * reduction)),
                blurIntensity: 0.0,
                filmGrainIntensity: look.filmGrainIntensity * (1.0 - (0.82 * reduction)),
                filmGrainSize: blend(look.filmGrainSize, to: 0.94, amount: 0.40 * reduction)
            )
        }

        let faceSensitiveScene = analysis.faceCoverage > 0.02 || orangeFaceRisk > 0.10
        let smoothSensitiveScene = smoothSceneProtection > 0.12 || analysis.detailScore < 0.10
        let finalBrightness = clamped(look.brightness, min: -0.02, max: 0.03)
        let finalContrast = clamped(look.contrast, min: 0.90, max: 1.0)
        let finalSaturation = clamped(look.saturation, min: 0.82, max: 1.0)
        let finalExposure = clamped(look.exposure, min: -0.10, max: 0.10)
        let finalShadows = clamped(look.shadows, min: 0.0, max: 0.10)
        let finalFade = clamped(look.fade, min: 0.0, max: 0.14)
        let finalBlackLift = clamped(look.blackLift, min: 0.0, max: 0.12)
        let finalCoolTint: CGFloat = 0.0
        let finalVignette = clamped(look.vignetteIntensity, min: 0.0, max: 0.10)
        let protectedGrain = smoothSensitiveScene || faceSensitiveScene ? 0.0 : look.filmGrainIntensity * 0.35
        let finalFilmGrainIntensity = clamped(protectedGrain, min: 0.0, max: 0.05)
        let finalFilmGrainSize = clamped(look.filmGrainSize, min: 0.82, max: 1.0)
        let finalSkinProtection = clamped(
            max(orangeFaceRisk * 0.95, portraitProtection * 0.30),
            min: 0.0,
            max: 1.0
        )
        let finalSmoothAreaProtection = clamped(smoothSceneProtection, min: 0.0, max: 1.0)

        return SmartVintageLook(
            brightness: finalBrightness,
            contrast: finalContrast,
            saturation: finalSaturation,
            exposure: finalExposure,
            shadows: finalShadows,
            fade: finalFade,
            blackLift: finalBlackLift,
            coolTint: finalCoolTint,
            vignetteIntensity: finalVignette,
            blurIntensity: 0.0,
            filmGrainIntensity: finalFilmGrainIntensity,
            filmGrainSize: finalFilmGrainSize,
            skinProtection: finalSkinProtection,
            smoothAreaProtection: finalSmoothAreaProtection
        )
    }

    private func baseLook(for family: VintageFilterFamily) -> SmartVintageLook {
        switch family {
        case .autoRoll:
            return SmartVintageLook(
                brightness: 0.0,
                contrast: 0.93,
                saturation: 0.93,
                exposure: -0.02,
                shadows: 0.04,
                fade: 0.05,
                blackLift: 0.05,
                coolTint: 0.02,
                vignetteIntensity: 0.04,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.10,
                filmGrainSize: 0.82
            )
        case .expired:
            return SmartVintageLook(
                brightness: -0.002,
                contrast: 0.95,
                saturation: 0.95,
                exposure: -0.04,
                shadows: 0.04,
                fade: 0.05,
                blackLift: 0.05,
                coolTint: 0.03,
                vignetteIntensity: 0.025,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.07,
                filmGrainSize: 0.90
            )
        case .film:
            return SmartVintageLook(
                brightness: -0.001,
                contrast: 0.97,
                saturation: 0.96,
                exposure: -0.025,
                shadows: 0.025,
                fade: 0.03,
                blackLift: 0.03,
                coolTint: 0.015,
                vignetteIntensity: 0.015,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.05,
                filmGrainSize: 0.84
            )
        case .cinematic:
            return SmartVintageLook(
                brightness: -0.002,
                contrast: 0.96,
                saturation: 0.95,
                exposure: -0.03,
                shadows: 0.03,
                fade: 0.035,
                blackLift: 0.035,
                coolTint: 0.02,
                vignetteIntensity: 0.02,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.055,
                filmGrainSize: 0.82
            )
        case .sicilianMood:
            return SmartVintageLook(
                brightness: 0.0,
                contrast: 0.97,
                saturation: 0.97,
                exposure: -0.015,
                shadows: 0.02,
                fade: 0.02,
                blackLift: 0.02,
                coolTint: 0.0,
                vignetteIntensity: 0.012,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.045,
                filmGrainSize: 0.78
            )
        case .analogSunlight:
            return SmartVintageLook(
                brightness: 0.0,
                contrast: 0.98,
                saturation: 0.98,
                exposure: -0.01,
                shadows: 0.015,
                fade: 0.018,
                blackLift: 0.015,
                coolTint: -0.015,
                vignetteIntensity: 0.010,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.04,
                filmGrainSize: 0.74
            )
        case .classic:
            return SmartVintageLook(
                brightness: -0.001,
                contrast: 0.97,
                saturation: 0.96,
                exposure: -0.02,
                shadows: 0.025,
                fade: 0.03,
                blackLift: 0.03,
                coolTint: 0.012,
                vignetteIntensity: 0.015,
                blurIntensity: 0.0,
                filmGrainIntensity: 0.05,
                filmGrainSize: 0.80
            )
        }
    }

    private func baseStrength(for family: VintageFilterFamily) -> CGFloat {
        switch family {
        case .autoRoll:
            return 0.60
        case .expired:
            return 0.90
        case .film:
            return 0.72
        case .cinematic:
            return 0.78
        case .sicilianMood:
            return 0.58
        case .analogSunlight:
            return 0.48
        case .classic:
            return 0.62
        }
    }

    private func scale(_ look: SmartVintageLook, amount: CGFloat) -> SmartVintageLook {
        let normalizedAmount = clamped(amount, min: 0.0, max: 1.0)

        return SmartVintageLook(
            brightness: look.brightness * normalizedAmount,
            contrast: blend(1.0, to: look.contrast, amount: normalizedAmount),
            saturation: blend(1.0, to: look.saturation, amount: normalizedAmount),
            exposure: look.exposure * normalizedAmount,
            shadows: look.shadows * normalizedAmount,
            fade: look.fade * normalizedAmount,
            blackLift: look.blackLift * normalizedAmount,
            coolTint: look.coolTint * normalizedAmount,
            vignetteIntensity: look.vignetteIntensity * normalizedAmount,
            blurIntensity: look.blurIntensity * normalizedAmount,
            filmGrainIntensity: look.filmGrainIntensity * normalizedAmount,
            filmGrainSize: blend(1.0, to: look.filmGrainSize, amount: normalizedAmount)
        )
    }

    private func blend(_ value: CGFloat, to target: CGFloat, amount: CGFloat) -> CGFloat {
        let normalizedAmount = clamped(amount, min: 0.0, max: 1.0)
        return value + ((target - value) * normalizedAmount)
    }

    private func smoothstep(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        guard upper > lower else {
            return value >= upper ? 1.0 : 0.0
        }

        let normalizedValue = clamped((value - lower) / (upper - lower), min: 0.0, max: 1.0)
        return normalizedValue * normalizedValue * (3.0 - (2.0 * normalizedValue))
    }

    private func analyze(image: UIImage) -> VintageImageAnalysis {
        guard let ciImage = CIImage(image: image) else {
            return .fallback
        }

        let extent = ciImage.extent
        let average = sampleColor(
            filterName: "CIAreaAverage",
            image: ciImage,
            extent: extent
        ) ?? RGBSample(r: 0.5, g: 0.5, b: 0.5)
        let centerExtent = CGRect(
            x: extent.origin.x + (extent.width * 0.22),
            y: extent.origin.y + (extent.height * 0.18),
            width: extent.width * 0.56,
            height: extent.height * 0.56
        ).integral
        let centerAverage = sampleColor(
            filterName: "CIAreaAverage",
            image: ciImage,
            extent: centerExtent
        ) ?? average
        let minimum = sampleColor(
            filterName: "CIAreaMinimum",
            image: ciImage,
            extent: extent
        ) ?? RGBSample(r: 0.1, g: 0.1, b: 0.1)
        let maximum = sampleColor(
            filterName: "CIAreaMaximum",
            image: ciImage,
            extent: extent
        ) ?? RGBSample(r: 0.9, g: 0.9, b: 0.9)

        let faceMetrics = detectFaceMetrics(in: image, ciImage: ciImage)

        let averageLuminance = luminance(for: average)
        let minimumLuminance = luminance(for: minimum)
        let maximumLuminance = luminance(for: maximum)
        let dynamicRange = max(0.0, maximumLuminance - minimumLuminance)

        let maxChannel = max(average.r, max(average.g, average.b))
        let minChannel = min(average.r, min(average.g, average.b))
        let averageSaturation = maxChannel > 0.0001 ? (maxChannel - minChannel) / maxChannel : 0.0
        let warmth = average.r - average.b
        let centerMaxChannel = max(centerAverage.r, max(centerAverage.g, centerAverage.b))
        let centerMinChannel = min(centerAverage.r, min(centerAverage.g, centerAverage.b))
        let centerSaturation = centerMaxChannel > 0.0001 ? (centerMaxChannel - centerMinChannel) / centerMaxChannel : 0.0
        let centerWarmth = centerAverage.r - centerAverage.b
        let centerLuminance = luminance(for: centerAverage)
        let edgeImage = ciImage.applyingFilter("CIEdges", parameters: ["inputIntensity": 1.0])
        let edgeAverage = sampleColor(
            filterName: "CIAreaAverage",
            image: edgeImage,
            extent: extent
        ) ?? RGBSample(r: 0.08, g: 0.08, b: 0.08)
        let detailScore = clamped(luminance(for: edgeAverage) * 1.8, min: 0.0, max: 1.0)

        return VintageImageAnalysis(
            averageLuminance: averageLuminance,
            dynamicRange: dynamicRange,
            averageSaturation: averageSaturation,
            warmth: warmth,
            detailScore: detailScore,
            faceCoverage: faceMetrics.coverage,
            faceLuminance: faceMetrics.luminance,
            faceSaturation: faceMetrics.saturation,
            faceWarmth: faceMetrics.warmth,
            centerLuminance: centerLuminance,
            centerSaturation: centerSaturation,
            centerWarmth: centerWarmth
        )
    }

    private func sampleColor(filterName: String, image: CIImage, extent: CGRect) -> RGBSample? {
        guard let filter = CIFilter(name: filterName) else {
            return nil
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: extent), forKey: kCIInputExtentKey)

        guard let output = filter.outputImage else {
            return nil
        }

        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        return RGBSample(
            r: Double(bitmap[0]) / 255.0,
            g: Double(bitmap[1]) / 255.0,
            b: Double(bitmap[2]) / 255.0
        )
    }

    private func detectFaceMetrics(in image: UIImage, ciImage: CIImage) -> FaceMetrics {
        guard let cgImage = image.cgImage else {
            return .fallback
        }

        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(
            cgImage: cgImage,
            orientation: CGImagePropertyOrientation(image.imageOrientation),
            options: [:]
        )

        do {
            try handler.perform([request])
            guard let observations = request.results as? [VNFaceObservation], !observations.isEmpty else {
                return .fallback
            }

            let totalCoverage = observations.reduce(CGFloat(0.0)) { partial, observation in
                partial + (observation.boundingBox.width * observation.boundingBox.height)
            }

            let largestFace = observations.max { lhs, rhs in
                (lhs.boundingBox.width * lhs.boundingBox.height) < (rhs.boundingBox.width * rhs.boundingBox.height)
            }
            let faceSample = largestFace.flatMap { observation -> RGBSample? in
                let faceRect = denormalizedFaceRect(for: observation.boundingBox, in: ciImage.extent)
                let expandedFaceRect = expandFaceRect(faceRect, within: ciImage.extent)
                return sampleColor(filterName: "CIAreaAverage", image: ciImage, extent: expandedFaceRect)
            }

            let faceLuminance = faceSample.map(luminance(for:)) ?? 0.0
            let faceSaturation = faceSample.map(saturation(for:)) ?? 0.0
            let faceWarmth = faceSample.map { CGFloat($0.r - $0.b) } ?? 0.0

            return FaceMetrics(
                coverage: clamped(totalCoverage, min: 0.0, max: 1.0),
                luminance: faceLuminance,
                saturation: faceSaturation,
                warmth: faceWarmth
            )
        } catch {
            return .fallback
        }
    }

    private func luminance(for color: RGBSample) -> CGFloat {
        CGFloat((0.2126 * color.r) + (0.7152 * color.g) + (0.0722 * color.b))
    }

    private func saturation(for color: RGBSample) -> CGFloat {
        let maxChannel = max(color.r, max(color.g, color.b))
        let minChannel = min(color.r, min(color.g, color.b))
        return maxChannel > 0.0001 ? CGFloat((maxChannel - minChannel) / maxChannel) : 0.0
    }

    private func denormalizedFaceRect(for boundingBox: CGRect, in extent: CGRect) -> CGRect {
        CGRect(
            x: extent.origin.x + (boundingBox.origin.x * extent.width),
            y: extent.origin.y + (boundingBox.origin.y * extent.height),
            width: boundingBox.width * extent.width,
            height: boundingBox.height * extent.height
        ).integral
    }

    private func expandFaceRect(_ rect: CGRect, within extent: CGRect) -> CGRect {
        let expandedRect = rect.insetBy(dx: -rect.width * 0.18, dy: -rect.height * 0.22)
        return expandedRect.intersection(extent).integral
    }

    fileprivate func clamped(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        Swift.max(lower, Swift.min(upper, value))
    }
}

private struct VintageImageAnalysis {
    let averageLuminance: CGFloat
    let dynamicRange: CGFloat
    let averageSaturation: CGFloat
    let warmth: CGFloat
    let detailScore: CGFloat
    let faceCoverage: CGFloat
    let faceLuminance: CGFloat
    let faceSaturation: CGFloat
    let faceWarmth: CGFloat
    let centerLuminance: CGFloat
    let centerSaturation: CGFloat
    let centerWarmth: CGFloat

    static let fallback = VintageImageAnalysis(
        averageLuminance: 0.5,
        dynamicRange: 0.5,
        averageSaturation: 0.35,
        warmth: 0.0,
        detailScore: 0.28,
        faceCoverage: 0.0,
        faceLuminance: 0.5,
        faceSaturation: 0.25,
        faceWarmth: 0.0,
        centerLuminance: 0.52,
        centerSaturation: 0.35,
        centerWarmth: 0.0
    )
}

private struct FaceMetrics {
    let coverage: CGFloat
    let luminance: CGFloat
    let saturation: CGFloat
    let warmth: CGFloat

    static let fallback = FaceMetrics(
        coverage: 0.0,
        luminance: 0.5,
        saturation: 0.25,
        warmth: 0.0
    )
}

private struct RGBSample {
    let r: Double
    let g: Double
    let b: Double
}

private enum VintageFilterFamily: Equatable {
    case autoRoll
    case expired
    case film
    case cinematic
    case sicilianMood
    case analogSunlight
    case classic

    init(name: String?, analysis: VintageImageAnalysis) {
        guard let name, name != "Normale" else {
            if analysis.averageLuminance > 0.62 && analysis.warmth > 0.04 {
                self = .analogSunlight
            } else if analysis.averageLuminance < 0.34 || analysis.dynamicRange < 0.34 {
                self = .film
            } else {
                self = .autoRoll
            }
            return
        }

        if name.hasPrefix("Expired") {
            self = .expired
        } else if name.hasPrefix("Film") {
            self = .film
        } else if name.hasPrefix("Cinematic") {
            self = .cinematic
        } else if name.hasPrefix("Sicilian Mood") {
            self = .sicilianMood
        } else if ["Warm Breeze", "Cinetal", "Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"].contains(name) {
            self = .analogSunlight
        } else {
            self = .classic
        }
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up:
            self = .up
        case .down:
            self = .down
        case .left:
            self = .left
        case .right:
            self = .right
        case .upMirrored:
            self = .upMirrored
        case .downMirrored:
            self = .downMirrored
        case .leftMirrored:
            self = .leftMirrored
        case .rightMirrored:
            self = .rightMirrored
        @unknown default:
            self = .up
        }
    }
}
