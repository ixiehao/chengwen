import AppKit
import CryptoKit
import Darwin
import Foundation
import Vision

struct ScreenshotOCRResult: Codable {
    struct Observation: Codable {
        let candidates: [String]
        let boundingBox: CGRect
    }
    let imageSHA256: String
    let width: Int
    let height: Int
    let architecture: String
    let translated: Bool
    let observations: [Observation]
}

enum ScreenshotOCRError: Error {
    case invalidBitmap, mismatchedImage, unexpectedWorkerArchitecture
}

@MainActor enum ScreenshotOCREngine {
    static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }
    static var isTranslated: Bool {
        #if arch(x86_64)
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("sysctl.proc_translated", &value, &size, nil, 0) == 0 && value == 1
        #else
        return false
        #endif
    }
    static var nativeArchitecture: String { isTranslated ? "arm64" : architecture }
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func recognize(_ png: Data, languages: [String]) throws -> ScreenshotOCRResult {
        guard let bitmap = NSBitmapImageRep(data: png), let image = bitmap.cgImage else {
            throw ScreenshotOCRError.invalidBitmap
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return ScreenshotOCRResult(imageSHA256: digest(png), width: bitmap.pixelsWide,
            height: bitmap.pixelsHigh, architecture: architecture, translated: isTranslated,
            observations: (request.results ?? []).map {
                .init(candidates: $0.topCandidates(5).map(\.string), boundingBox: $0.boundingBox)
            })
    }
}
