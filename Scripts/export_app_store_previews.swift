import AVFoundation
import Foundation

struct PreviewSpec {
    let width: Int = 886
    let height: Int = 1920
    let minDuration: Double = 15.0
    let maxDuration: Double = 30.0
    let frameRate: Int32 = 30
}

func exportPreview(input: URL, output: URL, spec: PreviewSpec) async throws {
    let asset = AVURLAsset(url: input)
    let sourceDuration = try await asset.load(.duration)
    let sourceSeconds = CMTimeGetSeconds(sourceDuration)

    guard sourceSeconds > 0.5 else {
        throw NSError(domain: "PreviewExport", code: 1, userInfo: [NSLocalizedDescriptionKey: "Source video is too short to process."])
    }

    let outputSeconds: Double
    let playbackRate: Float
    if sourceSeconds < spec.minDuration {
        playbackRate = Float(sourceSeconds / spec.minDuration)
        outputSeconds = spec.minDuration
    } else if sourceSeconds > spec.maxDuration {
        playbackRate = 1.0
        outputSeconds = spec.maxDuration
    } else {
        playbackRate = 1.0
        outputSeconds = sourceSeconds
    }

    guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
        throw NSError(domain: "PreviewExport", code: 2, userInfo: [NSLocalizedDescriptionKey: "No video track found."])
    }

    let naturalSize = try await videoTrack.load(.naturalSize)
    let preferredTransform = try await videoTrack.load(.preferredTransform)
    let sourceRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
    let sourceWidth = abs(sourceRect.width)
    let sourceHeight = abs(sourceRect.height)

    let composition = AVMutableComposition()
    guard let compositionVideoTrack = composition.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid
    ) else {
        throw NSError(domain: "PreviewExport", code: 3, userInfo: [NSLocalizedDescriptionKey: "Could not create composition video track."])
    }

    let sourceTimeRange: CMTimeRange
    if sourceSeconds > spec.maxDuration {
        sourceTimeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: spec.maxDuration, preferredTimescale: 600))
    } else {
        sourceTimeRange = CMTimeRange(start: .zero, duration: sourceDuration)
    }

    try compositionVideoTrack.insertTimeRange(sourceTimeRange, of: videoTrack, at: .zero)
    compositionVideoTrack.preferredTransform = .identity

    if playbackRate != 1.0 {
        let scaledDuration = CMTimeMultiplyByFloat64(sourceTimeRange.duration, multiplier: Float64(1.0 / playbackRate))
        compositionVideoTrack.scaleTimeRange(
            CMTimeRange(start: .zero, duration: sourceTimeRange.duration),
            toDuration: scaledDuration
        )
    }

    if let audioTrack = try await asset.loadTracks(withMediaType: .audio).first,
       let compositionAudioTrack = composition.addMutableTrack(
           withMediaType: .audio,
           preferredTrackID: kCMPersistentTrackID_Invalid
       ) {
        try? compositionAudioTrack.insertTimeRange(sourceTimeRange, of: audioTrack, at: .zero)
        if playbackRate != 1.0 {
            let scaledDuration = composition.duration
            compositionAudioTrack.scaleTimeRange(
                CMTimeRange(start: .zero, duration: sourceTimeRange.duration),
                toDuration: scaledDuration
            )
        }
    }

    let targetSize = CGSize(width: spec.width, height: spec.height)
    let scale = max(targetSize.width / sourceWidth, targetSize.height / sourceHeight)
    let scaledWidth = sourceWidth * scale
    let scaledHeight = sourceHeight * scale
    let xOffset = (targetSize.width - scaledWidth) / 2.0
    let yOffset = (targetSize.height - scaledHeight) / 2.0

    var finalTransform = preferredTransform
    finalTransform = finalTransform.concatenating(CGAffineTransform(scaleX: scale, y: scale))
    finalTransform = finalTransform.concatenating(CGAffineTransform(translationX: xOffset, y: yOffset))

    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)

    let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionVideoTrack)
    layerInstruction.setTransform(finalTransform, at: .zero)
    instruction.layerInstructions = [layerInstruction]

    let videoComposition = AVMutableVideoComposition()
    videoComposition.renderSize = targetSize
    videoComposition.frameDuration = CMTime(value: 1, timescale: spec.frameRate)
    videoComposition.instructions = [instruction]

    if FileManager.default.fileExists(atPath: output.path) {
        try FileManager.default.removeItem(at: output)
    }

    guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
        throw NSError(domain: "PreviewExport", code: 4, userInfo: [NSLocalizedDescriptionKey: "Could not create export session."])
    }

    exportSession.outputURL = output
    exportSession.outputFileType = .mp4
    exportSession.videoComposition = videoComposition
    exportSession.shouldOptimizeForNetworkUse = true

    await exportSession.export()

    guard exportSession.status == .completed else {
        let message = exportSession.error?.localizedDescription ?? "Unknown export error"
        throw NSError(domain: "PreviewExport", code: 5, userInfo: [NSLocalizedDescriptionKey: message])
    }

  let exportedAsset = AVURLAsset(url: output)
    let exportedDuration = try await exportedAsset.load(.duration)
    let exportedSeconds = CMTimeGetSeconds(exportedDuration)
    print("Exported \(output.lastPathComponent): \(spec.width)x\(spec.height), \(String(format: "%.2f", exportedSeconds))s")
}

let spec = PreviewSpec()
let outputDir = URL(fileURLWithPath: "/Users/home/Downloads/AppStorePreviews", isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let inputs: [(String, String)] = [
    ("ScreenRecording_07-09-2026 21-33-55_1.MP4", "biblemap3d-preview-1.mp4"),
    ("ScreenRecording_07-09-2026 21-34-32_1.mov", "biblemap3d-preview-2.mp4"),
    ("ScreenRecording_07-09-2026 21-35-09_1.mov", "biblemap3d-preview-3.mp4"),
]

for (inputName, outputName) in inputs {
    let inputURL = URL(fileURLWithPath: "/Users/home/Downloads/\(inputName)")
    let outputURL = outputDir.appendingPathComponent(outputName)
    try await exportPreview(input: inputURL, output: outputURL, spec: spec)
}

print("Done. Files saved to \(outputDir.path)")
