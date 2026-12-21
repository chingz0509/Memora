import Foundation
import Vision

enum LocalOCR {
    static func recognize(_ data: Data) -> Clip.Recognition {
        autoreleasepool {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            do {
                let supported = try request.supportedRecognitionLanguages()
                let languages = ["zh-Hans", "zh-Hant", "en-US"].filter(supported.contains)
                if !languages.isEmpty { request.recognitionLanguages = languages }
                try VNImageRequestHandler(data: data, options: [:]).perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
                let text = lines.map(\.string).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return .finished(text, lines: text.isEmpty ? [] : lines)
            } catch {
                return .failed
            }
        }
    }
}

extension Clip.Recognition {
    // Keep Vision's original string indices. The search index may have folded or truncated the text.
    func highlightBoxes(for query: String) -> [CGRect] {
        guard case let .finished(_, lines) = self, !query.isEmpty else { return [] }
        var boxes: [CGRect] = []
        for line in lines {
            let text = line.string
            for hit in MatchNavigator.ranges(text, query) {
                guard let range = Range(hit, in: text),
                      let observation = try? line.boundingBox(for: range) else { continue }
                let box = observation.boundingBox.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                guard !box.isEmpty else { continue }
                boxes.append(box)
                if boxes.count == 256 { return boxes }
            }
        }
        return boxes
    }
}

@MainActor extension Controller {
    // Pull one image at a time from live history. Queued images can expire or be
    // deleted without any separate queue retaining their bytes.
    func recognizeNextImage() {
        guard !recognizing, !demo,
              let clip = history.clips.first(where: {
                  $0.kind == .picture && $0.image != nil && $0.recognition == .pending
              }), let data = clip.image else { return }
        recognizing = true
        let id = clip.id
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = LocalOCR.recognize(data)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.recognizing = false
                if let i = self.history.clips.firstIndex(where: { $0.id == id }) {
                    let selection = self.selected?.id
                    self.history.clips[i].recognition = result
                    if let selection, !self.query.isEmpty {
                        self.index = self.visible.firstIndex { $0.id == selection } ?? 0
                    }
                }
                self.recognizeNextImage()
            }
        }
    }

    func retryRecognition(_ clip: Clip) {
        guard let i = history.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        history.clips[i].recognition = .pending
        recognizeNextImage()
    }

    func copyRecognizedText(_ clip: Clip) {
        guard let text = clip.recognizedText else { return }
        choose(.plain(text, from: clip.source), copyOnly: true)
    }
}
