import Foundation

enum BibTeXError: LocalizedError {
    case emptyInput
    case invalidFormat(String)

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "The BibTeX file is empty or contains no entries."
        case .invalidFormat(let detail):
            return "Failed to parse BibTeX: \(detail)"
        }
    }
}

/// Parses BibTeX format strings into structured entries.
final class BibTeXParser {

    /// Parse raw BibTeX content into a list of entries.
    static func parse(_ content: String) throws -> [BibTeXEntry] {
        try extractEntries(from: content)
    }

    /// Parse a .bib file at the given URL.
    static func parseFile(at url: URL) throws -> [BibTeXEntry] {
        let content = try String(contentsOf: url, encoding: .utf8)
        return try parse(content)
    }

    // MARK: - Private

    private static func skipCommentLine(_ scanner: inout Scanner) {
        while let ch = scanner.scanCharacter() {
            if ch == "\n" || ch == "\r" { break }
        }
    }

    private static func extractEntries(from text: String) throws -> [BibTeXEntry] {
        var entries: [BibTeXEntry] = []
        var scanner = Scanner(string: text)
        scanner.charactersToBeSkipped = nil

        while !scanner.isAtEnd {
            // Skip whitespace
            scanWhitespace(&scanner)

            if scanner.isAtEnd { break }

            // Skip top-level % comment lines without touching % inside field values.
            if scanner.peek() == "%" {
                skipCommentLine(&scanner)
                continue
            }

            // Look for @ at start of entry
            guard let nextChar = scanner.scanCharacter(), nextChar == "@" else {
                // Skip unknown character and continue
                continue
            }

            // Scan entry type (e.g. "article")
            guard let type = scanWord(&scanner)?.lowercased() else {
                // A stray '@' (e.g. in free text) is not a fatal parse error.
                continue
            }

            // Skip whitespace
            scanWhitespace(&scanner)

            // Expect '{' or '('
            guard let openDelimiter = scanner.scanCharacter(),
                  openDelimiter == "{" || openDelimiter == "(" else {
                continue
            }
            let closeDelimiter: Character = openDelimiter == "{" ? "}" : ")"

            // @string, @preamble and @comment have no citation key.
            if type == "string" || type == "preamble" || type == "comment" {
                skipDelimited(&scanner, open: openDelimiter, close: closeDelimiter)
                continue
            }

            // Skip whitespace
            scanWhitespace(&scanner)

            // Scan citation key (allows DBLP/arXiv/DOI characters such as '.', '/', '+').
            guard let key = scanCitationKey(&scanner, closeDelimiter: closeDelimiter) else {
                throw BibTeXError.invalidFormat("expected citation key")
            }

            // Skip whitespace
            scanWhitespace(&scanner)

            // Expect ','
            guard let comma = scanner.scanCharacter(), comma == "," else {
                // Might be closing delimiter immediately (entry with no fields)
                if scanner.scanCharacter() == closeDelimiter {
                    entries.append(BibTeXEntry(id: key, type: type, fields: [:]))
                    continue
                }
                throw BibTeXError.invalidFormat("expected ',' after citation key")
            }

            // Scan fields until closing delimiter
            let fields = try scanFields(&scanner, closeDelimiter: closeDelimiter)

            entries.append(BibTeXEntry(id: key, type: type, fields: fields))
        }

        return entries
    }

    /// Skips a balanced delimited block, honouring backslash escapes.
    private static func skipDelimited(_ scanner: inout Scanner, open: Character, close: Character) {
        var depth = 1
        while let ch = scanner.scanCharacter() {
            if ch == "\\" {
                _ = scanner.scanCharacter()
            } else if ch == open {
                depth += 1
            } else if ch == close {
                depth -= 1
                if depth == 0 { return }
            }
        }
    }

    private static func scanFields(_ scanner: inout Scanner, closeDelimiter: Character) throws -> [String: String] {
        var fields: [String: String] = [:]
        var braceDepth = 0

        while !scanner.isAtEnd {
            scanWhitespace(&scanner)

            if scanner.isAtEnd { break }

            // Check for closing delimiter
            if let ch = scanner.peek(), ch == closeDelimiter {
                _ = scanner.scanCharacter()
                return fields
            }

            // Scan field name
            guard let fieldName = scanWord(&scanner) else {
                // Skip character and continue
                _ = scanner.scanCharacter()
                continue
            }

            scanWhitespace(&scanner)

            // Expect '='
            guard let eq = scanner.scanCharacter(), eq == "=" else {
                continue
            }

            scanWhitespace(&scanner)

            // Scan field value (supports {value}, "value", and bare words)
            let value = try scanFieldValue(&scanner, braceDepth: &braceDepth)
            fields[fieldName.lowercased()] = value
        }

        throw BibTeXError.invalidFormat("unexpected end of entry (missing closing brace)")
    }

    private static func scanFieldValue(_ scanner: inout Scanner, braceDepth: inout Int) throws -> String {
        scanWhitespace(&scanner)

        guard let firstChar = scanner.peek() else {
            throw BibTeXError.invalidFormat("expected field value")
        }

        if firstChar == "{" {
            return try scanBracedValue(&scanner, braceDepth: &braceDepth)
        } else if firstChar == "\"" {
            return scanQuotedValue(&scanner)
        } else {
            // Bare word (e.g., a number or macro)
            return scanWord(&scanner) ?? ""
        }
    }

    private static func scanBracedValue(_ scanner: inout Scanner, braceDepth: inout Int) throws -> String {
        // Consume opening brace
        _ = scanner.scanCharacter()
        braceDepth += 1

        var depth = 1
        var value = ""

        while !scanner.isAtEnd {
            guard let ch = scanner.scanCharacter() else { break }
            if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    braceDepth -= 1
                    return value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            value.append(ch)
        }

        throw BibTeXError.invalidFormat("unterminated braced field")
    }

    private static func scanQuotedValue(_ scanner: inout Scanner) -> String {
        // Consume opening quote
        _ = scanner.scanCharacter()
        var value = ""
        var braceDepth = 0
        var escaped = false

        while let ch = scanner.scanCharacter() {
            if escaped {
                value.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" {
                value.append(ch)
                escaped = true
                continue
            }
            if ch == "{" {
                braceDepth += 1
            } else if ch == "}" {
                braceDepth = max(0, braceDepth - 1)
            } else if ch == "\"", braceDepth == 0 {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            value.append(ch)
        }

        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func scanCitationKey(_ scanner: inout Scanner, closeDelimiter: Character) -> String? {
        var key = ""
        while let ch = scanner.peek(),
              !ch.isWhitespace,
              ch != ",",
              ch != closeDelimiter {
            key.append(scanner.scanCharacter()!)
        }
        return key.isEmpty ? nil : key
    }

    private static func scanWord(_ scanner: inout Scanner) -> String? {
        var word = ""
        while let ch = scanner.peek(), ch.isLetter || ch.isNumber || ch == "-" || ch == "_" || ch == ":" {
            word.append(scanner.scanCharacter()!)
        }
        return word.isEmpty ? nil : word
    }

    private static func scanWhitespace(_ scanner: inout Scanner) {
        while let ch = scanner.peek(), ch.isWhitespace || ch == "\n" || ch == "\r" {
            _ = scanner.scanCharacter()
        }
    }
}

extension Scanner {
    fileprivate func peek() -> Character? {
        guard !isAtEnd else { return nil }
        // Save current position, scan one character, then restore
        let savedIndex = currentIndex
        guard let char = scanCharacter() else { return nil }
        currentIndex = savedIndex
        return char
    }
}
