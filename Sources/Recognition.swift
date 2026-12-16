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
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                return .finished(lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
            } catch {
                return .failed
            }
        }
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
