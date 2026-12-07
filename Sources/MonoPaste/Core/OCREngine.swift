import CoreGraphics
import Foundation
import ImageIO
import Vision

/// On-device Apple Vision text recognition engine running asynchronously at `.utility` QoS.
public final class OCREngine {
    public static let shared = OCREngine()

    private let queue = DispatchQueue(label: "com.imono.monopaste.ocr", qos: .utility)

    public init() {}

    /// Processes a saved image clip in the background and persists extracted `ocrText` into SQLite + FTS5.
    public func processClip(_ clip: ClipItem, storage: StorageEngine = .shared) {
        guard clip.kind == .image,
              let filename = clip.imageFilename else {
            return
        }

        queue.async {
            let url = storage.fullImageURL(for: filename)
            guard let data = try? Data(contentsOf: url),
                  let text = Self.recognizeTextSync(from: data),
                  !text.isEmpty else {
                return
            }
            storage.updateOCRText(id: clip.id, ocrText: text)
        }
    }

    /// Asynchronously extracts recognized text from PNG/TIFF image data.
    public func recognizeText(in imageData: Data, completion: @escaping (String?) -> Void) {
        queue.async {
            let result = Self.recognizeTextSync(from: imageData)
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    /// Synchronous text recognition helper for PNG/TIFF `Data`.
    public static func recognizeTextSync(from imageData: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        return recognizeTextSync(in: cgImage)
    }

    /// Synchronous text recognition using `VNRecognizeTextRequest` (accurate + language correction).
    public static func recognizeTextSync(in cgImage: CGImage) -> String? {
        var recognizedLines: [String] = []
        let request = VNRecognizeTextRequest { request, error in
            if let error {
                NSLog("MonoPaste OCREngine error: %@", error.localizedDescription)
                return
            }
            guard let observations = request.results as? [VNRecognizedTextObservation] else {
                return
            }
            for observation in observations {
                if let candidate = observation.topCandidates(1).first {
                    let line = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !line.isEmpty {
                        recognizedLines.append(line)
                    }
                }
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            NSLog("MonoPaste VNImageRequestHandler failed: %@", error.localizedDescription)
            return nil
        }

        let joined = recognizedLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }
}
