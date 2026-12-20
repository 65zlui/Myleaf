import Foundation

/// Token types for LaTeX syntax highlighting.
enum LaTeXTokenType: Equatable, Sendable {
    case comment
    case command
    case environmentKeyword
    case argumentBrace
    case optionalBrace
    case mathDelimiter
    case mathContent
    case text
}

/// Platform-independent syntax token using UTF-16 `NSRange` offsets so it maps
/// directly onto `NSAttributedString` (Apple) or UTF-16 editors without extra conversion.
struct LaTeXToken: Equatable, Sendable {
    let range: NSRange
    let type: LaTeXTokenType
    let bold: Bool
}

/// Pure-Foundation LaTeX lexer/tokenizer producing ordered, non-overlapping syntax
/// tokens plus math/comment overlay ranges. Keeps highlighting rules reusable across
/// Apple and non-AppKit platforms.
struct LaTeXTokenizer {

    struct Result: Equatable, Sendable {
        let tokens: [LaTeXToken]
        let mathContentRanges: [NSRange]
        let commentRanges: [NSRange]
    }

    private struct Rule {
        let regex: NSRegularExpression
        let type: LaTeXTokenType
        /// Lower values win when two rules match at the same position
        /// (e.g. \begin should be an environment keyword, not a command).
        let priority: Int
        let bold: Bool
    }

    private static func makeRegex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let rules: [Rule] = [
        Rule(regex: makeRegex(#"\\(?:begin|end)\b"#), type: .environmentKeyword, priority: 0, bold: true),
        Rule(regex: makeRegex(#"\\\[|\\\]|\\\(|\\\)|\$\$?"#), type: .mathDelimiter, priority: 1, bold: false),
        Rule(regex: makeRegex(#"\\[a-zA-Z]+\*?"#), type: .command, priority: 2, bold: true),
        Rule(regex: makeRegex(#"\\[^a-zA-Z]"#), type: .command, priority: 3, bold: true),
        Rule(regex: makeRegex(#"\{"#), type: .argumentBrace, priority: 4, bold: false),
        Rule(regex: makeRegex(#"\}"#), type: .argumentBrace, priority: 4, bold: false),
        Rule(regex: makeRegex(#"\["#), type: .optionalBrace, priority: 4, bold: false),
        Rule(regex: makeRegex(#"\]"#), type: .optionalBrace, priority: 4, bold: false),
    ]

    /// A comment starts at a `%` preceded by an even number of backslashes
    /// (so `\\%` starts a comment while `\%` is an escaped percent).
    private static let commentRegex = makeRegex(#"(?<!\\)(?:\\\\)*(%.*)"#)

    private static let mathPatterns: [NSRegularExpression] = [
        makeRegex(#"(?<!\$)\$\$(?!\$)(.+?)(?<!\$)\$\$(?!\$)"#, .dotMatchesLineSeparators), // $$...$$
        makeRegex(#"(?<!\$)\$(?!\$)(.+?)(?<!\$)\$(?!\$)"#, .dotMatchesLineSeparators),     // $...$
        makeRegex(#"\\\[(.+?)\\\]"#, .dotMatchesLineSeparators),                           // \[...\]
        makeRegex(#"\\\((.+?)\\\)"#, .dotMatchesLineSeparators),                           // \(...\)
    ]

    static func tokenize(_ source: String) -> Result {
        let fullRange = NSRange(location: 0, length: source.utf16.count)

        let commentRanges = commentRegex
            .matches(in: source, options: [], range: fullRange)
            .map { $0.range(at: 1) }

        // Mark all tokens, skipping anything that lives inside a comment.
        var candidates: [(range: NSRange, type: LaTeXTokenType, priority: Int, bold: Bool)] = []
        for rule in rules {
            for match in rule.regex.matches(in: source, options: [], range: fullRange) {
                guard !intersectsAny(match.range, commentRanges) else { continue }
                candidates.append((match.range, rule.type, rule.priority, rule.bold))
            }
        }

        candidates.sort {
            if $0.range.location != $1.range.location {
                return $0.range.location < $1.range.location
            }
            return $0.priority < $1.priority
        }

        var tokens: [LaTeXToken] = []
        tokens.reserveCapacity(candidates.count)
        var lastEnd = 0
        for candidate in candidates {
            if candidate.range.location < lastEnd { continue }
            tokens.append(LaTeXToken(range: candidate.range, type: candidate.type, bold: candidate.bold))
            lastEnd = max(lastEnd, NSMaxRange(candidate.range))
        }

        var mathContentRanges: [NSRange] = []
        for regex in mathPatterns {
            for match in regex.matches(in: source, options: [], range: fullRange) {
                guard match.numberOfRanges > 1 else { continue }
                let contentRange = match.range(at: 1)
                guard contentRange.location != NSNotFound,
                      !intersectsAny(contentRange, commentRanges) else { continue }
                mathContentRanges.append(contentRange)
            }
        }

        return Result(
            tokens: tokens,
            mathContentRanges: mathContentRanges,
            commentRanges: commentRanges
        )
    }

    private static func intersectsAny(_ range: NSRange, _ ranges: [NSRange]) -> Bool {
        for other in ranges where range.location < NSMaxRange(other) && other.location < NSMaxRange(range) {
            return true
        }
        return false
    }
}
