import UIKit
import CoreImage
import Vision
import ImageIO

struct SmartVintageLook: Equatable {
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
        let normalizedAmount = Swift.max(0.0, Swift.min(1.0, amount))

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
