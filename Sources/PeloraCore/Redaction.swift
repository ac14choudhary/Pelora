import Foundation

public enum SensitiveKind: String, Codable, Sendable {
    case email
    case phone
    case card
    case secret
}

public struct SensitiveMatch: Equatable, Sendable {
    public var kind: SensitiveKind
    public var text: String
    public var range: Range<String.Index>
}

public struct MaskRegion: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var takeID: UUID
    public var sourceStart: Double
    public var sourceEnd: Double
    /// Normalized capture-space rectangle.
    public var rect: Rect2
    public var label: String
    public var highlight: Bool?
    public var blur: Bool?

    public init(
        id: UUID = UUID(),
        takeID: UUID,
        sourceStart: Double,
        sourceEnd: Double,
        rect: Rect2,
        label: String,
        highlight: Bool? = nil,
        blur: Bool? = nil
    ) {
        self.id = id
        self.takeID = takeID
        self.sourceStart = sourceStart
        self.sourceEnd = sourceEnd
        self.rect = rect
        self.label = label
        self.highlight = highlight
        self.blur = blur
    }

    public func contains(sourceTime: Double) -> Bool {
        sourceTime >= sourceStart && sourceTime <= sourceEnd
    }
}

public enum RedactionScanner {
    public static func scan(_ text: String) -> [SensitiveMatch] {
        var matches: [SensitiveMatch] = []
        matches.append(contentsOf: find(text, pattern: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, kind: .email))
        matches.append(contentsOf: find(text, pattern: #"(?:\+?\d[\d\s().-]{7,}\d)"#, kind: .phone))
        matches.append(contentsOf: find(text, pattern: #"\b(?:\d[ -]*?){13,19}\b"#, kind: .card))
        matches.append(contentsOf: find(text, pattern: #"\b(?:sk|pk|api|key|token)[-_]?[A-Za-z0-9]{12,}\b"#, kind: .secret))
        matches.append(contentsOf: find(text, pattern: #"\bAKIA[0-9A-Z]{16}\b"#, kind: .secret))
        matches.append(contentsOf: find(text, pattern: #"\bghp_[A-Za-z0-9]{20,}\b"#, kind: .secret))
        matches.append(contentsOf: find(text, pattern: #"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"#, kind: .secret))
        return matches
    }

    public static func redacted(_ text: String) -> String {
        let matches = scan(text).sorted { $0.range.lowerBound < $1.range.lowerBound }
        var result = ""
        var cursor = text.startIndex
        for match in matches {
            if match.range.lowerBound < cursor { continue }
            result += text[cursor..<match.range.lowerBound]
            result += "••••"
            cursor = match.range.upperBound
        }
        result += text[cursor...]
        return result
    }

    private static func find(_ text: String, pattern: String, kind: SensitiveKind) -> [SensitiveMatch] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard let swiftRange = Range(match.range, in: text) else { return nil }
            let value = String(text[swiftRange])
            if kind == .phone && value.filter(\.isNumber).count < 8 { return nil }
            if kind == .card && !luhn(value.filter(\.isNumber)) { return nil }
            return SensitiveMatch(kind: kind, text: value, range: swiftRange)
        }
    }

    /// Card-like digit runs are kept only when they pass a Luhn check.
    public static func luhn(_ digits: String) -> Bool {
        let numbers = digits.compactMap { $0.wholeNumberValue }
        guard numbers.count >= 13 else { return false }
        var sum = 0
        for (offset, digit) in numbers.reversed().enumerated() {
            if offset % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }
}
