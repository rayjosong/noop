import SwiftUI
import StrandDesign
import StrandAnalytics

/// Self-contained Sleep Planner & Dynamic Smart Wake card.
///
/// Dependencies are intentionally limited to SwiftUI + `StrandDesign` + `StrandAnalytics`
/// so the card can render cleanly inside standalone previews and QA harnesses.
struct SleepPlannerCard: View {
    /// Selectable smart-wake presets surfaced in the card UI.
    enum SmartWakeOption: String, CaseIterable, Identifiable, Sendable {
        case exactTime
        case sleepGoalMet
        case lightSleepWindow
        case inTheGreen

        var id: String { rawValue }

        var title: String {
            switch self {
            case .exactTime:        return "Exact Time"
            case .sleepGoalMet:     return "Sleep Goal"
            case .lightSleepWindow: return "Light Sleep"
            case .inTheGreen:       return "In the Green"
            }
        }

        var shortLabel: String {
            switch self {
            case .exactTime:        return "Exact"
            case .sleepGoalMet:     return "Goal Met"
            case .lightSleepWindow: return "Light"
            case .inTheGreen:       return "Green"
            }
        }

        var systemImage: String {
            switch self {
            case .exactTime:        return "alarm.fill"
            case .sleepGoalMet:     return "bed.double.fill"
            case .lightSleepWindow: return "moon.stars.fill"
            case .inTheGreen:       return "waveform.path.ecg"
            }
        }

        func detail(wakeMin: Int, targetSleepMinutes: Double, windowMinutes: Int) -> String {
            let earliest = SleepPlannerEngine.wrapMinuteOfDay(wakeMin - windowMinutes)
            let window = "\(SleepPlannerEngine.formatClock(earliest))–\(SleepPlannerEngine.formatClock(wakeMin))"
            switch self {
            case .exactTime:
                return "Buzzes on your wrist at exactly \(SleepPlannerEngine.formatClock(wakeMin))."
            case .sleepGoalMet:
                return "Wakes you inside \(window) once you hit \(SleepPlannerEngine.formatDuration(targetSleepMinutes)) asleep."
            case .lightSleepWindow:
                return "Wakes you during light sleep inside \(window), with \(SleepPlannerEngine.formatClock(wakeMin)) as your hard stop."
            case .inTheGreen:
                return "Wakes you inside \(window) once overnight recovery reaches \(Int(SleepPlannerEngine.defaultGreenRecoveryThreshold))%."
            }
        }

        func smartWakeMode(wakeMin: Int, windowMinutes: Int) -> SmartWakeMode {
            let earliest = SleepPlannerEngine.wrapMinuteOfDay(wakeMin - windowMinutes)
            switch self {
            case .exactTime:
                return .exactTime
            case .sleepGoalMet:
                return .sleepGoalMet(earliestMin: earliest, latestMin: wakeMin)
            case .lightSleepWindow:
                return .lightSleepWindow(windowMinutes: windowMinutes, latestMin: wakeMin)
            case .inTheGreen:
                return .inTheGreen(
                    targetRecovery: SleepPlannerEngine.defaultGreenRecoveryThreshold,
                    earliestMin: earliest,
                    latestMin: wakeMin
                )
            }
        }
    }

    let wakeMinuteOfDay: Int
    let baselineNeedMinutes: Double
    let dayEffort: Double
    let sleepDebtMin: Double
    let napMinutes: Double
    let sleepLatencyMinutes: Double
    let sleepEfficiency: Double
    let wakeWindowMinutes: Int

    @State private var selectedGoal: SleepGoalMode
    @State private var selectedWakeOption: SmartWakeOption

    init(
        wakeMinuteOfDay: Int = 7 * 60,
        baselineNeedMinutes: Double = SleepPlannerEngine.defaultBaselineNeedMin,
        dayEffort: Double = 64.0,
        sleepDebtMin: Double = 42.0,
        napMinutes: Double = 20.0,
        sleepLatencyMinutes: Double = SleepPlannerEngine.defaultSleepLatencyMin,
        sleepEfficiency: Double = SleepPlannerEngine.defaultSleepEfficiency,
        wakeWindowMinutes: Int = 30,
        initialGoal: SleepGoalMode = .peak,
        initialWakeOption: SmartWakeOption = .sleepGoalMet
    ) {
        self.wakeMinuteOfDay = wakeMinuteOfDay
        self.baselineNeedMinutes = baselineNeedMinutes
        self.dayEffort = dayEffort
        self.sleepDebtMin = sleepDebtMin
        self.napMinutes = napMinutes
        self.sleepLatencyMinutes = sleepLatencyMinutes
        self.sleepEfficiency = sleepEfficiency
        self.wakeWindowMinutes = wakeWindowMinutes
        _selectedGoal = State(initialValue: initialGoal)
        _selectedWakeOption = State(initialValue: initialWakeOption)
    }

    /// Realistic static sample instance for previews and standalone QA harnesses.
    static let sample = SleepPlannerCard(
        wakeMinuteOfDay: 7 * 60,
        baselineNeedMinutes: 480,
        dayEffort: 68,
        sleepDebtMin: 46,
        napMinutes: 22,
        sleepLatencyMinutes: 15,
        sleepEfficiency: 0.94,
        wakeWindowMinutes: 30,
        initialGoal: .peak,
        initialWakeOption: .sleepGoalMet
    )

    private var plan: SleepPlan {
        SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: wakeMinuteOfDay,
            goalMode: selectedGoal,
            baselineNeedMinutes: baselineNeedMinutes,
            dayEffort: dayEffort,
            sleepDebtMin: sleepDebtMin,
            napMinutes: napMinutes,
            sleepLatencyMinutes: sleepLatencyMinutes,
            sleepEfficiency: sleepEfficiency
        )
    }

    var body: some View {
        let currentPlan = plan
        StrandCard(padding: 20, tint: StrandPalette.restColor) {
            VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                header
                goalModePicker
                heroSchedule(currentPlan)
                Divider().overlay(StrandPalette.hairline)
                needBreakdown(currentPlan)
                Divider().overlay(StrandPalette.hairline)
                smartWakeSelector(currentPlan)
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sleep planner").strandOverline()
                Text("Tonight's target")
                    .font(StrandFont.title2)
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            Spacer(minLength: NoopMetrics.space2)
            Text("\(selectedGoal.label) · \(selectedGoal.percentInt)%")
                .font(StrandFont.captionNumber)
                .foregroundStyle(StrandPalette.restLine)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(StrandPalette.restLine.opacity(0.14), in: Capsule())
        }
    }

    private var goalModePicker: some View {
        HStack(spacing: 6) {
            ForEach(SleepGoalMode.allCases, id: \.self) { mode in
                let active = mode == selectedGoal
                Button {
                    withAnimation(StrandMotion.interactive) {
                        selectedGoal = mode
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text(mode.label)
                            .font(StrandFont.subhead.weight(active ? .semibold : .regular))
                        Text("\(mode.percentInt)%")
                            .font(StrandFont.captionNumber)
                            .opacity(active ? 0.95 : 0.72)
                    }
                    .foregroundStyle(active ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        active ? StrandPalette.restLine : StrandPalette.surfaceInset,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(mode.label) \(mode.percentInt) percent sleep goal")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }

    private func heroSchedule(_ plan: SleepPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                timeColumn(
                    overline: "Bedtime",
                    time: SleepPlannerEngine.formatClock(plan.recommendedBedtimeMin),
                    tint: StrandPalette.restLine
                )
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .accessibilityHidden(true)
                timeColumn(
                    overline: "Wake",
                    time: SleepPlannerEngine.formatClock(plan.recommendedWakeMin),
                    tint: StrandPalette.textPrimary
                )
                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                Label(
                    "Target \(SleepPlannerEngine.formatDuration(plan.targetSleepMinutes)) asleep",
                    systemImage: "moon.zzz.fill"
                )
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textSecondary)

                Text("·")
                    .foregroundStyle(StrandPalette.textTertiary)

                Text("Wind down \(SleepPlannerEngine.formatClock(plan.windDownMin))")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            StrandPalette.surfaceInset.opacity(0.65),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    private func timeColumn(overline: LocalizedStringKey, time: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(overline).strandOverline()
            Text(time)
                .font(StrandFont.number(30, weight: .bold))
                .foregroundStyle(tint)
        }
    }

    private func needBreakdown(_ plan: SleepPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Sleep need breakdown").strandOverline()
                Spacer()
                Text(SleepPlannerEngine.formatDuration(plan.totalNeedMinutes))
                    .font(StrandFont.bodyNumber)
                    .foregroundStyle(StrandPalette.textPrimary)
            }

            VStack(spacing: 6) {
                breakdownRow(
                    label: "Baseline",
                    value: SleepPlannerEngine.formatDuration(plan.baselineNeedMinutes),
                    tint: StrandPalette.restLine
                )
                breakdownRow(
                    label: "Strain (Effort \(Int(min(max(dayEffort, 0), 100).rounded())))",
                    value: "+\(SleepPlannerEngine.formatDuration(plan.strainAdjustmentMinutes))",
                    tint: StrandPalette.effortColor
                )
                breakdownRow(
                    label: "Debt repayment",
                    value: "+\(SleepPlannerEngine.formatDuration(plan.repayableDebtMinutes))",
                    tint: StrandPalette.metricAmber
                )
                breakdownRow(
                    label: "Nap credit",
                    value: "−\(SleepPlannerEngine.formatDuration(plan.napCreditMinutes))",
                    tint: StrandPalette.chargeColor
                )
            }

            needProgressBar(plan)

            Text("Includes ~\(Int(plan.sleepLatencyMinutes.rounded()))m latency at \(Int((plan.sleepEfficiency * 100).rounded()))% efficiency (\(SleepPlannerEngine.formatDuration(plan.timeInBedMinutes)) in bed).")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func breakdownRow(label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(label)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(StrandFont.bodyNumber)
                .foregroundStyle(StrandPalette.textPrimary)
        }
    }

    private func needProgressBar(_ plan: SleepPlan) -> some View {
        let base = max(plan.baselineNeedMinutes, 1.0)
        let gross = max(base + plan.strainAdjustmentMinutes + plan.repayableDebtMinutes, 1.0)
        return GeometryReader { geo in
            let w = geo.size.width
            HStack(spacing: 2) {
                Capsule()
                    .fill(StrandPalette.restLine)
                    .frame(width: max(4, w * CGFloat(base / gross)))
                if plan.strainAdjustmentMinutes > 0 {
                    Capsule()
                        .fill(StrandPalette.effortColor)
                        .frame(width: max(4, w * CGFloat(plan.strainAdjustmentMinutes / gross)))
                }
                if plan.repayableDebtMinutes > 0 {
                    Capsule()
                        .fill(StrandPalette.metricAmber)
                        .frame(width: max(4, w * CGFloat(plan.repayableDebtMinutes / gross)))
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private func smartWakeSelector(_ plan: SleepPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Smart wake").strandOverline()
                Spacer()
                Label(
                    "Hard stop \(SleepPlannerEngine.formatClock(plan.recommendedWakeMin))",
                    systemImage: "shield.fill"
                )
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
            }

            HStack(spacing: 6) {
                ForEach(SmartWakeOption.allCases) { option in
                    let active = option == selectedWakeOption
                    Button {
                        withAnimation(StrandMotion.interactive) {
                            selectedWakeOption = option
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: option.systemImage)
                                .font(.system(size: 12, weight: .semibold))
                            Text(option.shortLabel)
                                .font(StrandFont.caption.weight(active ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(active ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        .background(
                            active ? StrandPalette.accent : StrandPalette.surfaceInset,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.title)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }

            Text(
                selectedWakeOption.detail(
                    wakeMin: plan.recommendedWakeMin,
                    targetSleepMinutes: plan.targetSleepMinutes,
                    windowMinutes: wakeWindowMinutes
                )
            )
            .font(StrandFont.footnote)
            .foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#if DEBUG
#Preview("SleepPlannerCard") {
    ScrollView {
        SleepPlannerCard.sample
            .padding(20)
    }
    .frame(width: 420, height: 640)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}
#endif
