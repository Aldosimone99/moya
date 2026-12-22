import Testing
import AVFoundation
import CoreImage
@testable import Simple_Camera

@Suite struct VideoRecorderTests {

    // MARK: Dimensioni

    @Test func portraitFrameThreeFourFormat1080p() {
        // Frame 1080x1920 (9:16), formato 3:4: ritaglio 1080x1440, lati a multipli di 16
        let size = VideoRecorder.outputSize(frame: CGSize(width: 1080, height: 1920), aspect: 3.0 / 4.0, maxShortSide: 1080)
        #expect(size == CGSize(width: 1072, height: 1440))
    }

    @Test func nineSixteenKeepsFullFrame() {
        let size = VideoRecorder.outputSize(frame: CGSize(width: 1080, height: 1920), aspect: 9.0 / 16.0, maxShortSide: 1080)
        #expect(size == CGSize(width: 1072, height: 1920))
    }

    @Test func neverUpscales() {
        // Prima il file era sempre 1920 di larghezza anche da una sorgente più piccola
        let size = VideoRecorder.outputSize(frame: CGSize(width: 720, height: 1280), aspect: 9.0 / 16.0, maxShortSide: 1080)
        #expect(size.width <= 720 && size.height <= 1280)
    }

    @Test func downscalesTo720p() {
        let size = VideoRecorder.outputSize(frame: CGSize(width: 1080, height: 1920), aspect: 3.0 / 4.0, maxShortSide: 720)
        #expect(size == CGSize(width: 720, height: 960))
    }

    @Test func sidesAreMultiplesOf16() {
        for frame in [CGSize(width: 1080, height: 1920), CGSize(width: 1080, height: 1440), CGSize(width: 3024, height: 4032)] {
            for aspect in [3.0 / 4.0, 9.0 / 16.0] as [CGFloat] {
                let size = VideoRecorder.outputSize(frame: frame, aspect: aspect, maxShortSide: 1080)
                #expect(Int(size.width) % 16 == 0 && Int(size.height) % 16 == 0)
            }
        }
    }

    @Test func zeroFrameGivesZeroSize() {
        #expect(VideoRecorder.outputSize(frame: .zero, aspect: 0.75, maxShortSide: 1080) == .zero)
    }

    // MARK: Scrittura reale

    @Test func writesPlayableFileWithRealTimestamps() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("recorder_test_\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }

        let size = VideoRecorder.outputSize(frame: CGSize(width: 1080, height: 1920), aspect: 3.0 / 4.0, maxShortSide: 720)
        let recorder = try VideoRecorder(outputURL: url, size: size, withAudio: false)

        let frame = CIImage(color: CIColor(red: 0.8, green: 0.3, blue: 0.2)).cropped(to: CGRect(x: 0, y: 0, width: 1080, height: 1920))
        // Il primo timestamp non parte da zero, come nella sessione reale
        let start = CMTime(value: 5000, timescale: 30)
        for i in 0..<45 {
            recorder.appendVideoFrame(frame, at: start + CMTime(value: Int64(i), timescale: 30))
            try await Task.sleep(nanoseconds: 15_000_000) // lascia scrivere i frame, come i 30 fps reali
        }

        let result: Result<URL, Error> = await withCheckedContinuation { continuation in
            recorder.finish { continuation.resume(returning: $0) }
        }
        let finished = try result.get()

        let asset = AVURLAsset(url: finished)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let naturalSize = try await track.load(.naturalSize)
        let duration = try await asset.load(.duration).seconds
        #expect(naturalSize == size)
        // 45 frame a 30 fps: ~1,5 s (alcuni frame possono essere scartati, mai tutti)
        #expect(duration > 0.5 && duration < 1.6)

        // Il colore scritto è quello del fotogramma (letto come sRGB)
        let still = try await AVAssetImageGenerator(asset: asset).image(at: .zero).image
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(still, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        for (value, expected) in zip(pixel, [204, 77, 51]) { #expect(abs(Int(value) - expected) <= 5, "\(pixel)") }
    }

    @Test func finishWithoutFramesFails() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("recorder_empty_\(UUID().uuidString).mov")
        let recorder = try? VideoRecorder(outputURL: url, size: CGSize(width: 720, height: 960), withAudio: false)
        let result: Result<URL, Error>? = await withCheckedContinuation { continuation in
            if let recorder = recorder {
                recorder.finish { continuation.resume(returning: $0) }
            } else {
                continuation.resume(returning: nil)
            }
        }
        if case .success? = result { Issue.record("Una registrazione senza frame non deve produrre un file valido") }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
