import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

/// Unified Health hub combining NOOP's Health Monitor, Healthspan (Body Age / Pace of Aging),
/// and Stress Monitor under a single top segmented switcher.
struct WhoopHealthHubView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case monitor
        case healthspan
        case stress

        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .monitor:    return "Health Monitor"
            case .healthspan: return "Vitality"
            case .stress:     return "Stress"
            }
        }

        var icon: String {
            switch self {
            case .monitor:    return "heart.text.square"
            case .healthspan: return "hourglass"
            case .stress:     return "bolt.heart"
            }
        }
    }

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore

    @State private var selectedSegment: Segment

    init(initialSegment: Segment = .monitor) {
        _selectedSegment = State(initialValue: initialSegment)
    }

    var body: some View {
        VStack(spacing: 0) {
            segmentedBar
                .padding(.horizontal, NoopMetrics.screenHPadding)
                .padding(.top, NoopMetrics.space2)
                .padding(.bottom, NoopMetrics.space2)
                .background(StrandPalette.surfaceBase)

            Divider()
                .overlay(StrandPalette.hairline)

            Group {
                switch selectedSegment {
                case .monitor:
                    HealthView()
                case .healthspan:
                    HealthspanView(
                        recent30d: healthspanInputs(days: Array(repo.days.suffix(30))),
                        baseline180d: repo.days.count >= 45
                            ? healthspanInputs(days: Array(repo.days.suffix(180)))
                            : nil
                    )
                case .stress:
                    StressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
    }

    private var segmentedBar: some View {
        HStack(spacing: NoopMetrics.space1) {
            ForEach(Segment.allCases) { segment in
                let active = selectedSegment == segment
                Button {
                    withAnimation(StrandMotion.interactive) {
                        selectedSegment = segment
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: segment.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(segment.title)
                            .font(StrandFont.subhead.weight(active ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(active ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 6)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(StrandPalette.surfaceRaised)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(StrandPalette.hairline, lineWidth: NoopMetrics.hairlineWidth)
                                )
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(StrandPalette.surfaceInset)
        )
    }

    /// Build Healthspan inputs using the same aggregation as `IntelligenceEngine` and `VitalitySection`:
    /// medians for RHR / HRV (robust to single-night outliers) and means for sleep hours / steps.
    private func healthspanInputs(days: [DailyMetric]) -> PaceOfAgingEngine.HealthspanInputs {
        let nights = days.compactMap(\.totalSleepMin).map { $0 / 60.0 }.filter { $0 > 0 }
        let hrvs = days.compactMap(\.avgHrv)
        let rhrs = days.compactMap(\.restingHr).map(Double.init)
        let steps = days.compactMap(\.steps).map(Double.init)
        let age = Double(profile.age)

        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }

        // Only pass VO2 max when an expected reference is available so the engine never compares
        // against a missing baseline.
        return PaceOfAgingEngine.HealthspanInputs(
            chronoAge: age,
            restingHR: rhrs.isEmpty ? nil : IntelligenceEngine.medianOf(rhrs),
            vo2max: nil,
            expectedVO2max: nil,
            sleepHours: mean(nights),
            sleepConsistency: VitalityEngine.sleepConsistency(nightlyHours: nights),
            rmssd: hrvs.isEmpty ? nil : IntelligenceEngine.medianOf(hrvs),
            rmssdNorm: VitalityEngine.rmssdNorm(forAge: age),
            dailySteps: mean(steps)
        )
    }
}
