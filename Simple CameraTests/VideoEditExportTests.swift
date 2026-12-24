import Testing
import AVFoundation
import CoreImage
import UIKit
@testable import Simple_Camera

/// Esportazione dell'editor video: quello che si vede deve essere quello che si salva.
@MainActor
@Suite(.serialized) struct VideoEditExportTests {

    // MARK: Fotogrammi al secondo

    @Test(arguments: [23.976, 24, 25, 29.97, 30, 30.02, 59.94, 60.05, 119.88, 240] as [Float])
    func frameDurationKeepsTheFrameRate(fps: Float) {
        let duration = VideoEditComposition.frameDuration(fps: fps)
        #expect(abs(1 / duration.seconds - Double(fps)) < 0.03)
    }

    @Test func invalidFrameRateFallsBackTo30() {
        #expect(abs(1 / VideoEditComposition.frameDuration(fps: 0).seconds - 30) < 0.01)
        #expect(abs(1 / VideoEditComposition.frameDuration(fps: .nan).seconds - 30) < 0.01)
    }

    /// I video dell'iPhone hanno tempi irregolari: ogni fotogramma deve restare, col suo tempo.
    @Test func exportKeepsEveryFrameAndItsTime() async throws {
        let times = [0, 20, 40, 55, 80, 100, 118, 140, 160, 181, 200, 220].map { CMTime(value: $0, timescale: 600) }
        let source = try await makeVideo(times: times)
        defer { try? FileManager.default.removeItem(at: source) }
        let output = try await export(source, VideoEditParameters(exposure: 0.5))
        defer { try? FileManager.default.removeItem(at: output) }

        let exported = try await frameTimes(of: output)
        #expect(exported.count == times.count)
        for (a, b) in zip(exported, times) { #expect(abs(a.seconds - b.seconds) < 0.002) }
    }

    // MARK: Regolazioni

    @Test func neutralParametersNeedNoComposition() async throws {
        #expect(VideoEditParameters().isNeutral)
        #expect(!VideoEditParameters(filmGrainIntensity: 0.2).isNeutral)
        #expect(!VideoEditParameters(filterName: "Kodak Gold 200").isNeutral)
    }

    /// Prima, tornando a "Normale", il file usciva senza le regolazioni.
    @Test func adjustmentsWithoutFilterAreExported() async throws {
        let source = try await makeVideo()
        defer { try? FileManager.default.removeItem(at: source) }
        let output = try await export(source, VideoEditParameters(exposure: -2))
        defer { try? FileManager.default.removeItem(at: output) }
        let before = try await pixel(of: source, x: 0.75, y: 0.75), after = try await pixel(of: output, x: 0.75, y: 0.75)
        #expect(after[1] < before[1] - 30)
    }

    /// Una modifica impercettibile non deve cambiare i colori: il video esportato usciva più chiaro.
    @Test func exportKeepsTheColors() async throws {
        let source = try await makeVideo()
        defer { try? FileManager.default.removeItem(at: source) }
        let output = try await export(source, VideoEditParameters(exposure: 0.0001))
        defer { try? FileManager.default.removeItem(at: output) }
        for (x, y) in [(0.2, 0.2), (0.75, 0.75)] {
            let before = try await pixel(of: source, x: x, y: y), after = try await pixel(of: output, x: x, y: y)
            for (a, b) in zip(before, after) { #expect(abs(a - b) <= 4, "\(before) → \(after)") }
        }
    }

    @Test func filterIsExported() async throws {
        let source = try await makeVideo()
        defer { try? FileManager.default.removeItem(at: source) }
        let output = try await export(source, VideoEditParameters(filterName: "Ilford HP5"))
        defer { try? FileManager.default.removeItem(at: output) }
        let corner = try await pixel(of: output, x: 0.2, y: 0.2)
        #expect(abs(corner[0] - corner[1]) < 20 && abs(corner[1] - corner[2]) < 20)
    }

    // MARK: Orientamento

    /// Il quadrato rosso in alto a sinistra deve restare dove lo mostra il video originale.
    @Test(arguments: [0, 90, 180, 270])
    func exportKeepsTheOrientation(degrees: Int) async throws {
        let w: CGFloat = 320, h: CGFloat = 192
        let transform: CGAffineTransform = switch degrees {
        case 90: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        case 180: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 270: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        default: .identity
        }
        let source = try await makeVideo(transform: transform)
        defer { try? FileManager.default.removeItem(at: source) }
        let output = try await export(source, VideoEditParameters(exposure: 0.01))
        defer { try? FileManager.default.removeItem(at: output) }

        #expect(try await image(of: output).width == image(of: source).width)
        for (x, y) in [(0.2, 0.2), (0.8, 0.2), (0.2, 0.8), (0.8, 0.8)] {
            let a = try await pixel(of: source, x: x, y: y), b = try await pixel(of: output, x: x, y: y)
            #expect(abs(a[0] - b[0]) < 40, "angolo \(x),\(y) a \(degrees)°")
        }
    }

    // MARK: Grana

    /// Oltre 2048 px l'immagine veniva rimpicciolita e riingrandita: i dettagli fini sparivano.
    @Test func grainKeepsFineDetailOn4K() async throws {
        let size = CGSize(width: 3840, height: 2160)
        let source = try await makeVideo(size: size, times: [.zero, CMTime(value: 20, timescale: 600)], stripes: true)
        defer { try? FileManager.default.removeItem(at: source) }
        let asset = AVURLAsset(url: source)
        // Righe verticali da un pixel: colonne vicine devono restare diverse quanto senza grana
        func contrast(_ parameters: VideoEditParameters) async throws -> Int {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.videoComposition = VideoEditComposition.make(for: try #require(await VideoTrackInfo.load(from: asset)), parameters: parameters)
            let frame = try await generator.image(at: .zero).image
            #expect(frame.width == 3840)
            let bytes = rgba(try #require(frame.cropping(to: CGRect(x: 1000, y: 1000, width: 64, height: 1))))
            return (0..<63).map { abs(bytes[$0 * 4] - bytes[($0 + 1) * 4]) }.reduce(0, +) / 63
        }
        let plain = try await contrast(VideoEditParameters(exposure: 0.0001))
        #expect(plain > 60, "il video di prova deve avere dettaglio")
        #expect(try await contrast(VideoEditParameters(filmGrainIntensity: 0.1)) > plain * 8 / 10)
    }

    /// La grana del filtro e quella dello strumento cambiano disegno a ogni fotogramma.
    @Test(arguments: [VideoEditParameters(filterName: "KodakPortra800"), VideoEditParameters(filmGrainIntensity: 0.6)])
    func grainMovesFromFrameToFrame(parameters: VideoEditParameters) async throws {
        let source = try await makeVideo(size: CGSize(width: 640, height: 480))
        defer { try? FileManager.default.removeItem(at: source) }
        let asset = AVURLAsset(url: source)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.videoComposition = VideoEditComposition.make(for: try #require(await VideoTrackInfo.load(from: asset)), parameters: parameters)
        let first = rgba(try await generator.image(at: .zero).image)
        let second = rgba(try await generator.image(at: CMTime(value: 10, timescale: 100)).image)
        #expect(zip(first, second).filter { abs($0 - $1) > 2 }.count > first.count / 20)
        #expect(first == rgba(try await generator.image(at: .zero).image))
    }

    // MARK: Video appena girato

    @Test func capturedVideoReadsUprightSizeAndDuration() async throws {
        let source = try await makeVideo(transform: CGAffineTransform(rotationAngle: .pi / 2))
        defer { try? FileManager.default.removeItem(at: source) }
        let video = try #require(await CapturedVideo(url: source))
        #expect(abs(video.size.width - 192) < 0.01 && abs(video.size.height - 320) < 0.01)
        #expect(video.duration > 0.2 && video.duration < 0.6)

        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        #expect(await CapturedVideo(url: missing) == nil)
    }

    // MARK: Errori e interruzioni

    @Test func failedExportIsReportedAndLeavesNoFile() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("inesistente-\(UUID().uuidString).mov")
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        await #expect(throws: (any Error).self) {
            _ = try await self.export(missing, VideoEditParameters(exposure: 1), to: output)
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
    }

    /// Uscire dall'app non fa fallire l'esportazione: riparte al rientro, sia che stesse ancora
    /// leggendo il file sia a esportazione avviata.
    @Test(arguments: [false, true])
    func exportRestartsAfterBackground(isExporting: Bool) async throws {
        let source = try await makeVideo(times: (0..<90).map { CMTime(value: $0 * 20, timescale: 600) })
        defer { try? FileManager.default.removeItem(at: source) }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: output) }
        let center = NotificationCenter()

        var results: [Result<URL, Error>] = []
        VideoEditExporter.export(AVURLAsset(url: source), parameters: VideoEditParameters(exposure: 0.5), to: output,
                                 center: center) { results.append($0) }
        if isExporting {
            for _ in 0..<2000 where !hasStarted(output) { try await Task.sleep(for: .milliseconds(2)) }
            #expect(hasStarted(output))
        }
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        try await Task.sleep(for: .seconds(1))
        #expect(results.isEmpty, "in background non deve finire né fallire")

        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        for _ in 0..<200 where results.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(results.count == 1)
        _ = try #require(results.first).get()
        #expect(try await frameTimes(of: output).count == 90)
    }

    /// AVFoundation scrive accanto al file finale, con lo stesso nome più un suffisso.
    private func hasStarted(_ output: URL) -> Bool {
        let folder = output.deletingLastPathComponent().path
        return (try? FileManager.default.contentsOfDirectory(atPath: folder))?
            .contains { $0.hasPrefix(output.lastPathComponent) } ?? false
    }

    // MARK: Strumenti

    private func export(_ source: URL, _ parameters: VideoEditParameters, to output: URL? = nil) async throws -> URL {
        let url = output ?? FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        return try await withCheckedThrowingContinuation { continuation in
            VideoEditExporter.export(AVURLAsset(url: source), parameters: parameters, to: url) { continuation.resume(with: $0) }
        }
    }

    /// Video grigio con un quadrante rosso in alto a sinistra, oppure a righe verticali da un pixel.
    private func makeVideo(size: CGSize = CGSize(width: 320, height: 192), transform: CGAffineTransform = .identity,
                           times: [CMTime] = (0..<10).map { CMTime(value: $0 * 20, timescale: 600) },
                           stripes: Bool = false) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width, AVVideoHeightKey: size.height
        ])
        input.transform = transform
        input.mediaTimeScale = 600
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height
        ])
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        var created: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &created)
        let buffer = try #require(created)
        CVPixelBufferLockBaseAddress(buffer, [])
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let row = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<Int(size.height) {
            for x in 0..<Int(size.width) {
                let p = base + y * row + x * 4
                let red = !stripes && x < Int(size.width) / 2 && y < Int(size.height) / 2
                let grey: UInt8 = stripes ? (x % 2 == 0 ? 40 : 200) : 128
                p[0] = red ? 30 : grey; p[1] = red ? 30 : grey; p[2] = red ? 220 : grey; p[3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        for time in times {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            try #require(adaptor.append(buffer, withPresentationTime: time))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: times.last! + CMTime(value: 20, timescale: 600))
        await writer.finishWriting()
        try #require(writer.status == .completed)
        return url
    }

    private func frameTimes(of url: URL) async throws -> [CMTime] {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        try #require(reader.startReading())
        var times: [CMTime] = []
        while let sample = output.copyNextSampleBuffer() { times.append(CMSampleBufferGetPresentationTimeStamp(sample)) }
        return times
    }

    private func image(of url: URL) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        return try await generator.image(at: .zero).image
    }

    /// `x` e `y` da 0 a 1, dall'alto a sinistra.
    private func pixel(of url: URL, x: Double, y: Double) async throws -> [Int] {
        let image = try await image(of: url)
        let point = CGRect(x: Int(x * Double(image.width)), y: Int(y * Double(image.height)), width: 1, height: 1)
        return rgba(try #require(image.cropping(to: point)))
    }

    private func rgba(_ image: CGImage) -> [Int] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = CGContext(data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8,
                                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return bytes.map(Int.init)
    }
}
