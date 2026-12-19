import SwiftUI
import StrandDesign
import StrandAnalytics

/// Self-contained Phase 3 Healthspan screen: Body Age vs Chronological Age hero,
/// Pace of Aging gauge (`0.5x`–`3.0x`), signed factor contribution bars (protective vs aging),
/// interactive What-If habit simulator, and non-clinical wellness disclaimer.
///
/// Dependencies are strictly `SwiftUI` + `StrandDesign` + `StrandAnalytics` so this view
/// renders cleanly both in-app and inside a standalone SwiftUI QA harness.
public struct HealthspanView: View {

    // MARK: - What-If Lever Definition

    public struct WhatIfLever: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let subtitle: String
        public let icon: String
        public let delta: PaceOfAgingEngine.WhatIfDelta

        public init(
            id: String,
            title: String,
            subtitle: String,
            icon: String,
            delta: PaceOfAgingEngine.WhatIfDelta
        ) {
            self.id = id
            self.title = title
            self.subtitle = subtitle
            self.icon = icon
            self.delta = delta
        }

        public static let defaults: [WhatIfLever] = [
            WhatIfLever(
                id: "sleep_15",
                title: "+15 min sleep",
                subtitle: "More recovery time each night",
                icon: "bed.double.fill",
                delta: .sleepPlus15Min
            ),
            WhatIfLever(
                id: "consistency_10",
                title: "+10% regularity",
                subtitle: "Steadier bedtime & wake schedule",
                icon: "clock.arrow.circlepath",
                delta: .sleepRegularityPlus10Pct
            ),
            WhatIfLever(
                id: "steps_2000",
                title: "+2,000 steps / day",
                subtitle: "Daily low-intensity movement",
                icon: "figure.walk",
                delta: .stepsPlus2000
            ),
            WhatIfLever(
                id: "strength_60",
                title: "+60 min strength / wk",
                subtitle: "Two extra resistance sessions",
                icon: "dumbbell.fill",
                delta: .strengthPlus60Min
            ),
            WhatIfLever(
                id: "zone45_30",
                title: "+30 min Zone 4–5 / wk",
                subtitle: "Vigorous aerobic stimulus",
                icon: "flame.fill",
                delta: .zone4to5Plus30Min
            ),
            WhatIfLever(
                id: "rhr_minus_3",
                title: "−3 bpm resting HR",
                subtitle: "Improved cardiac efficiency",
                icon: "heart.fill",
                delta: .restingHRMinus3Bpm
            ),
        ]
    }

    // MARK: - Inputs & State

    public let recent30d: PaceOfAgingEngine.HealthspanInputs
    public let baseline180d: PaceOfAgingEngine.HealthspanInputs?
    public let levers: [WhatIfLever]

    @State private var selectedLeverIDs: Set<String> = []

    public init(
        recent30d: PaceOfAgingEngine.HealthspanInputs,
        baseline180d: PaceOfAgingEngine.HealthspanInputs? = nil,
        levers: [WhatIfLever] = WhatIfLever.defaults
    ) {
        self.recent30d = recent30d
        self.baseline180d = baseline180d
        self.levers = levers
    }

    // MARK: - Derived State

    private var baseResult: PaceOfAgingEngine.HealthspanResult? {
        PaceOfAgingEngine.computeHealthspan(recent30d: recent30d, baseline180d: baseline180d)
    }

    private var activeWhatIf: PaceOfAgingEngine.WhatIfResult? {
        guard !selectedLeverIDs.isEmpty else { return nil }
        let deltas = levers.filter { selectedLeverIDs.contains($0.id) }.map(\.delta)
        let combined = PaceOfAgingEngine.WhatIfDelta.combine(deltas)
        return PaceOfAgingEngine.simulateWhatIf(
            base: recent30d,
            delta: combined,
            baseline180d: baseline180d
        )
    }

    private var displayedResult: PaceOfAgingEngine.HealthspanResult? {
        activeWhatIf?.projectedResult ?? baseResult
    }

    // MARK: - Body

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection

                if let result = displayedResult, let base = baseResult {
                    heroCard(result: result, base: base, whatIf: activeWhatIf)
                    paceGaugeCard(result: result, base: base, isSimulating: activeWhatIf != nil)
                    contributionsCard(result: result)
                    whatIfSection(base: base)
                    disclaimerCard
                } else {
                    insufficientDataCard
                    disclaimerCard
                }
            }
            .padding(16)
        }
        .background(StrandPalette.surfaceBase)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("HEALTHSPAN").strandOverline()
                Text("Pace of Aging")
                    .font(StrandFont.title1)
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            Spacer()
            if !selectedLeverIDs.isEmpty {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        selectedLeverIDs.removeAll()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Reset")
                    }
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(StrandPalette.surfaceRaised))
                    .overlay(Capsule().strokeBorder(StrandPalette.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Hero Card (Body Age vs Chronological Age)

    private func heroCard(
        result: PaceOfAgingEngine.HealthspanResult,
        base: PaceOfAgingEngine.HealthspanResult,
        whatIf: PaceOfAgingEngine.WhatIfResult?
    ) -> some View {
        let isYounger = result.deltaYears >= 0
        let deltaColor = deltaTint(result.deltaYears)

        return StrandCard(padding: 20, tint: deltaColor.opacity(0.35)) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(whatIf == nil ? "BODY AGE" : "PROJECTED BODY AGE")
                        .strandOverline()
                    Spacer()
                    if let sim = whatIf {
                        Text(String(format: "What-If %@ yrs", signedOneDecimal(sim.bodyAgeDeltaYears)))
                            .font(StrandFont.captionNumber)
                            .foregroundStyle(sim.bodyAgeDeltaYears <= 0 ? StrandPalette.statusPositive : StrandPalette.statusCritical)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(
                                    (sim.bodyAgeDeltaYears <= 0 ? StrandPalette.statusPositive : StrandPalette.statusCritical)
                                        .opacity(0.16)
                                )
                            )
                    } else {
                        Text(String(format: "±%.0f yr band", result.bandYears))
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(String(format: "%.1f", result.bodyAge))
                        .font(StrandFont.display(64))
                        .tracking(StrandFont.displayTracking(64))
                        .foregroundStyle(StrandPalette.textPrimary)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("years")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Text(deltaSummaryLabel(result.deltaYears))
                            .font(StrandFont.captionNumber)
                            .foregroundStyle(deltaColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(deltaColor.opacity(0.16)))
                    }
                    Spacer()
                }

                Divider().overlay(StrandPalette.hairline)

                HStack(spacing: 12) {
                    heroStatPill(
                        label: "Chronological",
                        value: String(format: "%.0f yr", result.chronoAge),
                        accent: StrandPalette.textPrimary
                    )
                    heroStatPill(
                        label: "Vitality",
                        value: String(format: "%.0f / 100", result.vitality),
                        accent: isYounger ? StrandPalette.statusPositive : StrandPalette.statusWarning
                    )
                    heroStatPill(
                        label: "Signals",
                        value: "\(result.factorsUsed)",
                        accent: StrandPalette.accent
                    )
                }

                if whatIf != nil {
                    Text(String(format: "Baseline Body Age: %.1f yrs · Pace %.2fx", base.bodyAge, base.paceOfAging))
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }

    private func heroStatPill(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
            Text(value)
                .font(StrandFont.bodyNumber)
                .foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StrandPalette.surfaceInset))
    }

    // MARK: - Pace of Aging Gauge (0.5x – 3.0x)

    private func paceGaugeCard(
        result: PaceOfAgingEngine.HealthspanResult,
        base: PaceOfAgingEngine.HealthspanResult,
        isSimulating: Bool
    ) -> some View {
        let paceColor = paceTint(result.paceOfAging)

        return StrandCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("PACE OF AGING").strandOverline()
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(String(format: "%.2fx", result.paceOfAging))
                                .font(StrandFont.number(36, weight: .bold))
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text(result.paceCategory.label)
                                .font(StrandFont.caption)
                                .foregroundStyle(paceColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(paceColor.opacity(0.16)))
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(result.hasBaselineComparison ? "30d vs 180d" : "30d state")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textTertiary)
                        Text(trendLabel(result))
                            .font(StrandFont.captionNumber)
                            .foregroundStyle(result.trendDeltaYears <= 0 ? StrandPalette.statusPositive : StrandPalette.statusWarning)
                    }
                }

                // Spectrum bar: 0.5x (Slower) → 1.0x (Chronological) → 3.0x (Faster)
                GeometryReader { geo in
                    let width = geo.size.width
                    let activeX = paceNormalized(result.paceOfAging) * width
                    let baseX = paceNormalized(base.paceOfAging) * width
                    let oneXX = paceNormalized(1.0) * width

                    ZStack(alignment: .leading) {
                        // Gradient track
                        Capsule()
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: StrandPalette.statusPositive, location: 0.0),
                                        .init(color: StrandPalette.statusPositive.opacity(0.75), location: 0.20),
                                        .init(color: StrandPalette.statusWarning, location: 0.40),
                                        .init(color: StrandPalette.statusCritical, location: 1.0),
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 12)

                        // 1.0x chronological reference tick
                        Rectangle()
                            .fill(StrandPalette.textPrimary.opacity(0.8))
                            .frame(width: 2, height: 18)
                            .position(x: oneXX, y: 12)

                        // Ghost marker for baseline while simulating
                        if isSimulating {
                            Circle()
                                .strokeBorder(StrandPalette.textPrimary.opacity(0.6), lineWidth: 2)
                                .background(Circle().fill(StrandPalette.surfaceBase.opacity(0.85)))
                                .frame(width: 16, height: 16)
                                .position(x: baseX, y: 12)
                        }

                        // Active marker
                        Circle()
                            .fill(StrandPalette.textPrimary)
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle()
                                    .fill(paceColor)
                                    .frame(width: 10, height: 10)
                            )
                            .position(x: min(max(activeX, 10), max(10, width - 10)), y: 12)
                    }
                }
                .frame(height: 24)

                HStack {
                    Text("0.5x Slower")
                    Spacer()
                    Text("1.0x")
                        .foregroundStyle(StrandPalette.textSecondary)
                    Spacer()
                    Text("1.5x")
                    Spacer()
                    Text("2.0x")
                    Spacer()
                    Text("3.0x Faster")
                }
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    // MARK: - Factor Breakdown Bars (Protective vs Aging)

    private func contributionsCard(result: PaceOfAgingEngine.HealthspanResult) -> some View {
        let sorted = result.contributions.sorted { $0.yearsImpact < $1.yearsImpact }
        let maxAbs = max(1.0, sorted.map { abs($0.yearsImpact) }.max() ?? 1.0)

        return StrandCard(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("FACTOR BREAKDOWN").strandOverline()
                    Spacer()
                    HStack(spacing: 10) {
                        legendDot(color: StrandPalette.statusPositive, text: "Protective")
                        legendDot(color: StrandPalette.statusCritical, text: "Aging")
                    }
                }

                VStack(spacing: 10) {
                    ForEach(sorted) { item in
                        contributionRow(item, maxAbsYears: maxAbs)
                    }
                }

                Text("\(result.factorsUsed) wellness signals included · minimum \(PaceOfAgingEngine.minFactors) required.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .padding(.top, 2)
            }
        }
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
        }
    }

    private func contributionRow(_ item: PaceOfAgingEngine.Contribution, maxAbsYears: Double) -> some View {
        let isProtective = item.yearsImpact < -0.02
        let isAging = item.yearsImpact > 0.02
        let barColor: Color = isProtective
            ? StrandPalette.statusPositive
            : (isAging ? StrandPalette.statusCritical : StrandPalette.textTertiary)
        let frac = min(1.0, abs(item.yearsImpact) / maxAbsYears)

        return HStack(spacing: 10) {
            Text(item.label)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textPrimary)
                .frame(width: 132, alignment: .leading)
                .lineLimit(1)

            GeometryReader { geo in
                let half = geo.size.width / 2.0
                let barWidth = max(isProtective || isAging ? 4.0 : 2.0, half * frac)

                ZStack {
                    // Center zero-line track
                    Capsule()
                        .fill(StrandPalette.surfaceInset)
                        .frame(height: 8)
                    Rectangle()
                        .fill(StrandPalette.hairlineStrong)
                        .frame(width: 1, height: 14)

                    if isProtective {
                        // Protective extends left of center
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(barColor)
                                .frame(width: barWidth, height: 8)
                            Spacer().frame(width: half)
                        }
                    } else if isAging {
                        // Aging extends right of center
                        HStack(spacing: 0) {
                            Spacer().frame(width: half)
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(barColor)
                                .frame(width: barWidth, height: 8)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .frame(height: 16)

            Text(String(format: "%@ yr", signedOneDecimal(item.yearsImpact)))
                .font(StrandFont.captionNumber)
                .foregroundStyle(barColor)
                .frame(width: 56, alignment: .trailing)
        }
    }

    // MARK: - Interactive What-If Simulator

    private func whatIfSection(base: PaceOfAgingEngine.HealthspanResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("WHAT-IF SIMULATOR").strandOverline()
                Spacer()
                Text(selectedLeverIDs.isEmpty ? "Tap habits to project" : "\(selectedLeverIDs.count) active")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10),
                ],
                spacing: 10
            ) {
                ForEach(levers) { lever in
                    let isSelected = selectedLeverIDs.contains(lever.id)
                    let preview = PaceOfAgingEngine.simulateWhatIf(
                        base: recent30d,
                        delta: lever.delta,
                        baseline180d: baseline180d
                    )
                    leverCard(lever: lever, isSelected: isSelected, preview: preview)
                }
            }
        }
    }

    private func leverCard(
        lever: WhatIfLever,
        isSelected: Bool,
        preview: PaceOfAgingEngine.WhatIfResult?
    ) -> some View {
        let ageDelta = preview?.bodyAgeDeltaYears ?? 0
        let paceDelta = preview?.paceOfAgingDelta ?? 0
        let highlight = isSelected ? StrandPalette.statusPositive : StrandPalette.hairline

        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                if isSelected {
                    selectedLeverIDs.remove(lever.id)
                } else {
                    selectedLeverIDs.insert(lever.id)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: lever.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? StrandPalette.statusPositive : StrandPalette.accent)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(isSelected ? StrandPalette.statusPositive : StrandPalette.textTertiary)
                }

                Text(lever.title)
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(lever.subtitle)
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    Text(String(format: "%@ yr", signedOneDecimal(ageDelta)))
                        .font(StrandFont.captionNumber)
                        .foregroundStyle(ageDelta < -0.01 ? StrandPalette.statusPositive : StrandPalette.textTertiary)
                    Text("·")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                    Text(String(format: "%@x", signedTwoDecimals(paceDelta)))
                        .font(StrandFont.captionNumber)
                        .foregroundStyle(paceDelta < -0.005 ? StrandPalette.statusPositive : StrandPalette.textTertiary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? StrandPalette.statusPositive.opacity(0.10) : StrandPalette.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(highlight, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(StrandPressableButtonStyle(cornerRadius: 16))
    }

    // MARK: - Insufficient Data & Disclaimer

    private var insufficientDataCard: some View {
        StrandCard(padding: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("NOT ENOUGH SIGNALS YET").strandOverline()
                Text("Healthspan needs at least \(PaceOfAgingEngine.minFactors) wearable or workout signals before showing Body Age and Pace of Aging.")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }

    private var disclaimerCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .font(.system(size: 14))
                .foregroundStyle(StrandPalette.textTertiary)
                .padding(.top, 2)
            Text(PaceOfAgingEngine.wellnessDisclaimer)
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StrandPalette.surfaceInset))
    }

    // MARK: - Formatting Helpers

    private func paceNormalized(_ pace: Double) -> CGFloat {
        let clamped = min(max(pace, PaceOfAgingEngine.minPaceOfAging), PaceOfAgingEngine.maxPaceOfAging)
        let span = PaceOfAgingEngine.maxPaceOfAging - PaceOfAgingEngine.minPaceOfAging
        return CGFloat((clamped - PaceOfAgingEngine.minPaceOfAging) / span)
    }

    private func paceTint(_ pace: Double) -> Color {
        if pace < 0.90 { return StrandPalette.statusPositive }
        if pace < 1.15 { return StrandPalette.statusWarning }
        return StrandPalette.statusCritical
    }

    private func deltaTint(_ deltaYears: Double) -> Color {
        if deltaYears >= 0.5 { return StrandPalette.statusPositive }
        if deltaYears <= -0.5 { return StrandPalette.statusCritical }
        return StrandPalette.textSecondary
    }

    private func deltaSummaryLabel(_ deltaYears: Double) -> String {
        if abs(deltaYears) < 0.05 { return "At your age" }
        if deltaYears > 0 {
            return String(format: "%.1f yrs younger", deltaYears)
        } else {
            return String(format: "%.1f yrs older", abs(deltaYears))
        }
    }

    private func trendLabel(_ result: PaceOfAgingEngine.HealthspanResult) -> String {
        guard result.hasBaselineComparison else { return "No 180d baseline" }
        if abs(result.trendDeltaYears) < 0.05 { return "Holding steady" }
        return String(format: "%@ yr trend", signedOneDecimal(result.trendDeltaYears))
    }

    private func signedOneDecimal(_ value: Double) -> String {
        if abs(value) < 0.05 { return "0.0" }
        return String(format: "%+.1f", value)
    }

    private func signedTwoDecimals(_ value: Double) -> String {
        if abs(value) < 0.005 { return "0.00" }
        return String(format: "%+.2f", value)
    }

    // MARK: - Sample Factory (QA Harness & Previews)

    /// Realistic sample profile with mixed protective and aging factors so every bar and What-If lever
    /// demonstrates meaningful movement in previews and standalone QA harnesses.
    public static var sample: HealthspanView {
        let recent = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 36,
            restingHR: 62,
            vo2max: 49.0,
            expectedVO2max: 45.0,
            sleepHours: 6.4,
            sleepConsistency: 0.72,
            rmssd: 42,
            rmssdNorm: 36,
            dailySteps: 6400,
            weeklyZone1to3Minutes: 175,
            weeklyZone4to5Minutes: 38,
            weeklyStrengthMinutes: 35,
            leanBodyMassPct: 76.5
        )
        let baseline = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 36,
            restingHR: 60,
            vo2max: 48.0,
            expectedVO2max: 45.0,
            sleepHours: 6.8,
            sleepConsistency: 0.76,
            rmssd: 40,
            rmssdNorm: 36,
            dailySteps: 7400,
            weeklyZone1to3Minutes: 190,
            weeklyZone4to5Minutes: 50,
            weeklyStrengthMinutes: 45,
            leanBodyMassPct: 76.0
        )
        return HealthspanView(recent30d: recent, baseline180d: baseline)
    }
}

#if DEBUG
#Preview("Healthspan") {
    HealthspanView.sample
        .preferredColorScheme(.dark)
}
#endif
