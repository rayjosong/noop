import SwiftUI

// MARK: - NOOP visual foundation
//
// These tokens describe the visual treatment used by NOOP's existing views. They deliberately
// contain no navigation, state, or domain semantics: screens keep their current hierarchy and data
// bindings, while cards, gauges, typography, and chrome share one maintainable source of truth.

public enum NoopVisualStyle {
    // Graphite & Outfit (V1): quiet graphite light surfaces; ink dark is the dark-mode counterpart.
    public static let canvas = Color(light: "#F4F5F6", dark: "#121519")
    public static let surface = Color(light: "#FFFFFF", dark: "#1A1E24")
    public static let surfaceTop = Color(light: "#FFFFFF", dark: "#22272F")
    public static let surfaceBottom = Color(light: "#EBEDF0", dark: "#161A20")
    public static let inset = Color(light: "#EBEDF0", dark: "#22272F")

    public static let border = Color(light: "#DFE2E6", dark: "#2C323B")
    public static let borderHighlight = Color(light: "#FFFFFF", dark: "#3A414D")
    public static let divider = Color(light: "#E6E8EB", dark: "#262C35")

    public static let primaryText = Color(light: "#17191C", dark: "#EDF0F3")
    public static let secondaryText = Color(light: "#434850", dark: "#969EA9")
    public static let tertiaryText = Color(light: "#6B7280", dark: "#7C8590")

    public static let mint = Color(light: "#176643", dark: "#3CD49A")
    public static let mintDeep = Color(light: "#14532D", dark: "#1B3B31")
    public static let mintGlow = Color(light: "#2E7D52", dark: "#5FE3B0")

    public static let cardRadius: CGFloat = 16
    public static let compactRadius: CGFloat = 12
    public static let pillRadius: CGFloat = 999
    public static let pagePadding: CGFloat = 16
    public static let cardPadding: CGFloat = 16
    public static let itemGap: CGFloat = 12
    public static let sectionGap: CGFloat = 26
}

/// Shared card/panel treatment: flat matte cards with a 1px hairline border in dark mode,
/// and the lighter elevated/bordered treatment in light mode.
/// `tint` is intentionally faint in light mode so metric identity never turns the whole card into a coloured tile.
public struct NoopPanelSurface: View {
    public var tint: Color?
    public var cornerRadius: CGFloat
    public var elevated: Bool
    public var surfaceOpacity: Double
    @Environment(\.colorScheme) private var scheme

    public init(
        tint: Color? = nil,
        cornerRadius: CGFloat = NoopVisualStyle.cardRadius,
        elevated: Bool = false,
        surfaceOpacity: Double = 1
    ) {
        self.tint = tint
        self.cornerRadius = cornerRadius
        self.elevated = elevated
        self.surfaceOpacity = surfaceOpacity
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if scheme == .dark {
            // Flat matte card: solid stealth dark fill and crisp 1px hairline border,
            // with no tinted wash, gradient ramp, or heavy shadow.
            shape
                .fill(NoopVisualStyle.surface)
                .overlay(shape.strokeBorder(NoopVisualStyle.border, lineWidth: 1))
                .opacity(surfaceOpacity)
        } else {
            #if os(iOS)
            // Scrolling stacks contain many panels. Layered translucent gradients and blurred shadows
            // multiply their compositing work, so iOS uses one theme-aware fill and a thin tinted rim.
            // This changes decorative depth only; card geometry and the design-system colors stay the same.
            shape
                .fill(NoopVisualStyle.surface)
                .overlay(shape.strokeBorder(
                    tint?.opacity(0.14) ?? NoopVisualStyle.borderHighlight.opacity(elevated ? 0.9 : 0.65),
                    lineWidth: 0.8
                ))
                .opacity(surfaceOpacity)
            #else
            shape
                .fill(
                    LinearGradient(
                        colors: [NoopVisualStyle.surfaceTop, NoopVisualStyle.surfaceBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    if let tint {
                        shape.fill(
                            LinearGradient(
                                colors: [tint.opacity(0.055), tint.opacity(0.012), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [NoopVisualStyle.borderHighlight.opacity(0.72), NoopVisualStyle.border.opacity(0.52)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                )
                .shadow(
                    color: .black.opacity(0.10),
                    radius: elevated ? 18 : 9,
                    x: 0,
                    y: elevated ? 10 : 5
                )
                .opacity(surfaceOpacity)
            #endif
        }
    }
}

/// Shared edge-to-edge chrome for sheet and split-view headers. Unlike a card it has no
/// rounded outline or elevation, but it uses the same top-lit surface ramp and divider token.
public struct NoopChromeSurface: View {
    public init() {}

    public var body: some View {
        LinearGradient(
            colors: [NoopVisualStyle.surfaceTop, NoopVisualStyle.surfaceBottom],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(NoopVisualStyle.divider)
                .frame(height: 0.5)
        }
    }
}

public extension View {
    func noopPanel(
        tint: Color? = nil,
        cornerRadius: CGFloat = NoopVisualStyle.cardRadius,
        elevated: Bool = false,
        surfaceOpacity: Double = 1
    ) -> some View {
        background {
            NoopPanelSurface(
                tint: tint,
                cornerRadius: cornerRadius,
                elevated: elevated,
                surfaceOpacity: surfaceOpacity
            )
        }
    }
}
