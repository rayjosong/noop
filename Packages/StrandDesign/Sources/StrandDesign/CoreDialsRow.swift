import SwiftUI

// MARK: - WHOOP Core Dials Row
//
// Three equal-width circular dials side by side: SLEEP, RECOVERY, STRAIN.
// Thin flat `#2C2C2E` track, flat single-color zone arc, bold condensed tabular
// centered numeral, uppercase tracked label below, and optional tap callbacks.
// Zero ambient bloom, zero gradients — built for pure-black `#000000` / matte `#16181C` surfaces.

public struct WhoopCoreDialsRow: View {

    /// Sleep performance / score on `0...100`. `nil` shows `"--"` with an empty track.
    public var sleepScore: Double?
    /// Recovery score on `0...100`. `nil` shows `"--"` with an empty track.
    public var recoveryScore: Double?
    /// Strain value on `0...strainOutOf`. `nil` shows `"--"` with an empty track.
    public var strain: Double?
    /// Maximum of the strain scale (default `21` for WHOOP Day Strain).
    public var strainOutOf: Double

    /// Uppercase labels under each dial (override to pass localized copy).
    public var sleepLabel: String
    public var recoveryLabel: String
    public var strainLabel: String

    /// Optional tap callbacks for each dial.
    public var onSleepTap: (() -> Void)?
    public var onRecoveryTap: (() -> Void)?
    public var onStrainTap: (() -> Void)?

    /// Diameter of each circular dial ring.
    public var diameter: CGFloat
    /// Stroke thickness for the track and progress arc.
    public var lineWidth: CGFloat
    /// Horizontal spacing between the three equal-width dial columns.
    public var spacing: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private static let trackColor = Color(light: "#E5E5EA", dark: "#2C2C2E")
    private static let sleepColor = Color(light: "#2E78D2", dark: "#6FA8E8")
    private static let strainColor = Color(light: "#0069B4", dark: "#0093E7")
    private static let recoveryGreen = Color(light: "#00A86B", dark: "#00F19F")
    private static let recoveryYellow = Color(light: "#C9A200", dark: "#FFD700")
    private static let recoveryRed = Color(light: "#D92D20", dark: "#FF3B30")

    public init(
        sleepScore: Double?,
        recoveryScore: Double?,
        strain: Double?,
        strainOutOf: Double = 21,
        sleepLabel: String = "SLEEP",
        recoveryLabel: String = "RECOVERY",
        strainLabel: String = "STRAIN",
        diameter: CGFloat = 86,
        lineWidth: CGFloat = 5.5,
        spacing: CGFloat = 12,
        onSleepTap: (() -> Void)? = nil,
        onRecoveryTap: (() -> Void)? = nil,
        onStrainTap: (() -> Void)? = nil
    ) {
        self.sleepScore = sleepScore
        self.recoveryScore = recoveryScore
        self.strain = strain
        self.strainOutOf = max(strainOutOf, 1)
        self.sleepLabel = sleepLabel
        self.recoveryLabel = recoveryLabel
        self.strainLabel = strainLabel
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.spacing = spacing
        self.onSleepTap = onSleepTap
        self.onRecoveryTap = onRecoveryTap
        self.onStrainTap = onStrainTap
    }

    public var body: some View {
        HStack(alignment: .top, spacing: spacing) {
            dialSlot(
                fraction: sleepFraction,
                valueText: sleepText,
                label: sleepLabel,
                tint: Self.sleepColor,
                action: onSleepTap
            )
            dialSlot(
                fraction: recoveryFraction,
                valueText: recoveryText,
                label: recoveryLabel,
                tint: recoveryTint,
                action: onRecoveryTap
            )
            dialSlot(
                fraction: strainFraction,
                valueText: strainText,
                label: strainLabel,
                tint: Self.strainColor,
                action: onStrainTap
            )
        }
        .onAppear {
            withAnimation(StrandMotion.drawIn(reduced: reduceMotion)) {
                appeared = true
            }
        }
    }

    private var sleepFraction: Double {
        guard let sleepScore else { return 0 }
        return min(max(sleepScore / 100.0, 0), 1)
    }

    private var recoveryFraction: Double {
        guard let recoveryScore else { return 0 }
        return min(max(recoveryScore / 100.0, 0), 1)
    }

    private var strainFraction: Double {
        guard let strain else { return 0 }
        return min(max(strain / strainOutOf, 0), 1)
    }

    private var sleepText: String {
        guard let sleepScore else { return "--" }
        return "\(Int(sleepScore.rounded()))%"
    }

    private var recoveryText: String {
        guard let recoveryScore else { return "--" }
        return "\(Int(recoveryScore.rounded()))%"
    }

    private var strainText: String {
        guard let strain else { return "--" }
        return String(format: "%.1f", strain)
    }

    private var recoveryTint: Color {
        guard let recoveryScore else { return Self.trackColor }
        switch recoveryScore {
        case 67...: return Self.recoveryGreen
        case 34...: return Self.recoveryYellow
        default:    return Self.recoveryRed
        }
    }

    @ViewBuilder
    private func dialSlot(
        fraction: Double,
        valueText: String,
        label: String,
        tint: Color,
        action: (() -> Void)?
    ) -> some View {
        let dial = WhoopDialView(
            fraction: appeared ? fraction : 0,
            valueText: valueText,
            label: label,
            tint: tint,
            trackColor: Self.trackColor,
            diameter: diameter,
            lineWidth: lineWidth
        )
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(valueText))

        if let action {
            Button(action: action) {
                dial
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
        } else {
            dial
        }
    }
}

private struct WhoopDialView: View {
    let fraction: Double
    let valueText: String
    let label: String
    let tint: Color
    let trackColor: Color
    let diameter: CGFloat
    let lineWidth: CGFloat

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                if fraction > 0.001 {
                    Circle()
                        .trim(from: 0, to: min(max(fraction, 0), 1))
                        .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }

                Text(valueText)
                    .font(StrandFont.number(diameter * 0.27, weight: .bold))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .padding(.horizontal, lineWidth + 4)
                    .contentTransition(.numericText())
            }
            .frame(width: diameter, height: diameter)

            Text(label)
                .font(StrandFont.overline)
                .tracking(StrandFont.overlineTracking)
                .textCase(.uppercase)
                .foregroundStyle(StrandPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

#if DEBUG
#Preview("WhoopCoreDialsRow") {
    VStack(spacing: 24) {
        WhoopCoreDialsRow(
            sleepScore: 84,
            recoveryScore: 78,
            strain: 13.4,
            onSleepTap: {},
            onRecoveryTap: {},
            onStrainTap: {}
        )
        WhoopCoreDialsRow(
            sleepScore: 68,
            recoveryScore: 49,
            strain: 8.2
        )
        WhoopCoreDialsRow(
            sleepScore: 52,
            recoveryScore: 24,
            strain: nil
        )
    }
    .padding(24)
    .background(NoopVisualStyle.canvas)
    .preferredColorScheme(.dark)
}
#endif
