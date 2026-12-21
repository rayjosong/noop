import SwiftUI
import CoreText
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Strand Typography (§9.2)
//
// Outfit (bundled, SIL OFL) for UI copy and numerals: a modern geometric sans with
// tabular figures for live values. Named text styles retain Dynamic Type scaling via
// Font.custom(relativeTo:), and SF Mono remains reserved for logs.
//
// All numeric styles use `.monospacedDigit()` so live values don't reflow.

public enum StrandFont {

    // MARK: Family

    /// Register the bundled Outfit faces once. Falls back silently to the system sans
    /// if registration fails, so text always renders.
    private static let registerOutfit: Void = {
        for weight in [400, 500, 600, 700] {
            guard let url = Bundle.module.url(forResource: "Outfit-\(weight)", withExtension: "ttf", subdirectory: "Fonts")
                    ?? Bundle.module.url(forResource: "Outfit-\(weight)", withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    private static func outfitName(_ weight: Font.Weight) -> String {
        if weight == .bold || weight == .heavy || weight == .black { return "Outfit-Bold" }
        if weight == .semibold { return "Outfit-SemiBold" }
        if weight == .medium { return "Outfit-Medium" }
        return "Outfit-Regular"
    }

    private static func outfit(_ size: CGFloat, weight: Font.Weight) -> Font {
        _ = registerOutfit
        return Font.custom(outfitName(weight), size: size).monospacedDigit()
    }

    private static func outfit(_ style: Font.TextStyle, weight: Font.Weight, size: CGFloat) -> Font {
        _ = registerOutfit
        return Font.custom(outfitName(weight), size: size, relativeTo: style).monospacedDigit()
    }

    private static func condensedNumeric(_ size: CGFloat, weight: Font.Weight) -> Font {
        outfit(size, weight: weight)
    }

    private static func condensedNumeric(_ style: Font.TextStyle, weight: Font.Weight) -> Font {
        let size: CGFloat = switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
        return outfit(style, weight: weight, size: size)
    }

    // MARK: Scale (§9.2)

    /// Display 64–80 / Bold — the gauge score number. Condensed system sans with tight
    /// tracking (≈ -0.04em) and tabular digits so a changing value never reflows.
    public static func display(_ size: CGFloat = 72) -> Font {
        condensedNumeric(size, weight: .bold)
    }

    /// The tight tracking for big display numbers (≈ -0.04em). Apply alongside
    /// `display(_:)` at the use site, e.g. `.tracking(StrandFont.displayTracking(72))`.
    public static func displayTracking(_ size: CGFloat = 72) -> CGFloat {
        -size * 0.04
    }

    /// A condensed numeric style at an arbitrary size/weight — the house
    /// numeral. Tabular so live values align. Use anywhere a score/number is shown.
    public static func rounded(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        condensedNumeric(size, weight: weight)
    }

    /// Title1 28 / Bold. Scales with Dynamic Type.
    public static let title1 = outfit(.title, weight: .bold, size: 28)

    /// Title2 22 / Semibold. Scales with Dynamic Type.
    public static let title2 = outfit(.title2, weight: .semibold, size: 22)

    /// Headline 17 / Semibold. Scales with Dynamic Type.
    public static let headline = outfit(.headline, weight: .semibold, size: 17)

    /// Body 15 / Regular. Scales with Dynamic Type.
    public static let body = outfit(.body, weight: .regular, size: 17)

    /// Subhead 13. Scales with Dynamic Type.
    public static let subhead = outfit(.subheadline, weight: .regular, size: 15)

    /// Caption 12. Scales with Dynamic Type.
    public static let caption = outfit(.caption, weight: .regular, size: 12)

    /// Footnote 11. Scales with Dynamic Type.
    public static let footnote = outfit(.footnote, weight: .regular, size: 13)

    /// Overline 11 / Bold, +1.4 tracking (apply `.tracking(1.4)` at use site;
    /// `strandOverline()` does it for you). Sparing ALL-CAPS labels. Scales with Dynamic Type.
    ///
    /// Also the face for compact status copy in constrained chrome (the Today header's sync capsule),
    /// used there WITHOUT the tracking — that is sentence case, not an overline, and the letter-spacing
    /// is what makes an overline read as one.
    public static let overline = outfit(.caption2, weight: .semibold, size: 11)

    /// `overline` at a custom point size — same geometric system face, weight and Dynamic-Type scaling
    /// (relativeTo `.caption2`), just smaller. Passing 11 returns `overline` size. Lets a caller
    /// shrink an ALL-CAPS label to fit a small container without losing accessibility text-scaling.
    public static func overlineScaled(_ size: CGFloat) -> Font {
        #if canImport(UIKit)
        let base = UIFont(name: "Outfit-SemiBold", size: size) ?? UIFont.systemFont(ofSize: size, weight: .semibold)
        return Font(UIFontMetrics(forTextStyle: .caption2).scaledFont(for: base))
        #elseif canImport(AppKit)
        return Font(NSFont(name: "Outfit-SemiBold", size: size) ?? NSFont.systemFont(ofSize: size, weight: .semibold))
        #else
        return outfit(size, weight: .semibold)
        #endif
    }

    /// Mono 13 (SF Mono) — raw / log views. Tabular by nature.
    public static let mono = Font.system(size: 13, weight: .regular, design: .monospaced)

    // MARK: Numeric variants (condensed tabular digits)

    /// A numeric style at an arbitrary size/weight, for live values — condensed system
    /// sans, tabular digits. This is the tile/value numeral.
    public static func number(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        condensedNumeric(size, weight: weight)
    }

    /// Condensed body number — for inline live values that should align. Scales with Dynamic
    /// Type alongside its sibling `body`/`caption` labels so a value and its label stay matched.
    public static let bodyNumber = condensedNumeric(.body, weight: .medium)

    /// Condensed caption number — for small live values (sparklines, chips). Scales with Dynamic Type.
    public static let captionNumber = condensedNumeric(.caption, weight: .medium)

    /// Mono at an arbitrary size.
    public static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// The recommended tracking for overline text (bold ALL-CAPS section headers).
    public static let overlineTracking: CGFloat = 0.2
}

// MARK: - Text helpers

public extension Text {
    /// Style as a section label: sentence case, semibold, quiet tracking, secondary text.
    func strandOverline() -> some View {
        self.font(StrandFont.overline)
            .tracking(StrandFont.overlineTracking)
            .foregroundStyle(StrandPalette.textSecondary)
    }
}

public extension View {
    /// Convenience: an overline-styled label string.
    static func strandOverline(_ string: String) -> some View {
        Text(string).strandOverline()
    }
}

#if DEBUG
#Preview("Typography") {
    ScrollView {
        VStack(alignment: .leading, spacing: 18) {
            Text("88").font(StrandFont.display(72)).tracking(StrandFont.displayTracking(72)).foregroundStyle(StrandPalette.textPrimary)
            Text("Title 1 / Bold 28").font(StrandFont.title1).foregroundStyle(StrandPalette.textPrimary)
            Text("Title 2 / Semibold 22").font(StrandFont.title2).foregroundStyle(StrandPalette.textPrimary)
            Text("Headline / Semibold 17").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
            Text("Body / Regular 15 — the thread of you, read in full.")
                .font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
            Text("Subhead 13").font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
            Text("Caption 12").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            Text("Footnote 11").font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
            Text("Overline").strandOverline()
            Text("0xAA 41 00 1c crc32=f3a1  mono 13").font(StrandFont.mono).foregroundStyle(StrandPalette.textSecondary)
            HStack(spacing: 4) {
                Text("HRV").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                Text("62").font(StrandFont.bodyNumber).foregroundStyle(StrandPalette.textPrimary)
                Text("ms").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(width: 520, height: 620)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}
#endif
