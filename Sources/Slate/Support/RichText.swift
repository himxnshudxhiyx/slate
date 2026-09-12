import Foundation

/// OpenProject stores descriptions as CommonMark, but the text that comes back
/// often carries HTML entities from the web editor (`&quot;`, `&nbsp;`) and
/// backslash escapes. Rendered literally it reads like source code.
enum RichText {

    static func decodeEntities(_ input: String) -> String {
        guard input.contains("&") else { return input }

        var out = input
        let named = [
            "&quot;": "\"", "&apos;": "'", "&nbsp;": " ",
            "&lt;": "<", "&gt;": ">", "&hellip;": "…",
            "&mdash;": "—", "&ndash;": "–", "&rsquo;": "’", "&lsquo;": "‘",
            "&ldquo;": "“", "&rdquo;": "”",
            // Ampersand last, so "&amp;quot;" doesn't become a quote.
            "&amp;": "&"
        ]
        for (entity, replacement) in named where entity != "&amp;" {
            out = out.replacingOccurrences(of: entity, with: replacement)
        }

        // Numeric forms: &#39; and &#x27;
        out = replaceNumericEntities(in: out)
        out = out.replacingOccurrences(of: "&amp;", with: "&")
        return out
    }

    private static func replaceNumericEntities(in input: String) -> String {
        guard input.contains("&#") else { return input }
        var result = ""
        var rest = Substring(input)

        while let start = rest.range(of: "&#") {
            result += rest[rest.startIndex..<start.lowerBound]
            let afterMarker = rest[start.upperBound...]
            guard let end = afterMarker.firstIndex(of: ";") else {
                result += rest[start.lowerBound...]
                return result
            }
            let body = afterMarker[afterMarker.startIndex..<end]
            let isHex = body.first == "x" || body.first == "X"
            let digits = isHex ? body.dropFirst() : body

            if let code = UInt32(digits, radix: isHex ? 16 : 10), let scalar = Unicode.Scalar(code) {
                result.append(Character(scalar))
            } else {
                result += rest[start.lowerBound...afterMarker.index(after: end)]
            }
            rest = afterMarker[afterMarker.index(after: end)...]
        }
        result += rest
        return result
    }

    /// Markdown with newlines intact.
    ///
    /// `.inlineOnlyPreservingWhitespace` is deliberate: full markdown parsing
    /// collapses the line breaks that make a pasted API payload readable, while
    /// still leaving **bold** and `code` as literal asterisks and backticks.
    static func attributed(_ raw: String) -> AttributedString {
        let cleaned = decodeEntities(raw)
            .replacingOccurrences(of: "\\-", with: "-")
            .replacingOccurrences(of: "\\_", with: "_")

        if let parsed = try? AttributedString(
            markdown: cleaned,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace,
                           failurePolicy: .returnPartiallyParsedIfPossible)
        ) {
            return parsed
        }
        return AttributedString(cleaned)
    }
}
