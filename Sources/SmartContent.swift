import Foundation

enum SensitiveText {
    // Shared by the opt-in capture filter and preview masking.
    private static let patterns = [
        #"^\s*[0-9]{4,8}\s*$"#,
        #"(?:验证码|动态码|校验码|一次性密码|verification\s*code|\botp\b|one.time\s*(?:code|password))[\s:：为是-]{0,12}[0-9]{4,8}\b"#,
        #"\b[0-9]{4,8}\s+(?:is (?:your|the)|为|是).{0,32}(?:code|验证码)"#,
        #"(?i)(?:password|passwd|密码|api[_-]?key|access[_-]?token|secret|token)["']?\s*[:=：]\s*\S+"#,
        #"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----|\bBearer\s+\S{8,}|\b(?:gh[pousr]_|github_pat_|sk-)[A-Za-z0-9_-]{16,}"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    static func matches(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return patterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }
}

extension Clip {
    var qrCodes: [String] {
        guard case let .finished(_, _, codes) = recognition else { return [] }
        return codes
    }

    var maskReason: String {
        if kind == .picture {
            if recognition == .pending { return "正在检查图片…" }
            if recognition == .failed { return "未能检查图片，预览已隐藏" }
        }
        return "敏感内容已隐藏"
    }

    var isScreenshot: Bool { kind == .picture && (source == "系统截图" || source == "区域截图") }

    // Generated labels never replace the original, its file name or a user note.
    var screenshotTitle: String? { generatedTitle ?? generateScreenshotTitle() }

    func generateScreenshotTitle() -> String? {
        guard isScreenshot else { return nil }
        if !hasSensitivePreview, let line = recognizedText?.prefix(1024).split(whereSeparator: \.isNewline).lazy
            .map({ $0.trimmingCharacters(in: .whitespaces) })
            .first(where: { $0.count >= 2 && $0.contains(where: \.isLetter) && !$0.contains("://") && !$0.contains("@") }) {
            return String(line.prefix(32))
        }
        if !qrCodes.isEmpty { return "二维码 " + time.formatted(.dateTime.hour().minute()) }
        return "截图 " + time.formatted(.dateTime.month().day().hour().minute())
    }

    var suggestedPNG: String {
        guard let name = screenshotTitle else { return "Memora.png" }
        let invalid = CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
        let stem = name.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        return (stem.isEmpty || stem.utf8.count > 240 ? "Memora" : stem) + ".png"
    }

    var hasSensitivePreview: Bool {
        if let sensitivePreview { return sensitivePreview }
        return detectSensitivePreview()
    }

    func detectSensitivePreview() -> Bool {
        if kind == .picture {
            guard case .finished = recognition else { return true }
            if qrCodes.contains(where: { code in
                let scheme = code.prefix(12).lowercased()
                return scheme.hasPrefix("wifi:") || scheme.hasPrefix("otpauth:") || SensitiveText.matches(code)
            }) { return true }
        }
        if parts?.contains(where: { [$0.text, $0.title, $0.url].compactMap { $0 }.contains(where: SensitiveText.matches) }) == true { return true }
        return [content, memo, linkLabel, title, recognizedText].compactMap { $0 }.contains(where: SensitiveText.matches)
    }
}

struct ExtractedField: Hashable {
    enum Kind: String { case phone = "电话", email = "邮箱", url = "链接", amount = "金额", qr = "二维码" }
    let kind: Kind
    let value: String

    private static let rules: [(Kind, NSRegularExpression)] = {
        let number = #"[+-]?(?:\d{1,3}(?:[,，]\d{3})+|\d+)(?:\.\d{1,2})?"#
        let patterns: [(Kind, String)] = [
            (.url, #"(?<![a-z0-9])(?:https?://|www\.)[^\s<>"'，。；、！？”）】]+"#),
            (.email, #"(?<![a-z0-9._%+-])[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}(?![a-z])"#),
            (.amount, #"(?:[¥￥$€£]|人民币|RMB|CNY|USD|EUR)\h*"# + number + #"(?:\h*元)?|(?<![\d.])"# + number + #"\h*(?:美元|欧元|元|块|USD|CNY|RMB)"#),
            (.phone, #"(?<![\da-z])(?:(?:\+?86[- ]?)?1[3-9]\d[- ]?\d{4}[- ]?\d{4}|(?:0\d{2,3}[- ]?)\d{7,8}|(?:400|800)[- ]?\d{3}[- ]?\d{4}|\+[\d]{1,3}[- ]?(?:\(\d{2,4}\)|\d{2,4})[- ]?\d{3,4}[- ]?\d{3,4})(?!\d)"#)
        ]
        return patterns.compactMap { kind, pattern in
            guard let rule = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
            return (kind, rule)
        }
    }()

    static func items(in clip: Clip) -> [Self] {
        var results = clip.qrCodes.map { Self(kind: .qr, value: $0) }
        guard let source = clip.kind == .picture ? clip.recognizedText :
                (clip.kind == .text || clip.kind == .link ? clip.content : nil) else { return results }
        // Limit work for long documents. Keep original spelling, punctuation and currency.
        let text = String(source.prefix(32768)) as NSString
        let range = NSRange(location: 0, length: text.length)
        var taken = [NSRange]()
        for (kind, regex) in rules {
            regex.enumerateMatches(in: text as String, range: range) { match, _, stop in
                if results.count >= 40 || taken.count >= 256 { stop.pointee = true; return }
                guard let r = match?.range, !taken.contains(where: { NSIntersectionRange($0, r).length > 0 }) else { return }
                taken.append(r)
                var value = text.substring(with: r)
                if kind == .url {
                    let trimParenthesis = !value.contains("(")
                    while let last = value.last, ".,;!?:]".contains(last) || (last == ")" && trimParenthesis) { value.removeLast() }
                }
                guard !results.contains(where: { $0.value == value }) else { return }
                results.append(Self(kind: kind, value: value))
            }
        }
        return results
    }
}
