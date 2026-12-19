import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics
import WhoopStore

// LiftProgressionView.swift — standalone Strength Progression & Muscular Load dashboard.
//
// Phase 2 (Strength Trainer Parity): displays Muscular vs Cardio Strain split, 1M/6M/All-Time
// tonnage & estimated 1RM trends, top personal records (PRs), and weekly per-muscle set
// distribution against `LiftMetrics.ReferenceDose`.
//
// Deliberately self-contained (pure SwiftUI + `StrandDesign` + `StrandAnalytics` + `WhoopStore`)
// so it can be rendered directly in a standalone SwiftUI preview or QA harness with no database,
// BLE stack, or app-root environment object.

public struct LiftProgressionView: View {

    // MARK: - View Models

    public enum TimeRange: String, CaseIterable, Identifiable, Sendable {
        case oneMonth = "1M"
        case sixMonths = "6M"
        case allTime = "All"

        public var id: String { rawValue }
    }

    public enum TrendMetric: String, CaseIterable, Identifiable, Sendable {
        case estimated1RM = "Est. 1RM"
        case tonnage = "Tonnage"

        public var id: String { rawValue }
    }

    public struct TrendPoint: Identifiable, Equatable, Sendable {
        public let id: String
        public let label: String
        public let tonnageKg: Double
        public let estimated1RMKg: Double

        public init(id: String, label: String, tonnageKg: Double, estimated1RMKg: Double) {
            self.id = id
            self.label = label
            self.tonnageKg = tonnageKg
            self.estimated1RMKg = estimated1RMKg
        }
    }

    public struct PersonalRecordItem: Identifiable, Equatable, Sendable {
        public let id: String
        public let exercise: String
        public let muscle: LiftMuscle
        public let weightKg: Double
        public let reps: Int
        public let estimated1RMKg: Double
        public let dateLabel: String

        public init(
            id: String,
            exercise: String,
            muscle: LiftMuscle,
            weightKg: Double,
            reps: Int,
            estimated1RMKg: Double,
            dateLabel: String
        ) {
            self.id = id
            self.exercise = exercise
            self.muscle = muscle
            self.weightKg = weightKg
            self.reps = reps
            self.estimated1RMKg = estimated1RMKg
            self.dateLabel = dateLabel
        }
    }

    public struct MuscleVolumeItem: Identifiable, Equatable, Sendable {
        public let id: String
        public let muscle: LiftMuscle
        public let directSets: Int
        public let indirectSets: Int

        public var fractionalSets: Double {
            Double(directSets) * LiftMuscle.directSetCredit +
            Double(indirectSets) * LiftMuscle.indirectSetCredit
        }

        public init(muscle: LiftMuscle, directSets: Int, indirectSets: Int) {
            self.id = muscle.rawValue
            self.muscle = muscle
            self.directSets = directSets
            self.indirectSets = indirectSets
        }
    }

    public struct Model: Equatable, Sendable {
        public let title: String
        public let subtitle: String
        public let trendExerciseName: String
        public let sessionCount: Int
        public let strainBlend: MuscularLoadScorer.BlendedStrainResult
        public let trendsByRange: [TimeRange: [TrendPoint]]
        public let personalRecords: [PersonalRecordItem]
        public let weeklyMuscleVolume: [MuscleVolumeItem]

        public init(
            title: String = "Strength Progression",
            subtitle: String = "Muscular load, estimated 1RM & weekly volume",
            trendExerciseName: String,
            sessionCount: Int,
            strainBlend: MuscularLoadScorer.BlendedStrainResult,
            trendsByRange: [TimeRange: [TrendPoint]],
            personalRecords: [PersonalRecordItem],
            weeklyMuscleVolume: [MuscleVolumeItem]
        ) {
            self.title = title
            self.subtitle = subtitle
            self.trendExerciseName = trendExerciseName
            self.sessionCount = sessionCount
            self.strainBlend = strainBlend
            self.trendsByRange = trendsByRange
            self.personalRecords = personalRecords
            self.weeklyMuscleVolume = weeklyMuscleVolume
        }

        // MARK: - Sample Factory

        public static let sample: Model = {
        let blend = MuscularLoadScorer.blendedStrain(cardioEffort: 38.0, muscularEffort: 61.5)
        let oneMonth: [TrendPoint] = [
            .init(id: "1m-1", label: "Wk 1", tonnageKg: 8400, estimated1RMKg: 132.5),
            .init(id: "1m-2", label: "Wk 2", tonnageKg: 9120, estimated1RMKg: 135.0),
            .init(id: "1m-3", label: "Wk 3", tonnageKg: 9650, estimated1RMKg: 136.5),
            .init(id: "1m-4", label: "Wk 4", tonnageKg: 10240, estimated1RMKg: 140.0),
        ]
        let sixMonths: [TrendPoint] = [
            .init(id: "6m-1", label: "Jul", tonnageKg: 26400, estimated1RMKg: 118.0),
            .init(id: "6m-2", label: "Aug", tonnageKg: 29800, estimated1RMKg: 122.5),
            .init(id: "6m-3", label: "Sep", tonnageKg: 31500, estimated1RMKg: 127.0),
            .init(id: "6m-4", label: "Oct", tonnageKg: 34200, estimated1RMKg: 131.0),
            .init(id: "6m-5", label: "Nov", tonnageKg: 36800, estimated1RMKg: 135.5),
            .init(id: "6m-6", label: "Dec", tonnageKg: 39400, estimated1RMKg: 140.0),
        ]
        let allTime: [TrendPoint] = [
            .init(id: "all-1", label: "Q1 '25", tonnageKg: 82000, estimated1RMKg: 105.0),
            .init(id: "all-2", label: "Q2 '25", tonnageKg: 94500, estimated1RMKg: 112.5),
            .init(id: "all-3", label: "Q3 '25", tonnageKg: 104200, estimated1RMKg: 121.0),
            .init(id: "all-4", label: "Q4 '25", tonnageKg: 112800, estimated1RMKg: 127.5),
            .init(id: "all-5", label: "Q1 '26", tonnageKg: 121400, estimated1RMKg: 132.0),
            .init(id: "all-6", label: "Q2 '26", tonnageKg: 129800, estimated1RMKg: 136.5),
            .init(id: "all-7", label: "Now", tonnageKg: 136500, estimated1RMKg: 140.0),
        ]
        let prs: [PersonalRecordItem] = [
            .init(
                id: "pr-squat",
                exercise: "Barbell Back Squat",
                muscle: .quads,
                weightKg: 120,
                reps: 5,
                estimated1RMKg: MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 120, reps: 5) ?? 140,
                dateLabel: "Dec 14"
            ),
            .init(
                id: "pr-bench",
                exercise: "Barbell Bench Press",
                muscle: .chest,
                weightKg: 92.5,
                reps: 5,
                estimated1RMKg: MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 92.5, reps: 5) ?? 107.9,
                dateLabel: "Dec 11"
            ),
            .init(
                id: "pr-dl",
                exercise: "Conventional Deadlift",
                muscle: .glutes,
                weightKg: 155,
                reps: 3,
                estimated1RMKg: MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 155, reps: 3) ?? 170.5,
                dateLabel: "Dec 8"
            ),
            .init(
                id: "pr-ohp",
                exercise: "Barbell Overhead Press",
                muscle: .frontDelts,
                weightKg: 60,
                reps: 6,
                estimated1RMKg: MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 60, reps: 6) ?? 72,
                dateLabel: "Dec 4"
            ),
        ]
        let volume: [MuscleVolumeItem] = [
            .init(muscle: .chest, directSets: 10, indirectSets: 2),
            .init(muscle: .quads, directSets: 9, indirectSets: 2),
            .init(muscle: .lats, directSets: 8, indirectSets: 4),
            .init(muscle: .glutes, directSets: 6, indirectSets: 6),
            .init(muscle: .hamstrings, directSets: 6, indirectSets: 4),
            .init(muscle: .triceps, directSets: 4, indirectSets: 6),
            .init(muscle: .biceps, directSets: 4, indirectSets: 5),
            .init(muscle: .sideDelts, directSets: 6, indirectSets: 0),
        ]
        return Model(
            trendExerciseName: "Barbell Back Squat",
            sessionCount: 42,
            strainBlend: blend,
            trendsByRange: [
                .oneMonth: oneMonth,
                .sixMonths: sixMonths,
                .allTime: allTime,
            ],
            personalRecords: prs,
            weeklyMuscleVolume: volume
        )
        }()
    }

    public static var sample: LiftProgressionView {
        LiftProgressionView(model: .sample)
    }

    // MARK: - State

    public let model: Model
    @State private var selectedRange: TimeRange = .sixMonths
    @State private var selectedMetric: TrendMetric = .estimated1RM

    public init(model: Model = .sample) {
        self.model = model
    }

    // MARK: - Body

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                headerSection
                strainSplitCard
                progressionChartCard
                personalRecordsCard
                muscleDistributionCard
            }
            .padding(NoopMetrics.screenPadding)
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.title)
                        .font(StrandFont.title1)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(model.subtitle)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                Spacer(minLength: 8)
                Text("\(model.sessionCount) sessions")
                    .font(StrandFont.captionNumber)
                    .foregroundStyle(StrandPalette.effortColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(StrandPalette.effortColor.opacity(0.14), in: Capsule())
            }

            segmentedPillBar(
                items: TimeRange.allCases,
                selected: $selectedRange,
                label: \.rawValue
            )
        }
    }

    // MARK: - Muscular vs Cardio Strain Card

    private var strainSplitCard: some View {
        let blend = model.strainBlend
        let cardioPct = Int((blend.cardioShare * 100).rounded())
        let muscularPct = Int((blend.muscularShare * 100).rounded())

        return StrandCard(tint: StrandPalette.effortColor) {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack {
                    Text("Muscular vs Cardio Strain").strandOverline()
                    Spacer()
                    Text("BLENDED")
                        .font(StrandFont.overline)
                        .tracking(StrandFont.overlineTracking)
                        .foregroundStyle(StrandPalette.effortColor)
                }

                HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space4) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(String(format: "%.1f", blend.blendedEffort))
                                .font(StrandFont.number(36, weight: .bold))
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("/ 100")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                        Text("Effort scale")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(String(format: "%.1f", blend.whoopBlendedStrain))
                                .font(StrandFont.number(24, weight: .semibold))
                                .foregroundStyle(StrandPalette.effortBright)
                            Text("/ 21")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                        Text("WHOOP-equiv.")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                }

                GeometryReader { geo in
                    let totalWidth = max(0, geo.size.width)
                    let mWidth = totalWidth * max(0, min(1, blend.muscularShare))
                    let cWidth = totalWidth * max(0, min(1, blend.cardioShare))

                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [StrandPalette.effortDeep, StrandPalette.effortBright],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, mWidth))
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(StrandPalette.metricRose.opacity(0.85))
                            .frame(width: max(0, cWidth))
                    }
                }
                .frame(height: 12)
                .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                HStack {
                    legendDot(color: StrandPalette.effortColor, label: "Muscular", value: "\(Int(blend.muscularEffort.rounded())) · \(muscularPct)%")
                    Spacer()
                    legendDot(color: StrandPalette.metricRose, label: "Cardio", value: "\(Int(blend.cardioEffort.rounded())) · \(cardioPct)%")
                }

                Text("Combined in TRIMP load space so heavy low-HR strength work counts without double-counting cardio.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    private func segmentedPillBar<T: Identifiable & Hashable>(
        items: [T],
        selected: Binding<T>,
        label: KeyPath<T, String>
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = selected.wrappedValue == item
                Button {
                    withAnimation(StrandMotion.interactive) {
                        selected.wrappedValue = item
                    }
                } label: {
                    Text(item[keyPath: label])
                        .font(StrandFont.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? StrandPalette.effortColor : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func legendDot(color: Color, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textSecondary)
            Text(value)
                .font(StrandFont.captionNumber)
                .foregroundStyle(StrandPalette.textPrimary)
        }
    }

    // MARK: - Tonnage & Est. 1RM Trend Card

    private var progressionChartCard: some View {
        let points = model.trendsByRange[selectedRange] ?? []
        let values = points.map { selectedMetric == .estimated1RM ? $0.estimated1RMKg : $0.tonnageKg }
        let deltaPct: Double? = {
            guard let first = values.first, let last = values.last, first > 0 else { return nil }
            return ((last - first) / first) * 100.0
        }()
        let latest = values.last

        return StrandCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(selectedMetric.rawValue) Trend").strandOverline()
                        Text(model.trendExerciseName)
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    Spacer()
                    if let deltaPct {
                        let positive = deltaPct >= 0
                        Text(String(format: "%@%.1f%%", positive ? "+" : "", deltaPct))
                            .font(StrandFont.captionNumber)
                            .foregroundStyle(positive ? StrandPalette.statusPositive : StrandPalette.statusWarning)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((positive ? StrandPalette.statusPositive : StrandPalette.statusWarning).opacity(0.14), in: Capsule())
                    }
                }

                segmentedPillBar(
                    items: TrendMetric.allCases,
                    selected: $selectedMetric,
                    label: \.rawValue
                )

                if let latest {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatKg(latest))
                            .font(StrandFont.number(28, weight: .bold))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("kg")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                        Spacer()
                        Text(selectedRange == .oneMonth ? "Past 4 weeks" : (selectedRange == .sixMonths ? "Past 6 months" : "All time"))
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                }

                Chart(points) { point in
                    let y = selectedMetric == .estimated1RM ? point.estimated1RMKg : point.tonnageKg
                    AreaMark(
                        x: .value("Period", point.label),
                        y: .value(selectedMetric.rawValue, y)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [StrandPalette.effortColor.opacity(0.32), StrandPalette.effortColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Period", point.label),
                        y: .value(selectedMetric.rawValue, y)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .foregroundStyle(StrandPalette.effortBright)
                    PointMark(
                        x: .value("Period", point.label),
                        y: .value(selectedMetric.rawValue, y)
                    )
                    .symbolSize(34)
                    .foregroundStyle(StrandPalette.tipCore)
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(StrandPalette.hairline)
                        AxisValueLabel()
                            .font(StrandFont.captionNumber)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                }
                .frame(height: 180)
            }
        }
    }

    // MARK: - Top Personal Records Card

    private var personalRecordsCard: some View {
        StrandCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack {
                    Text("Top Personal Records").strandOverline()
                    Spacer()
                    Text("EPLEY EST. 1RM")
                        .font(StrandFont.overline)
                        .tracking(StrandFont.overlineTracking)
                        .foregroundStyle(StrandPalette.textTertiary)
                }

                ForEach(Array(model.personalRecords.enumerated()), id: \.element.id) { index, pr in
                    HStack(spacing: NoopMetrics.space3) {
                        ZStack {
                            Circle()
                                .fill(StrandPalette.effortColor.opacity(0.14))
                                .frame(width: 34, height: 34)
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(StrandPalette.effortBright)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(pr.exercise)
                                .font(StrandFont.body)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("\(muscleLabel(pr.muscle)) · \(formatKg(pr.weightKg)) kg × \(pr.reps) · \(pr.dateLabel)")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }

                        Spacer(minLength: 8)

                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(formatKg(pr.estimated1RMKg)) kg")
                                .font(StrandFont.bodyNumber)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("est. 1RM")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                    }

                    if index < model.personalRecords.count - 1 {
                        Divider().overlay(StrandPalette.hairline)
                    }
                }
            }
        }
    }

    // MARK: - Weekly Muscle Distribution Card

    private var muscleDistributionCard: some View {
        let sorted = model.weeklyMuscleVolume.sorted { $0.fractionalSets > $1.fractionalSets }
        let maxSets = max(sorted.first?.fractionalSets ?? 1.0, LiftMetrics.ReferenceDose.hypertrophyMinimumSetsPerWeek * 2.5)
        let minHypertrophy = LiftMetrics.ReferenceDose.hypertrophyMinimumSetsPerWeek

        return StrandCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack {
                    Text("Weekly Sets by Muscle").strandOverline()
                    Spacer()
                    Text("Min ref: \(Int(minHypertrophy)) sets")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }

                ForEach(sorted) { item in
                    let fraction = min(1.0, item.fractionalSets / maxSets)
                    let refFraction = min(1.0, minHypertrophy / maxSets)
                    let meetsRef = item.fractionalSets >= minHypertrophy

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(muscleLabel(item.muscle))
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Spacer()
                            Text(String(format: "%.1f", item.fractionalSets))
                                .font(StrandFont.captionNumber)
                                .foregroundStyle(meetsRef ? StrandPalette.statusPositive : StrandPalette.textPrimary)
                            Text("(\(item.directSets)d · \(item.indirectSets)i)")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }

                        GeometryReader { geo in
                            let w = max(0, geo.size.width)
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(StrandPalette.surfaceInset)
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(meetsRef ? StrandPalette.effortColor : StrandPalette.restColor)
                                    .frame(width: max(4, w * fraction))
                                Rectangle()
                                    .fill(StrandPalette.textTertiary.opacity(0.65))
                                    .frame(width: 1.5)
                                    .offset(x: w * refFraction)
                            }
                        }
                        .frame(height: 8)
                    }
                }

                Text("Fractional set counting: 1.0 direct + 0.5 indirect per working set.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    // MARK: - Formatting Helpers

    private func formatKg(_ value: Double) -> String {
        if value >= 1000 {
            return String(format: "%.0f", value)
        }
        return value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", value)
            : String(format: "%.1f", value)
    }

    private func muscleLabel(_ muscle: LiftMuscle) -> String {
        switch muscle {
        case .chest: return "Chest"
        case .frontDelts: return "Front Delts"
        case .sideDelts: return "Side Delts"
        case .rearDelts: return "Rear Delts"
        case .triceps: return "Triceps"
        case .lats: return "Lats"
        case .upperBack: return "Upper Back"
        case .traps: return "Traps"
        case .biceps: return "Biceps"
        case .forearms: return "Forearms"
        case .quads: return "Quads"
        case .hamstrings: return "Hamstrings"
        case .glutes: return "Glutes"
        case .adductors: return "Adductors"
        case .abductors: return "Abductors"
        case .calves: return "Calves"
        case .abs: return "Abs"
        case .obliques: return "Obliques"
        case .lowerBack: return "Lower Back"
        case .neck: return "Neck"
        }
    }
}

#if DEBUG
#Preview("LiftProgressionView · Dark") {
    LiftProgressionView(model: .sample)
        .frame(width: 420, height: 920)
        .preferredColorScheme(.dark)
}

#Preview("LiftProgressionView · Light") {
    LiftProgressionView(model: .sample)
        .frame(width: 420, height: 920)
        .preferredColorScheme(.light)
}
#endif
