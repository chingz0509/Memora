import Foundation
import Vision

enum LocalOCR {
    static func recognize(_ data: Data) -> Clip.Recognition {
        autoreleasepool {
            let handler = VNImageRequestHandler(data: data, options: [:])
            let barcode = VNDetectBarcodesRequest()
            barcode.symbologies = [.qr]
            var codes = [String]()
            if (try? handler.perform([barcode])) != nil {
                for observation in (barcode.results ?? []).prefix(16) {
                    if let code = observation.payloadStringValue, !code.isEmpty, !codes.contains(code) { codes.append(code) }
                }
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            do {
                let supported = try request.supportedRecognitionLanguages()
                let languages = ["zh-Hans", "zh-Hant", "en-US"].filter(supported.contains)
                if !languages.isEmpty { request.recognitionLanguages = languages }
                try handler.perform([request])
                let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
                let text = lines.map(\.string).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return .finished(text, lines: text.isEmpty ? [] : lines, codes: codes)
            } catch {
                return codes.isEmpty ? .failed : .finished("", codes: codes)
            }
        }
    }
}

struct OCRHit {
    let range: NSRange
    let line: String
    let box: CGRect?
}

extension Clip.Recognition {
    // The text pane, copy command and Vision overlay all use the same original text offsets.
    func matches(for query: String, limit: Int = 256, locate: Bool = true) -> [OCRHit] {
        guard case let .finished(text, lines, _) = self, !query.isEmpty else { return [] }
        let hits = SearchText.ranges(text, query: query, perTerm: limit).prefix(limit)
        guard !hits.isEmpty else { return [] }
        let value = text as NSString
        var index = 0, offset = 0
        if locate, let firstLine = lines.first?.string, let first = firstLine.firstIndex(where: { !$0.isWhitespace }) {
            offset = -firstLine[..<first].utf16.count
        }
        var previousRow: NSRange?, content = ""
        return hits.map { hit in
            if previousRow.map({ NSLocationInRange(hit.location, $0) }) != true {
                let row = value.lineRange(for: hit)
                content = value.substring(with: row).trimmingCharacters(in: .whitespacesAndNewlines)
                previousRow = row
            }
            var box: CGRect?
            while locate, index < lines.count {
                let line = lines[index]
                let string = line.string
                let length = string.utf16.count
                if hit.location >= offset + length {
                    offset += length + 1
                    index += 1
                    continue
                }
                let local = NSRange(location: hit.location - offset, length: hit.length)
                if local.location >= 0, NSMaxRange(local) <= length, let range = Range(local, in: string),
                   String(string[range]) == value.substring(with: hit),
                   let observation = try? line.boundingBox(for: range) {
                    let rect = observation.boundingBox.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                    if !rect.isEmpty { box = rect }
                }
                break
            }
            return OCRHit(range: hit, line: content, box: box)
        }
    }

    func highlightBoxes(for query: String) -> [CGRect] {
        matches(for: query).compactMap(\.box)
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

    func copyMatchedLine(_ clip: Clip, hit: OCRHit) {
        guard !demo, !locked, !interfaceLocked, !hit.line.isEmpty,
              let current = history.clips.first(where: { $0.id == clip.id && !$0.expired }),
              current.recognizedText == clip.recognizedText,
              current.recognition.matches(for: matchQuery, locate: false).contains(where: { $0.range == hit.range && $0.line == hit.line }) else {
            note = "匹配内容已变化，请重新选择"
            return
        }
        choose(.plain(hit.line, from: current.source), copyOnly: true, plainOnly: true, copyFeedback: "已复制命中行")
    }

    func copyField(_ field: ExtractedField, from clip: Clip) {
        guard !demo, !locked, !interfaceLocked,
              let current = history.clips.first(where: { $0.id == clip.id && !$0.expired }),
              current.identity == clip.identity, ExtractedField.items(in: current).contains(field) else {
            note = "记录已变化，请重新选择"
            return
        }
        choose(.plain(field.value, from: current.source), copyOnly: true, plainOnly: true,
               copyFeedback: "已复制" + field.kind.rawValue)
    }

    func copyRecognizedText(_ clip: Clip) {
        guard let text = clip.recognizedText else { return }
        choose(.plain(text, from: clip.source), copyOnly: true)
    }
}
