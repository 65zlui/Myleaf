import Foundation
#if os(macOS)
import AppKit

extension LaTeXTokenType {
    /// Syntax color for each token type, adapted for both light and dark modes.
    func color(isDark: Bool) -> NSColor {
        switch self {
        case .comment:
            return NSColor(hex: isDark ? 0x6A9955 : 0x008000)
        case .command:
            return NSColor(hex: isDark ? 0x569CD6 : 0x0000FF)
        case .environmentKeyword:
            return NSColor(hex: isDark ? 0xC586C0 : 0xAF00DB)
        case .argumentBrace:
            return NSColor(hex: isDark ? 0xD4D4D4 : 0xA31515)
        case .optionalBrace:
            return NSColor(hex: isDark ? 0xD4D4D4 : 0xA31515)
        case .mathDelimiter:
            return NSColor(hex: isDark ? 0xCE9178 : 0xCD3131)
        case .mathContent:
            return NSColor(hex: isDark ? 0xCE9178 : 0xCD3131)
        case .text:
            return .textColor
        }
    }
}

extension NSColor {
    convenience init(hex: Int) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}

/// Renders `LaTeXTokenizer` output into an AppKit `NSAttributedString`.
struct LaTeXSyntaxHighlighter {

    /// The default font for the editor.
    let font: NSFont

    /// Whether the current appearance is dark mode.
    let isDark: Bool

    init(font: NSFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), isDark: Bool = false) {
        self.font = font
        self.isDark = isDark
    }

    /// Returns an attributed string with syntax highlighting applied.
    func highlightedString(from source: String) -> NSAttributedString {
        let textColor = LaTeXTokenType.text.color(isDark: isDark)
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]

        let attributed = NSMutableAttributedString(string: source, attributes: baseAttributes)
        let result = LaTeXTokenizer.tokenize(source)

        for token in result.tokens {
            let color = token.type.color(isDark: isDark)
            attributed.addAttribute(.foregroundColor, value: color, range: token.range)

            if token.bold,
               let boldFont = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(.bold), size: font.pointSize) {
                attributed.addAttribute(.font, value: boldFont, range: token.range)
            }
        }

        // Math content is colored after ordinary tokens, but never inside comments.
        let mathColor = LaTeXTokenType.mathContent.color(isDark: isDark)
        for range in result.mathContentRanges {
            attributed.addAttribute(.foregroundColor, value: mathColor, range: range)
        }

        // Comments have the final word, regardless of what they contain.
        let commentColor = LaTeXTokenType.comment.color(isDark: isDark)
        for range in result.commentRanges {
            attributed.addAttribute(.foregroundColor, value: commentColor, range: range)
        }

        return attributed
    }
}
#endif
