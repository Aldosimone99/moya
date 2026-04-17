import CoreImage

enum FilmPremiumToneMapper {
    static func normalizeBrightness(of image: CIImage) -> CIImage {
        let originalExtent = image.extent
        var processedImage = image

        // Riduce leggermente l'esposizione globale dei LUT "Film" che risultano troppo hot.
        if let exposureFilter = CIFilter(name: "CIExposureAdjust") {
            exposureFilter.setValue(processedImage, forKey: kCIInputImageKey)
            exposureFilter.setValue(-0.16, forKey: kCIInputEVKey)
            if let outputImage = exposureFilter.outputImage {
                processedImage = outputImage
            }
        }

        // Recupera un po' le alte luci senza schiacciare troppo i mezzitoni.
        if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
            highlightShadowFilter.setValue(processedImage, forKey: kCIInputImageKey)
            highlightShadowFilter.setValue(0.72, forKey: "inputHighlightAmount")
            highlightShadowFilter.setValue(0.0, forKey: "inputShadowAmount")
            if let outputImage = highlightShadowFilter.outputImage {
                processedImage = outputImage
            }
        }

        // Una curva molto morbida per tenere i bianchi sotto controllo nei preset film premium.
        if let toneCurveFilter = CIFilter(name: "CIToneCurve") {
            toneCurveFilter.setValue(processedImage, forKey: kCIInputImageKey)
            toneCurveFilter.setValue(CIVector(x: 0.0, y: 0.0), forKey: "inputPoint0")
            toneCurveFilter.setValue(CIVector(x: 0.25, y: 0.23), forKey: "inputPoint1")
            toneCurveFilter.setValue(CIVector(x: 0.5, y: 0.48), forKey: "inputPoint2")
            toneCurveFilter.setValue(CIVector(x: 0.75, y: 0.71), forKey: "inputPoint3")
            toneCurveFilter.setValue(CIVector(x: 1.0, y: 0.94), forKey: "inputPoint4")
            if let outputImage = toneCurveFilter.outputImage {
                processedImage = outputImage
            }
        }

        return processedImage.cropped(to: originalExtent)
    }
}
