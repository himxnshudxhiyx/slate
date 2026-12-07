import AppKit

/// Inline formatting for the note body.
///
/// The body itself stays plain text (search, share and the list preview read
/// it); formatting is saved beside it as `StyleRun`s — ranges with flags and
/// palette *names*, never raw colours, so text recoloured in light mode still
/// reads in dark mode.
struct StyleRun: Codable, Equatable {
    var start: Int          // UTF-16 offsets, as NSString counts them
    var length: Int
    var bold = false
    var italic = false
    var underline = false
    var strike = false
    var color: String?
    var highlight: String?

    var isPlain: Bool { !bold && !italic && !underline && !strike && color == nil && highlight == nil }

    func sameStyle(as o: StyleRun) -> Bool {
        bold == o.bold && italic == o.italic && underline == o.underline && strike == o.strike
            && color == o.color && highlight == o.highlight
    }
}

extension NSAttributedString.Key {
    /// Which palette colour a run uses — read back when saving.
    static let slateColor = NSAttributedString.Key("slateColor")
    static let slateHighlight = NSAttributedString.Key("slateHighlight")
}

enum RichText {
    static let size: CGFloat = 16

    /// Text colours, each tuned for both themes.
    static let colors: [(key: String, name: String, color: NSColor)] = [
        ("terracotta", "Terracotta", dyn(0xb2622d, 0xf6a06b)),
        ("sage", "Sage", dyn(0x56633f, 0xaebf92)),
        ("red", "Red", dyn(0xc0392b, 0xff7b6b)),
        ("blue", "Blue", dyn(0x2f6fb5, 0x7fb2ff)),
        ("purple", "Purple", dyn(0x7d4bb3, 0xc39bff))
    ]

    /// Highlighter fills, soft enough to read through.
    static let highlights: [(key: String, name: String, color: NSColor)] = [
        ("yellow", "Yellow", dyn(0xfbe7a1, 0x6b5a1e)),
        ("peach", "Peach", dyn(0xffd9c2, 0x643312)),
        ("mint", "Mint", dyn(0xd8ecc4, 0x3d472b)),
        ("sky", "Sky", dyn(0xcfe3f7, 0x23405e)),
        ("pink", "Pink", dyn(0xf7d0e2, 0x5e2340))
    ]

    static func font(bold: Bool, italic: Bool) -> NSFont {
        let face = bold ? (italic ? "Figtree-BoldItalic" : "Figtree-Bold") : (italic ? "Figtree-Italic" : "Figtree-Regular")
        if let figtree = NSFont(name: face, size: size) { return figtree }
        // Bundled fonts missing (tests, a broken install): keep the traits anyway.
        var traits: NSFontTraitMask = []
        if bold { traits.insert(.boldFontMask) }
        if italic { traits.insert(.italicFontMask) }
        return NSFontManager.shared.convert(.systemFont(ofSize: size), toHaveTrait: traits)
    }

    /// Read from the font's traits, not its name — true for any face.
    static func isBold(_ font: NSFont?) -> Bool { font?.fontDescriptor.symbolicTraits.contains(.bold) ?? false }
    static func isItalic(_ font: NSFont?) -> Bool { font?.fontDescriptor.symbolicTraits.contains(.italic) ?? false }

    /// Unformatted body text: design's 16px Figtree at line-height 1.7.
    static var base: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 11
        return [.font: font(bold: false, italic: false), .foregroundColor: Tok.nsText, .paragraphStyle: paragraph]
    }

    // MARK: - Saving and loading

    /// The formatted runs in `text`, adjacent identical runs merged.
    static func runs(in text: NSAttributedString) -> [StyleRun] {
        var out: [StyleRun] = []
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attrs, range, _ in
            let font = attrs[.font] as? NSFont
            let run = StyleRun(start: range.location, length: range.length,
                               bold: isBold(font), italic: isItalic(font),
                               underline: (attrs[.underlineStyle] as? Int ?? 0) != 0,
                               strike: (attrs[.strikethroughStyle] as? Int ?? 0) != 0,
                               color: attrs[.slateColor] as? String,
                               highlight: attrs[.slateHighlight] as? String)
            guard !run.isPlain else { return }
            if let last = out.last, last.start + last.length == run.start, last.sameStyle(as: run) {
                out[out.count - 1].length += run.length
            } else {
                out.append(run)
            }
        }
        return out
    }

    /// `plain` with `runs` laid over the base style. Runs that no longer fit
    /// the text (an edit made elsewhere) are clipped rather than trusted.
    static func attributed(_ plain: String, runs: [StyleRun]) -> NSAttributedString {
        let out = NSMutableAttributedString(string: plain, attributes: base)
        for run in runs {
            let range = NSIntersectionRange(NSRange(location: run.start, length: run.length), NSRange(location: 0, length: out.length))
            guard range.length > 0 else { continue }
            out.addAttribute(.font, value: font(bold: run.bold, italic: run.italic), range: range)
            if run.underline { out.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range) }
            if run.strike { out.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range) }
            if let key = run.color, let c = colors.first(where: { $0.key == key }) {
                out.addAttributes([.foregroundColor: c.color, .slateColor: key], range: range)
            }
            if let key = run.highlight, let h = highlights.first(where: { $0.key == key }) {
                out.addAttributes([.backgroundColor: h.color, .slateHighlight: key], range: range)
            }
        }
        return out
    }

    // MARK: - Links

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Every web address in `text`. Worked out fresh each time rather than
    /// saved, so editing a URL or deleting it keeps the link in step.
    static func links(in text: String) -> [(range: NSRange, url: URL)] {
        let ns = text as NSString
        return (detector?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? []).compactMap { match in
            guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
            return (match.range, url)
        }
    }

    static func encode(_ runs: [StyleRun]) -> Data? { runs.isEmpty ? nil : try? JSONEncoder().encode(runs) }
    static func decode(_ data: Data?) -> [StyleRun] { data.flatMap { try? JSONDecoder().decode([StyleRun].self, from: $0) } ?? [] }

    private static func dyn(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                           blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        }
    }
}
