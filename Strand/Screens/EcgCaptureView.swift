import SwiftUI
import Foundation
import StrandDesign
import WhoopProtocol
import StrandAnalytics

// EcgCaptureView.swift — self-contained, NON-DIAGNOSTIC WHOOP MG ECG waveform & experimental SpO2 view.
//
// Strictly depends on: SwiftUI + StrandDesign + WhoopProtocol + StrandAnalytics.
// Draws an uncalibrated waveform on a sample-index axis (no voltage units, no lead/rate claims, no
// clinical verdict, no alarm styling). Tone mirrors `RhythmView.swift`.

public struct EcgCaptureView: View {

    public let sessionState: EcgSessionEngine.State
    public let samples: [Int32]
    public let spo2Summary: Spo2Estimator.NightSummary?
    public let wrist: Whoop5Ecg.WristSelection
    public let onStart: (() -> Void)?
    public let onStop: (() -> Void)?

    public init(
        sessionState: EcgSessionEngine.State,
        samples: [Int32],
        spo2Summary: Spo2Estimator.NightSummary?,
        wrist: Whoop5Ecg.WristSelection = .left,
        onStart: (() -> Void)? = nil,
        onStop: (() -> Void)? = nil
    ) {
        self.sessionState = sessionState
        self.samples = samples
        self.spo2Summary = spo2Summary
        self.wrist = wrist
        self.onStart = onStart
        self.onStop = onStop
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                headerRow
                waveformCard
                spo2Card
                disclaimerCard
            }
            .padding(NoopMetrics.screenPadding)
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
    }

    // MARK: - Header & status pill

    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MG ECG Capture")
                        .font(StrandFont.title1)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text("Uncalibrated 30-second waveform · \(wrist.token.capitalized) wrist")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                Spacer(minLength: 8)
                StatePill(statusLabel, tone: statusTone, showsDot: true, pulsing: isPulsing)
            }

            if case .recording(let pct, let count) = sessionState {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: Double(pct), total: 100.0)
                        .tint(StrandPalette.restBright)
                    Text("\(pct)% · \(count) samples received")
                        .font(StrandFont.captionNumber)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }

    // MARK: - Uncalibrated waveform card

    private var waveformCard: some View {
        StrandCard(padding: 18, tint: StrandPalette.restColor) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("UNCALIBRATED WAVEFORM").strandOverline()
                    Spacer()
                    SourceBadge("Sample Index", tint: StrandPalette.restColor)
                }

                EcgWaveformCanvas(samples: displaySamples)
                    .frame(height: NoopMetrics.chartHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(StrandPalette.hairline, lineWidth: 1)
                    )

                HStack {
                    Text("0")
                    Spacer()
                    Text("\(max(displaySamples.count / 2, 0))")
                    Spacer()
                    Text("\(displaySamples.count) samples")
                }
                .font(StrandFont.mono(11))
                .foregroundStyle(StrandPalette.textTertiary)

                HStack(spacing: NoopMetrics.gap) {
                    Text("Axis: sample index (horizontal) · native uncalibrated counts (vertical). No voltage or rate calibration.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    actionControl
                }

                if case .completed(_, let summary) = sessionState {
                    HStack(spacing: 12) {
                        metricChip("RECORDS", value: "\(summary.r17RecordCount + summary.r16RecordCount)")
                        metricChip("ZEROS KEPT", value: "\(summary.zeroSampleCount)")
                        metricChip("ANOMALIES", value: "\(summary.anomalousRecordCount)")
                        if let q = summary.latestQualityRaw {
                            metricChip("QUALITY RAW", value: "\(q)")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var actionControl: some View {
        if isRunning, let onStop {
            Button("Stop", action: onStop)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(StrandPalette.hairlineStrong, in: Capsule(style: .continuous))
                .buttonStyle(.plain)
        } else if !isRunning, let onStart {
            Button("Capture", action: onStart)
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.restBright)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(StrandPalette.restColor.opacity(0.18), in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(StrandPalette.restColor.opacity(0.36), lineWidth: 1))
                .buttonStyle(.plain)
        }
    }

    private func metricChip(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(StrandFont.overlineScaled(9))
                .tracking(StrandFont.overlineTracking)
                .foregroundStyle(StrandPalette.textTertiary)
            Text(value)
                .font(StrandFont.captionNumber)
                .foregroundStyle(StrandPalette.textSecondary)
        }
    }

    // MARK: - Experimental nightly SpO2 readout card

    private var spo2Card: some View {
        StrandCard(padding: 18, tint: StrandPalette.metricCyan) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("NIGHTLY SPO₂ ESTIMATE").strandOverline()
                    Spacer()
                    SourceBadge("Experimental", tint: StrandPalette.restColor)
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(spo2ValueText)
                        .font(StrandFont.number(36))
                        .foregroundStyle(StrandPalette.textPrimary)
                    if spo2Summary?.medianPct != nil {
                        Text("%")
                            .font(StrandFont.headline)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                    Spacer()
                    Text(spo2QualityText)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                }

                HStack(spacing: NoopMetrics.gap) {
                    StatTile(
                        label: "IQR SPREAD",
                        value: spo2Summary?.iqrPct.map { String(format: "±%.1f%%", $0) } ?? "—",
                        caption: "Q3 − Q1",
                        accent: StrandPalette.restBright
                    )
                    StatTile(
                        label: "VALID WINDOWS",
                        value: spo2Summary.map { "\($0.validWindowCount)" } ?? "0",
                        caption: spo2Summary.map { "\($0.rejectedWindowCount) rejected" } ?? "no data",
                        accent: StrandPalette.metricCyan
                    )
                }

                Text("Computed on-device from optical Red/IR AC/DC ratios (Beer-Lambert curve). Experimental and unvalidated against reference oximetry.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Permanent non-diagnostic disclaimer (matches RhythmView tone)

    private var disclaimerCard: some View {
        StrandCard(padding: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "info.circle")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .accessibilityHidden(true)
                Text("Experimental wellness visualization: not a medical device, not clinically calibrated, and not a diagnosis. This uncalibrated waveform and optical SpO₂ estimate cannot detect or rule out AFib, arrhythmia, hypoxemia, or any heart or respiratory condition. If you feel unwell or are worried, contact a qualified professional; in an emergency, your local emergency service. Everything stays on your device.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Derived display helpers

    private var displaySamples: [Int32] {
        if case .completed(let completedSamples, _) = sessionState, !completedSamples.isEmpty {
            return completedSamples
        }
        return samples
    }

    private var isRunning: Bool {
        switch sessionState {
        case .selectingWrist, .enablingOutputs, .startingGeneration, .settling, .recording, .stopping:
            return true
        case .idle, .completed, .failed:
            return false
        }
    }

    private var isPulsing: Bool {
        switch sessionState {
        case .selectingWrist, .enablingOutputs, .startingGeneration, .settling, .recording:
            return true
        default:
            return false
        }
    }

    private var statusLabel: LocalizedStringKey {
        switch sessionState {
        case .idle:
            return "Ready"
        case .selectingWrist:
            return "Selecting wrist"
        case .enablingOutputs:
            return "Opening stream"
        case .startingGeneration:
            return "Starting"
        case .settling:
            return "Settling"
        case .recording(let pct, _):
            return "Recording \(pct)%"
        case .stopping:
            return "Stopping"
        case .completed:
            return "Captured"
        case .failed(let reason):
            switch reason {
            case .wristRefused: return "Wrist refused"
            case .startRefused: return "Start refused"
            case .startAcknowledgedNoData: return "No data"
            case .outputGateRefused: return "Gate refused"
            case .noOutputGatesEnabled: return "No stream"
            case .deviceReportedInvalid: return "Invalid run"
            case .disconnected: return "Disconnected"
            }
        }
    }

    /// Calm status tones — never alarming red for waveform content.
    private var statusTone: StrandTone {
        switch sessionState {
        case .idle:
            return .neutral
        case .selectingWrist, .enablingOutputs, .startingGeneration, .settling, .stopping:
            return .accent
        case .recording:
            return .positive
        case .completed:
            return .positive
        case .failed:
            return .warning
        }
    }

    private var spo2ValueText: String {
        guard let median = spo2Summary?.medianPct else { return "—" }
        return String(format: "%.1f", median)
    }

    private var spo2QualityText: String {
        guard let q = spo2Summary?.quality else { return "No windows" }
        switch q {
        case .experimentalGood: return "Consistent (exp.)"
        case .experimentalModerate: return "Moderate (exp.)"
        case .experimentalLowConsistency: return "Variable (exp.)"
        case .experimentalInsufficientData: return "Insufficient"
        }
    }

    // MARK: - Realistic static sample factory

    /// Static synthetic fixture for previews and standalone SwiftUI QA harnesses.
    public static var sample: EcgCaptureView {
        // 30 s @ nominal 100 samples/s = 3,000 synthetic P-QRS-T morphology counts (NOT real patient data).
        let total = 3_000
        let period = 92.0 // ~65 beats per 6000 indices
        let syntheticSamples: [Int32] = (0..<total).map { i in
            if i < 60 { return 0 } // illustrate front-end settling zeros
            let t = Double(i).truncatingRemainder(dividingBy: period) / period
            let pWave = 85.0 * exp(-pow((t - 0.16) / 0.032, 2))
            let qWave = -110.0 * exp(-pow((t - 0.285) / 0.011, 2))
            let rPeak = 920.0 * exp(-pow((t - 0.31) / 0.012, 2))
            let sWave = -240.0 * exp(-pow((t - 0.338) / 0.013, 2))
            let tWave = 195.0 * exp(-pow((t - 0.56) / 0.055, 2))
            let drift = 14.0 * sin(Double(i) * 0.018)
            return Int32((pWave + qWave + rPeak + sWave + tWave + drift).rounded())
        }

        let summary = EcgSessionEngine.StatusSummary(
            latestQualityRaw: 3,
            latestFlagsRaw: 0x0C,
            latestClassifierResultRaw: 0,
            latestClassifierStateRaw: 2,
            latestProgressRaw: 100,
            latestUnreadableMaskRaw: 0,
            latestPresence: true,
            latestAverageHR: 65,
            latestLiveHR: 65,
            latestVariabilityRaw: 640,
            startAcknowledged: true,
            waveformReceived: true,
            r17RecordCount: 30,
            r16RecordCount: 0,
            totalSampleCount: total,
            zeroSampleCount: 60,
            anomalousRecordCount: 0,
            anomalies: [],
            blockedRepeatedStartCount: 0,
            requiresCompanionReconciliation: true
        )

        // Build synthetic PPG windows for the experimental SpO2 card
        let ratios: [Double] = [
            Spo2Estimator.ratioForTargetSpo2(97.2) ?? 0.54,
            Spo2Estimator.ratioForTargetSpo2(97.6) ?? 0.52,
            Spo2Estimator.ratioForTargetSpo2(96.9) ?? 0.55,
            Spo2Estimator.ratioForTargetSpo2(97.4) ?? 0.53,
        ]
        var ppg = [Spo2Estimator.Sample]()
        for (w, r) in ratios.enumerated() {
            let irPi = 0.018
            let redPi = r * irPi
            for j in 0..<128 {
                let phase = 2.0 * Double.pi * 4.0 * Double(j) / 128.0
                let wave = sin(phase)
                ppg.append(Spo2Estimator.Sample(
                    ts: Double(w * 128 + j) * 0.04,
                    red: 40_000.0 * (1.0 + redPi * wave),
                    ir: 80_000.0 * (1.0 + irPi * wave),
                    motionMagnitude: 0.02
                ))
            }
        }
        let spo2 = Spo2Estimator.estimateNight(
            samples: ppg,
            config: .init(windowSize: 128, windowStride: 128, minValidWindowsForNight: 3)
        )

        return EcgCaptureView(
            sessionState: .completed(samples: syntheticSamples, statusSummary: summary),
            samples: syntheticSamples,
            spo2Summary: spo2,
            wrist: .left
        )
    }
}

// MARK: - Uncalibrated Canvas plotter

private struct EcgWaveformCanvas: View {
    let samples: [Int32]

    var body: some View {
        Canvas { ctx, size in
            // Calm dark-navy backing inside the card
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(StrandPalette.surfaceBase.opacity(0.65))
            )

            // Subtle reference grid (no mm/s clinical grid claims)
            let cols = 10
            let rows = 6
            var grid = Path()
            for c in 1..<cols {
                let x = size.width * CGFloat(c) / CGFloat(cols)
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            for r in 1..<rows {
                let y = size.height * CGFloat(r) / CGFloat(rows)
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            ctx.stroke(grid, with: .color(StrandPalette.hairline.opacity(0.75)), lineWidth: 0.75)

            // Center baseline
            let midY = size.height * 0.5
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: midY))
            baseline.addLine(to: CGPoint(x: size.width, y: midY))
            ctx.stroke(baseline, with: .color(StrandPalette.hairlineStrong), lineWidth: 1.0)

            guard samples.count >= 2 else { return }

            // Auto-scale symmetrically around zero so native uncalibrated counts fit cleanly
            let maxAbs = max(Double(samples.map { abs(Int64($0)) }.max() ?? 1), 1.0)
            let insetY: CGFloat = 16
            let usableHeight = max(size.height - insetY * 2, 1)

            // Downsample gracefully when there are more samples than horizontal pixels
            let strideStep = max(1, samples.count / max(Int(size.width * 2), 1))
            var path = Path()
            var first = true
            var idx = 0
            while idx < samples.count {
                let x = size.width * CGFloat(idx) / CGFloat(samples.count - 1)
                let norm = Double(samples[idx]) / maxAbs
                let y = midY - CGFloat(norm) * (usableHeight * 0.5)
                if first {
                    path.move(to: CGPoint(x: x, y: y))
                    first = false
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                idx += strideStep
            }
            if let last = samples.last, idx - strideStep != samples.count - 1 {
                let norm = Double(last) / maxAbs
                let y = midY - CGFloat(norm) * (usableHeight * 0.5)
                path.addLine(to: CGPoint(x: size.width, y: y))
            }

            ctx.stroke(
                path,
                with: .color(StrandPalette.restBright),
                style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
            )
        }
        .accessibilityLabel("Uncalibrated ECG waveform with \(samples.count) samples")
    }
}

#if DEBUG
#Preview("ECG Capture — sample") {
    EcgCaptureView.sample
        .preferredColorScheme(.dark)
}
#endif
