import SwiftUI
import UIKit

/// 鉴色 tokens: Chinese traditional colours, picked separately for light and dark.
enum Palette {
    static let bg = dynamic(0xF8F4ED, 0x1A1A1A)          // 汉白玉 / 玄色
    static let surface = dynamic(0xFFFEF8, 0x2E2E2E)     // 象牙白 / 墨韵黑
    static let inset = dynamic(0xF5F0E6, 0x3B3A3E)       // 米白 / 松烟墨
    static let line = dynamic(0xDAD4CB, 0x867E76)        // 浅灰 / 瓦灰
    static let lineStrong = dynamic(0xBBB5AC, 0xA49C93)  // 铅灰 / 中灰
    static let text = dynamic(0x1D1B1C, 0xF8F4ED)        // 墨色 / 汉白玉
    static let text2 = dynamic(0x3B3A3E, 0xE4DFD7)       // 松烟墨 / 珍珠灰
    static let text3 = dynamic(0x424B50, 0xBBB5AC)       // 鸦青 / 铅灰
    static let accent = dynamic(0x2E5D4A, 0x7BC092)      // 苍筤 / 梅子青
    static let accentSoft = dynamic(0xEEF7F2, 0x1A3B2E)  // 月白 / 墨绿
    static let onAccent = dynamic(0xFFFEF8, 0x1A1A1A)    // 象牙白 / 玄色
    static let warn = dynamic(0x806332, 0xF8C471)        // 苍黄 / 缃绮
    static let warnBg = dynamic(0xF9F4DC, 0x4D4030)      // 乳白 / 淡松烟
    static let info = dynamic(0x2A3C5C, 0xC3D7DF)        // 黛蓝 / 井天蓝
    static let infoBg = dynamic(0xE6F2FF, 0x1A3A5F)      // 东方既白 / 青黛
    static let danger = dynamic(0x9E2F2F, 0xF2B9B2)      // 汉绣红 / 粉红

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    /// Serif display type for titles and the word being read.
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .serif) }
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 14
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }
}

extension View {
    func card(padding: CGFloat = 14) -> some View { modifier(CardStyle(padding: padding)) }
}

/// NEW / EXPRESSION / KNOWN / HEARD 3× label. Always text, never colour alone.
struct ItemTag: View {
    let item: VocabItem

    var body: some View {
        let (label, fg, bg): (String, Color, Color) = {
            if item.isKnown { return ("KNOWN", Palette.text3, Palette.inset) }
            if item.isExpression { return ("EXPRESSION", Palette.info, Palette.infoBg) }
            if item.heardCount > 0 { return ("HEARD \(item.heardCount)×", Palette.accent, Palette.accentSoft) }
            return ("NEW", Palette.warn, Palette.warnBg)
        }()
        Text(label)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(bg, in: RoundedRectangle(cornerRadius: 6))
    }
}

struct Chip: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, 12).frame(minHeight: 32)
                .foregroundStyle(selected ? Palette.onAccent : Palette.text2)
                .background(selected ? Palette.accent : Palette.surface, in: Capsule())
                .overlay(Capsule().stroke(selected ? Color.clear : Palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ThinProgress: View {
    let value: Double
    var track = Palette.inset
    var fill = Palette.accent

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// Example sentence with the term in bold accent colour. Matches whole words only,
/// so "in" never lights up the middle of "think".
func highlighted(_ sentence: String, term: String) -> AttributedString {
    var text = AttributedString(sentence)
    func mark(_ r: Range<String.Index>) {
        guard let ar = Range(r, in: text) else { return }
        text[ar].font = .footnote.weight(.bold)
        text[ar].foregroundColor = Palette.accent
    }
    func firstMatch(_ pattern: String) -> Range<String.Index>? {
        sentence.range(of: pattern, options: [.regularExpression, .caseInsensitive])
    }
    let skip: Set<String> = ["sb", "sth", "somebody", "something", "one's", "oneself", "be", "a", "an", "the",
                             "to", "of", "in", "on", "at", "for", "with", "by", "up", "out", "off", "it", "as"]
    // The whole expression as written ("in the near future").
    if !term.contains("sb"), !term.contains("sth"), !term.hasPrefix("be "),
       let r = firstMatch("\\b" + NSRegularExpression.escapedPattern(for: term) + "\\b") {
        mark(r)
        return text
    }
    // Otherwise each content word, allowing endings ("mitigate" -> "mitigated", "ail" -> "ailing").
    for word in term.split(separator: " ").map(String.init) where !skip.contains(word) {
        let stem = word.count > 4 ? String(word.prefix(word.count - 1)) : word
        if let r = firstMatch("\\b" + NSRegularExpression.escapedPattern(for: stem) + "[A-Za-z]*") { mark(r) }
    }
    return text
}

/// Adds a word to My words or takes it out. Text label for VoiceOver, never colour alone.
struct StarButton: View {
    let item: VocabItem
    @Environment(\.modelContext) private var context

    var body: some View {
        Button {
            item.setStarred(!item.isStarred, in: context)
        } label: {
            Image(systemName: item.isStarred ? "star.fill" : "star")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(item.isStarred ? Palette.warn : Palette.text3)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(item.isStarred ? "Remove \(item.term) from My words" : "Add \(item.term) to My words")
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.text3)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.text3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .font(.body)
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Palette.inset, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.line))
    }
}
