import Foundation

// EcgSessionEngine.swift — pure, Sendable serialized session state machine for WHOOP MG ECG ("Labrador").
//
// Implements the wire contract specified in `docs/PROTOCOL_ECG.md`:
//   1. Select wrist (`123` / 0x7B): `01 01` right, `01 02` left.
//   2. Enable explicit live output gates:
//        - `139` (0x8B) filtered live R17: `01 01` on, `01 00` off
//        - `126` (0x7E) raw live R16:      `01 01` on, `01 00` off
//   3. Request generation (`124` / 0x7C): `01 02` start, `01 01` stop.
//   4. Treat start ACK strictly as initialization acceptance (`settling`), NEVER as waveform reception.
//      Only validated revision-specific records advance the session into `recording`.
//   5. Guard against repeated `124 = 02` starts while a session is active or awaiting teardown (a second
//      start can drop the strap's companion optical/IMU shutdown record).
//   6. Validate declared count bounds (<= 100 for R17, <= 500 for R16, <= 11 lead-off slots for R16).
//      Quarantine anomalous records without silently truncating.
//   7. Preserve counted zero samples (early settling zeros and later zero runs remain verbatim).
//   8. Produce clean teardown commands: stop generation (`124 = 01 01`) and disable only the output
//      gates enabled by this session.
//
// Non-diagnostic contract: preserves raw numeric status/classifier bytes without inferring any medical
// label, voltage calibration, or fixed sample rate.

public struct EcgSessionEngine: Equatable, Sendable {

    // MARK: - Protocol constants not yet defined on `Whoop5Ecg`

    /// TOGGLE_LABRADOR_RAW_LIVE (126 / 0x7E) — independently gates raw live output.
    public static let toggleRealtimeRawEcgCmd: UInt8 = 126

    // MARK: - Wire command value

    /// One outbound ECG control command with its exact `[revision, arg]` payload.
    public struct Command: Equatable, Sendable {
        public let cmd: UInt8
        public let arg: UInt8

        public init(cmd: UInt8, arg: UInt8) {
            self.cmd = cmd
            self.arg = arg
        }

        /// Exact wire payload: `[0x01, arg]` (revision 01 required by all ECG commands).
        public var payload: [UInt8] {
            [Whoop5Ecg.commandRevision, arg]
        }

        /// Complete puffin-framed bytes for the 5/MG command characteristic.
        public func frame(seq: UInt8) -> [UInt8] {
            Whoop5Ecg.commandFrame(cmd: cmd, arg: arg, seq: seq)
        }

        public static func selectWrist(_ wrist: Whoop5Ecg.WristSelection) -> Command {
            Command(cmd: Whoop5Ecg.selectWristCmd, arg: wrist.rawValue)
        }

        public static func setFilteredLive(on: Bool) -> Command {
            Command(cmd: Whoop5Ecg.toggleRealtimeFilteredEcgCmd, arg: on ? 1 : 0)
        }

        public static func setRawLive(on: Bool) -> Command {
            Command(cmd: EcgSessionEngine.toggleRealtimeRawEcgCmd, arg: on ? 1 : 0)
        }

        public static func setGeneration(_ signal: Whoop5Ecg.ControlSignal) -> Command {
            Command(cmd: Whoop5Ecg.mainControlEcgDataGenerationCmd, arg: signal.rawValue)
        }
    }

    // MARK: - Configuration

    public struct Config: Equatable, Sendable {
        public let wrist: Whoop5Ecg.WristSelection
        public let enableFilteredLive: Bool
        public let enableRawLive: Bool
        /// Nominal sample-count target used only for fallback progress calculation when the strap
        /// progress byte is zero/unavailable. Does NOT assert a calibrated sample rate.
        public let targetSampleCount: Int

        public init(
            wrist: Whoop5Ecg.WristSelection,
            enableFilteredLive: Bool = true,
            enableRawLive: Bool = false,
            targetSampleCount: Int = 3_000
        ) {
            self.wrist = wrist
            self.enableFilteredLive = enableFilteredLive
            self.enableRawLive = enableRawLive
            self.targetSampleCount = max(targetSampleCount, 1)
        }
    }

    // MARK: - Anomalies & failures

    public enum Anomaly: Equatable, Sendable {
        case r17SampleCountOverCapacity(declared: Int)
        case r17SampleArrayMismatch(declared: Int, actual: Int)
        case r16SampleCountOverCapacity(declared: Int)
        case r16SampleArrayMismatch(declared: Int, actual: Int)
        case r16LeadsOffCountOverCapacity(declared: Int)
        case invalidFrameCrc
        case unexpectedRecordLayout
    }

    public enum FailureReason: Equatable, Sendable {
        case noOutputGatesEnabled
        case wristRefused
        case outputGateRefused(cmd: UInt8)
        case startRefused
        case startAcknowledgedNoData
        case deviceReportedInvalid(progressRaw: UInt8)
        case disconnected
    }

    // MARK: - Raw-preserving status summary

    /// Non-diagnostic summary retaining raw protocol bytes alongside reception counts.
    public struct StatusSummary: Equatable, Sendable {
        public let latestQualityRaw: UInt8?
        public let latestFlagsRaw: UInt8?
        public let latestClassifierResultRaw: UInt8?
        public let latestClassifierStateRaw: UInt8?
        public let latestProgressRaw: UInt8?
        public let latestUnreadableMaskRaw: UInt8?
        public let latestPresence: Bool
        public let latestAverageHR: UInt8?
        public let latestLiveHR: UInt8?
        public let latestVariabilityRaw: UInt16?
        public let startAcknowledged: Bool
        public let waveformReceived: Bool
        public let r17RecordCount: Int
        public let r16RecordCount: Int
        public let totalSampleCount: Int
        public let zeroSampleCount: Int
        public let anomalousRecordCount: Int
        public let anomalies: [Anomaly]
        public let blockedRepeatedStartCount: Int
        public let requiresCompanionReconciliation: Bool

        public init(
            latestQualityRaw: UInt8? = nil,
            latestFlagsRaw: UInt8? = nil,
            latestClassifierResultRaw: UInt8? = nil,
            latestClassifierStateRaw: UInt8? = nil,
            latestProgressRaw: UInt8? = nil,
            latestUnreadableMaskRaw: UInt8? = nil,
            latestPresence: Bool = false,
            latestAverageHR: UInt8? = nil,
            latestLiveHR: UInt8? = nil,
            latestVariabilityRaw: UInt16? = nil,
            startAcknowledged: Bool = false,
            waveformReceived: Bool = false,
            r17RecordCount: Int = 0,
            r16RecordCount: Int = 0,
            totalSampleCount: Int = 0,
            zeroSampleCount: Int = 0,
            anomalousRecordCount: Int = 0,
            anomalies: [Anomaly] = [],
            blockedRepeatedStartCount: Int = 0,
            requiresCompanionReconciliation: Bool = false
        ) {
            self.latestQualityRaw = latestQualityRaw
            self.latestFlagsRaw = latestFlagsRaw
            self.latestClassifierResultRaw = latestClassifierResultRaw
            self.latestClassifierStateRaw = latestClassifierStateRaw
            self.latestProgressRaw = latestProgressRaw
            self.latestUnreadableMaskRaw = latestUnreadableMaskRaw
            self.latestPresence = latestPresence
            self.latestAverageHR = latestAverageHR
            self.latestLiveHR = latestLiveHR
            self.latestVariabilityRaw = latestVariabilityRaw
            self.startAcknowledged = startAcknowledged
            self.waveformReceived = waveformReceived
            self.r17RecordCount = r17RecordCount
            self.r16RecordCount = r16RecordCount
            self.totalSampleCount = totalSampleCount
            self.zeroSampleCount = zeroSampleCount
            self.anomalousRecordCount = anomalousRecordCount
            self.anomalies = anomalies
            self.blockedRepeatedStartCount = blockedRepeatedStartCount
            self.requiresCompanionReconciliation = requiresCompanionReconciliation
        }
    }

    // MARK: - State machine

    public enum State: Equatable, Sendable {
        case idle
        case selectingWrist
        case enablingOutputs
        case startingGeneration
        case settling
        case recording(progressPct: UInt8, sampleCount: Int)
        case stopping
        case completed(samples: [Int32], statusSummary: StatusSummary)
        case failed(reason: FailureReason)
    }

    public private(set) var state: State = .idle
    public private(set) var config: Config?
    public private(set) var filteredSamples: [Int16] = []
    public private(set) var rawSamples: [Int32] = []
    public private(set) var waveformSamples: [Int32] = []

    // Session lifecycle & teardown tracking (prevents duplicate start & ensures exact gate cleanup).
    public private(set) var startAcknowledged: Bool = false
    public private(set) var waveformReceived: Bool = false
    public private(set) var enabledFilteredLiveGate: Bool = false
    public private(set) var enabledRawLiveGate: Bool = false
    public private(set) var generationStartSent: Bool = false
    public private(set) var blockedRepeatedStartCount: Int = 0
    public private(set) var requiresCompanionReconciliation: Bool = false

    private var pendingGateAcks: Set<UInt8> = []
    private var pendingTeardownAcks: [Command] = []
    private var pendingFailureAfterTeardown: FailureReason?

    // Raw status fields retained from latest valid record.
    private var latestQualityRaw: UInt8?
    private var latestFlagsRaw: UInt8?
    private var latestClassifierResultRaw: UInt8?
    private var latestClassifierStateRaw: UInt8?
    private var latestProgressRaw: UInt8?
    private var latestUnreadableMaskRaw: UInt8?
    private var latestPresence: Bool = false
    private var latestAverageHR: UInt8?
    private var latestLiveHR: UInt8?
    private var latestVariabilityRaw: UInt16?
    private var r17RecordCount: Int = 0
    private var r16RecordCount: Int = 0
    private var zeroSampleCount: Int = 0
    private var anomalies: [Anomaly] = []

    public init() {}

    /// True while a session is in flight or still owes teardown acknowledgements.
    public var isSessionActive: Bool {
        switch state {
        case .selectingWrist, .enablingOutputs, .startingGeneration, .settling, .recording, .stopping:
            return true
        case .idle, .completed, .failed:
            return !pendingTeardownAcks.isEmpty || generationStartSent
        }
    }

    /// Snapshot of current raw status fields and counters.
    public var statusSummary: StatusSummary {
        StatusSummary(
            latestQualityRaw: latestQualityRaw,
            latestFlagsRaw: latestFlagsRaw,
            latestClassifierResultRaw: latestClassifierResultRaw,
            latestClassifierStateRaw: latestClassifierStateRaw,
            latestProgressRaw: latestProgressRaw,
            latestUnreadableMaskRaw: latestUnreadableMaskRaw,
            latestPresence: latestPresence,
            latestAverageHR: latestAverageHR,
            latestLiveHR: latestLiveHR,
            latestVariabilityRaw: latestVariabilityRaw,
            startAcknowledged: startAcknowledged,
            waveformReceived: waveformReceived,
            r17RecordCount: r17RecordCount,
            r16RecordCount: r16RecordCount,
            totalSampleCount: waveformSamples.count,
            zeroSampleCount: zeroSampleCount,
            anomalousRecordCount: anomalies.count,
            anomalies: anomalies,
            blockedRepeatedStartCount: blockedRepeatedStartCount,
            requiresCompanionReconciliation: requiresCompanionReconciliation
        )
    }

    // MARK: - Lifecycle actions

    /// Start a serialized ECG capture session.
    ///
    /// Guards against repeated `124 = 02` starts: if a session is already active or has not completed
    /// teardown, increments `blockedRepeatedStartCount` and returns `[]` without disturbing state.
    public mutating func start(config: Config) -> [Command] {
        guard !isSessionActive else {
            blockedRepeatedStartCount += 1
            return []
        }

        resetPerSessionState()
        self.config = config

        guard config.enableFilteredLive || config.enableRawLive else {
            state = .failed(reason: .noOutputGatesEnabled)
            return []
        }

        state = .selectingWrist
        return [.selectWrist(config.wrist)]
    }

    /// Process a command ACK (`accepted == true`, wire result `1`) or refusal (`accepted == false`, wire result `0`).
    ///
    /// A start ACK advances only to `.settling` — never to `.recording`.
    public mutating func handleCommandResponse(cmd: UInt8, accepted: Bool) -> [Command] {
        switch state {
        case .selectingWrist:
            guard cmd == Whoop5Ecg.selectWristCmd else { return [] }
            guard accepted else {
                state = .failed(reason: .wristRefused)
                return []
            }
            guard let config else {
                state = .failed(reason: .noOutputGatesEnabled)
                return []
            }
            var commands = [Command]()
            pendingGateAcks.removeAll()
            if config.enableFilteredLive {
                commands.append(.setFilteredLive(on: true))
                pendingGateAcks.insert(Whoop5Ecg.toggleRealtimeFilteredEcgCmd)
            }
            if config.enableRawLive {
                commands.append(.setRawLive(on: true))
                pendingGateAcks.insert(EcgSessionEngine.toggleRealtimeRawEcgCmd)
            }
            state = .enablingOutputs
            return commands

        case .enablingOutputs:
            guard pendingGateAcks.contains(cmd) else { return [] }
            pendingGateAcks.remove(cmd)
            if accepted {
                markOutputGateEnabled(cmd: cmd)
            } else {
                return beginFailureTeardown(.outputGateRefused(cmd: cmd))
            }
            if pendingGateAcks.isEmpty {
                generationStartSent = true
                state = .startingGeneration
                return [.setGeneration(.start)]
            }
            return []

        case .startingGeneration:
            guard cmd == Whoop5Ecg.mainControlEcgDataGenerationCmd else { return [] }
            guard accepted else {
                generationStartSent = false
                return beginFailureTeardown(.startRefused)
            }
            startAcknowledged = true
            requiresCompanionReconciliation = true
            state = .settling
            return []

        case .stopping:
            if let idx = pendingTeardownAcks.firstIndex(where: { $0.cmd == cmd }) {
                pendingTeardownAcks.remove(at: idx)
            }
            if pendingTeardownAcks.isEmpty {
                finalizeAfterTeardown()
            }
            return []

        default:
            return []
        }
    }

    /// Report that generation start was acknowledged but no validated ECG records arrived in time.
    public mutating func handleStartNoDataTimeout() -> [Command] {
        guard state == .settling, !waveformReceived else { return [] }
        return beginFailureTeardown(.startAcknowledgedNoData)
    }

    /// Request an explicit stop and return clean teardown commands (`124 = 01 01` + gate-off toggles).
    public mutating func stop() -> [Command] {
        switch state {
        case .idle, .completed, .failed:
            return []
        case .stopping:
            return []
        case .selectingWrist:
            pendingGateAcks.removeAll()
            state = .idle
            return []
        case .enablingOutputs, .startingGeneration, .settling, .recording:
            pendingFailureAfterTeardown = nil
            let cmds = teardownCommands()
            if cmds.isEmpty {
                finalizeAfterTeardown()
                return []
            }
            pendingTeardownAcks = cmds
            state = .stopping
            return cmds
        }
    }

    /// Handle unexpected BLE disconnect. Do NOT auto-resend start on reconnect.
    public mutating func handleDisconnect() {
        pendingGateAcks.removeAll()
        pendingTeardownAcks.removeAll()
        pendingFailureAfterTeardown = nil
        // Keep `requiresCompanionReconciliation` set if generation had been started so caller can reconcile.
        generationStartSent = false
        enabledFilteredLiveGate = false
        enabledRawLiveGate = false
        state = .failed(reason: .disconnected)
    }

    /// Compute exact teardown commands for the current session: stop generation first, then disable
    /// only the live output gates enabled by this session.
    public func teardownCommands() -> [Command] {
        var cmds = [Command]()
        if generationStartSent || startAcknowledged {
            cmds.append(.setGeneration(.stop))
        }
        if enabledFilteredLiveGate {
            cmds.append(.setFilteredLive(on: false))
        }
        if enabledRawLiveGate {
            cmds.append(.setRawLive(on: false))
        }
        return cmds
    }

    /// Reset to `.idle` once a previous session has ended (`.completed` or `.failed`).
    /// Does nothing while a session is still active.
    public mutating func reset() {
        guard !isSessionActive else { return }
        resetPerSessionState()
        config = nil
        state = .idle
    }

    // MARK: - Record ingestion

    /// Ingest a complete 5/MG frame carrying an R17 filtered waveform record.
    /// Verifies both puffin CRCs before reading any field, and quarantines over-capacity counts (> 100).
    public mutating func ingestR17Frame(_ frame: [UInt8], allowStored: Bool = false) -> [Command] {
        guard isAcceptingWaveforms else { return [] }
        guard let inner = Whoop5Ecg.innerPayload(frame, payloadStart: Whoop5Ecg.rawTypeOffset) else {
            recordAnomaly(.invalidFrameCrc)
            return []
        }
        guard inner.count >= Whoop5Ecg.r17FixedLength,
              inner[0] == Whoop5Ecg.rawRecordType || (allowStored && inner[0] == Whoop5Ecg.storedRecordType),
              inner[1] == Whoop5Ecg.r17Revision else {
            recordAnomaly(.unexpectedRecordLayout)
            return []
        }
        let declared = Int(UInt16(inner[24]) | (UInt16(inner[25]) << 8))
        guard declared <= Whoop5Ecg.r17MaxSamples else {
            recordAnomaly(.r17SampleCountOverCapacity(declared: declared))
            return []
        }
        guard let record = Whoop5Ecg.parseR17(inner: inner, allowStored: allowStored) else {
            recordAnomaly(.unexpectedRecordLayout)
            return []
        }
        return ingestR17(record)
    }

    /// Ingest a decoded `LabradorR17` record. Rejects/quarantines counts above 100 without truncating.
    /// Preserves all counted zero samples verbatim.
    public mutating func ingestR17(_ record: LabradorR17) -> [Command] {
        guard isAcceptingWaveforms else { return [] }

        let declared = Int(record.sampleCount)
        guard declared <= Whoop5Ecg.r17MaxSamples else {
            recordAnomaly(.r17SampleCountOverCapacity(declared: declared))
            return []
        }
        guard record.samples.count == declared else {
            recordAnomaly(.r17SampleArrayMismatch(declared: declared, actual: record.samples.count))
            return []
        }

        recordStatus(
            qualityRaw: record.signalQualityRaw,
            flags: record.flags,
            classifierResultRaw: record.arrhythmiaCheckResultRaw,
            classifierStateRaw: record.classifierState,
            progress: record.progress,
            unreadableRaw: record.unreadable.raw,
            averageHR: record.averageHR,
            liveHR: record.liveHR,
            variabilityRaw: record.variabilityRaw
        )

        r17RecordCount += 1
        waveformReceived = true

        var hasNonZero = false
        for s in record.samples {
            filteredSamples.append(s)
            waveformSamples.append(Int32(s))
            if s == 0 {
                zeroSampleCount += 1
            } else {
                hasNonZero = true
            }
        }

        return advanceAfterRecord(
            progress: record.progress,
            isTerminal: record.isTerminal,
            isInvalid: record.isInvalid,
            hasNonZero: hasNonZero,
            presence: record.presence,
            qualityRaw: record.signalQualityRaw
        )
    }

    /// Ingest a complete 5/MG frame carrying an R16 raw waveform record.
    /// Verifies both puffin CRCs before reading any field, and quarantines over-capacity counts (> 500 or > 11 lead-off).
    public mutating func ingestR16Frame(_ frame: [UInt8]) -> [Command] {
        guard isAcceptingWaveforms else { return [] }
        guard let inner = Whoop5Ecg.innerPayload(frame, payloadStart: Whoop5Ecg.rawTypeOffset) else {
            recordAnomaly(.invalidFrameCrc)
            return []
        }
        guard inner.count == Whoop5Ecg.r16InnerLength,
              inner[0] == Whoop5Ecg.storedRecordType,
              inner[1] == Whoop5Ecg.r16Revision else {
            recordAnomaly(.unexpectedRecordLayout)
            return []
        }
        let declared = Int(UInt16(inner[24]) | (UInt16(inner[25]) << 8))
        guard declared <= Whoop5Ecg.r16MaxSamples else {
            recordAnomaly(.r16SampleCountOverCapacity(declared: declared))
            return []
        }
        let leadsOffCount = Int(inner[Whoop5Ecg.r16LeadsOffCountOffset])
        guard leadsOffCount <= Whoop5Ecg.r16LeadsOffSlots else {
            recordAnomaly(.r16LeadsOffCountOverCapacity(declared: leadsOffCount))
            return []
        }
        guard let record = Whoop5Ecg.parseR16(inner: inner) else {
            recordAnomaly(.unexpectedRecordLayout)
            return []
        }
        return ingestR16(record)
    }

    /// Ingest a decoded `LabradorR16` record. Rejects/quarantines counts above 500 or lead-off > 11 without truncating.
    /// Preserves all counted zero samples verbatim.
    public mutating func ingestR16(_ record: LabradorR16) -> [Command] {
        guard isAcceptingWaveforms else { return [] }

        let declared = Int(record.sampleCount)
        guard declared <= Whoop5Ecg.r16MaxSamples else {
            recordAnomaly(.r16SampleCountOverCapacity(declared: declared))
            return []
        }
        guard record.samples.count == declared else {
            recordAnomaly(.r16SampleArrayMismatch(declared: declared, actual: record.samples.count))
            return []
        }
        guard record.leadsOffCountWithinCapacity else {
            recordAnomaly(.r16LeadsOffCountOverCapacity(declared: Int(record.leadsOffCountRaw)))
            return []
        }

        recordStatus(
            qualityRaw: record.signalQualityRaw,
            flags: record.flags,
            classifierResultRaw: record.arrhythmiaCheckResultRaw,
            classifierStateRaw: record.classifierState,
            progress: record.progress,
            unreadableRaw: record.unreadable.raw,
            averageHR: record.averageHR,
            liveHR: record.liveHR,
            variabilityRaw: record.variabilityRaw
        )

        r16RecordCount += 1
        waveformReceived = true

        var hasNonZero = false
        for s in record.samples {
            rawSamples.append(s)
            waveformSamples.append(s)
            if s == 0 {
                zeroSampleCount += 1
            } else {
                hasNonZero = true
            }
        }

        return advanceAfterRecord(
            progress: record.progress,
            isTerminal: record.isTerminal,
            isInvalid: record.isInvalid,
            hasNonZero: hasNonZero,
            presence: record.presence,
            qualityRaw: record.signalQualityRaw
        )
    }

    // MARK: - Internal helpers

    private var isAcceptingWaveforms: Bool {
        switch state {
        case .settling, .recording:
            return true
        default:
            return false
        }
    }

    private mutating func markOutputGateEnabled(cmd: UInt8) {
        if cmd == Whoop5Ecg.toggleRealtimeFilteredEcgCmd {
            enabledFilteredLiveGate = true
        } else if cmd == EcgSessionEngine.toggleRealtimeRawEcgCmd {
            enabledRawLiveGate = true
        }
    }

    private mutating func recordStatus(
        qualityRaw: UInt8,
        flags: EcgLabradorFlags,
        classifierResultRaw: UInt8,
        classifierStateRaw: UInt8,
        progress: EcgHeartKeyProgress,
        unreadableRaw: UInt8,
        averageHR: UInt8,
        liveHR: UInt8,
        variabilityRaw: UInt16?
    ) {
        latestQualityRaw = qualityRaw
        latestFlagsRaw = flags.raw
        latestClassifierResultRaw = classifierResultRaw
        latestClassifierStateRaw = classifierStateRaw
        latestProgressRaw = progress.raw
        latestUnreadableMaskRaw = unreadableRaw
        latestPresence = flags.presence
        latestAverageHR = averageHR
        latestLiveHR = liveHR
        latestVariabilityRaw = variabilityRaw
    }

    private mutating func advanceAfterRecord(
        progress: EcgHeartKeyProgress,
        isTerminal: Bool,
        isInvalid: Bool,
        hasNonZero: Bool,
        presence: Bool,
        qualityRaw: UInt8
    ) -> [Command] {
        if isInvalid {
            return beginFailureTeardown(.deviceReportedInvalid(progressRaw: progress.raw))
        }

        let computedProgress = progressPct(wireProgress: progress)
        if isTerminal {
            pendingFailureAfterTeardown = nil
            let cmds = teardownCommands()
            if cmds.isEmpty {
                finalizeAfterTeardown()
                return []
            }
            pendingTeardownAcks = cmds
            state = .stopping
            return cmds
        }

        switch state {
        case .settling:
            // Stay in `.settling` during counted-zero openings with no presence/quality/progress signal.
            // Those zeros are still preserved in `waveformSamples` and `zeroSampleCount`.
            if hasNonZero || presence || qualityRaw > 0 || (progress.percentValue ?? 0) > 0 {
                state = .recording(progressPct: computedProgress, sampleCount: waveformSamples.count)
            }
        case .recording:
            state = .recording(progressPct: computedProgress, sampleCount: waveformSamples.count)
        default:
            break
        }
        return []
    }

    private func progressPct(wireProgress: EcgHeartKeyProgress) -> UInt8 {
        if let pct = wireProgress.percentValue, pct > 0 {
            return min(pct, 100)
        }
        let target = max(config?.targetSampleCount ?? 3_000, 1)
        let ratio = min(max(Double(waveformSamples.count) / Double(target), 0.0), 1.0)
        return UInt8(ratio * 100.0)
    }

    private mutating func beginFailureTeardown(_ reason: FailureReason) -> [Command] {
        pendingGateAcks.removeAll()
        let cmds = teardownCommands()
        if cmds.isEmpty {
            state = .failed(reason: reason)
            pendingFailureAfterTeardown = nil
            return []
        }
        pendingFailureAfterTeardown = reason
        pendingTeardownAcks = cmds
        state = .stopping
        return cmds
    }

    private mutating func finalizeAfterTeardown() {
        generationStartSent = false
        enabledFilteredLiveGate = false
        enabledRawLiveGate = false
        pendingGateAcks.removeAll()
        pendingTeardownAcks.removeAll()
        if let failure = pendingFailureAfterTeardown {
            pendingFailureAfterTeardown = nil
            state = .failed(reason: failure)
        } else {
            state = .completed(samples: waveformSamples, statusSummary: statusSummary)
        }
    }

    private mutating func recordAnomaly(_ anomaly: Anomaly) {
        anomalies.append(anomaly)
    }

    private mutating func resetPerSessionState() {
        filteredSamples.removeAll()
        rawSamples.removeAll()
        waveformSamples.removeAll()
        startAcknowledged = false
        waveformReceived = false
        enabledFilteredLiveGate = false
        enabledRawLiveGate = false
        generationStartSent = false
        blockedRepeatedStartCount = 0
        requiresCompanionReconciliation = false
        pendingGateAcks.removeAll()
        pendingTeardownAcks.removeAll()
        pendingFailureAfterTeardown = nil
        latestQualityRaw = nil
        latestFlagsRaw = nil
        latestClassifierResultRaw = nil
        latestClassifierStateRaw = nil
        latestProgressRaw = nil
        latestUnreadableMaskRaw = nil
        latestPresence = false
        latestAverageHR = nil
        latestLiveHR = nil
        latestVariabilityRaw = nil
        r17RecordCount = 0
        r16RecordCount = 0
        zeroSampleCount = 0
        anomalies.removeAll()
    }
}
