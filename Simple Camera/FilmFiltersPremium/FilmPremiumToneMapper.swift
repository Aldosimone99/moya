import CoreImage

enum FilmPremiumToneMapper {
    static func normalizeBrightness(of image: CIImage) -> CIImage {
        let originalExtent = image.extent
        var processedImage = image

        // Mantiene i LUT "Film" sotto controllo senza affondare troppo i mezzitoni.
        if let exposureFilter = CIFilter(name: "CIExposureAdjust") {
            exposureFilter.setValue(processedImage, forKey: kCIInputImageKey)
            exposureFilter.setValue(-0.06, forKey: kCIInputEVKey)
            if let outputImage = exposureFilter.outputImage {
                processedImage = outputImage
            }
        }

        // Recupera le alte luci ma rialza leggermente anche le ombre per evitare un look troppo chiuso.
        if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
            highlightShadowFilter.setValue(processedImage, forKey: kCIInputImageKey)
            highlightShadowFilter.setValue(0.82, forKey: "inputHighlightAmount")
            highlightShadowFilter.setValue(0.08, forKey: "inputShadowAmount")
            if let outputImage = highlightShadowFilter.outputImage {
                processedImage = outputImage
            }
        }

        // Curva più bilanciata: tiene a bada i bianchi ma lascia respirare di più i mezzitoni.
        if let toneCurveFilter = CIFilter(name: "CIToneCurve") {
            toneCurveFilter.setValue(processedImage, forKey: kCIInputImageKey)
            toneCurveFilter.setValue(CIVector(x: 0.0, y: 0.0), forKey: "inputPoint0")
            toneCurveFilter.setValue(CIVector(x: 0.25, y: 0.26), forKey: "inputPoint1")
            toneCurveFilter.setValue(CIVector(x: 0.5, y: 0.53), forKey: "inputPoint2")
            toneCurveFilter.setValue(CIVector(x: 0.75, y: 0.77), forKey: "inputPoint3")
            toneCurveFilter.setValue(CIVector(x: 1.0, y: 0.97), forKey: "inputPoint4")
            if let outputImage = toneCurveFilter.outputImage {
                processedImage = outputImage
            }
        }

        return processedImage.cropped(to: originalExtent)
    }
}
