import XCTest
@testable import WhoopProtocol

final class EcgSessionEngineTests: XCTestCase {

    // MARK: - Helpers

    private func makeR17(
        sequence: UInt32 = 1,
        qualityRaw: UInt8 = 2,
        flagsRaw: UInt8 = 0x0A,
        classifierResultRaw: UInt8 = 0,
        classifierState: UInt8 = 1,
        progressRaw: UInt8 = 40,
        unreadableRaw: UInt8 = 0,
        averageHR: UInt8 = 62,
        liveHR: UInt8 = 64,
        variabilityRaw: UInt16? = 720,
        sampleCountOverride: UInt16? = nil,
        samples: [Int16]
    ) -> LabradorR17 {
        LabradorR17(
            packetType: Whoop5Ecg.rawRecordType,
            headerSecondary: 0,
            sequence: sequence,
            strapSeconds: 1_700_000_000 + sequence,
            subseconds: 0,
            signalQuality: EcgSignalQuality(rawValue: qualityRaw) ?? .unknown,
            signalQualityRaw: qualityRaw,
            flags: EcgLabradorFlags(raw: flagsRaw),
            arrhythmiaCheckResult: EcgArrhythmiaCheckResult(rawValue: classifierResultRaw),
            arrhythmiaCheckResultRaw: classifierResultRaw,
            classifierState: classifierState,
            progress: EcgHeartKeyProgress(raw: progressRaw),
            unreadable: EcgUnreadableMask(raw: unreadableRaw),
            averageHR: averageHR,
            liveHR: liveHR,
            variabilityRaw: variabilityRaw,
            reserved: 0,
            sampleCount: sampleCountOverride ?? UInt16(samples.count),
            samples: samples,
            tail: []
        )
    }

    private func makeR16(
        sequence: UInt32 = 1,
        qualityRaw: UInt8 = 2,
        flagsRaw: UInt8 = 0x0A,
        classifierState: UInt8 = 1,
        progressRaw: UInt8 = 50,
        sampleCountOverride: UInt16? = nil,
        leadsOffCountRaw: UInt8 = 10,
        samples: [Int32]
    ) -> LabradorR16 {
        LabradorR16(
            packetType: Whoop5Ecg.storedRecordType,
            headerSecondary: 0,
            sequence: sequence,
            strapSeconds: 1_700_000_100 + sequence,
            subseconds: 0,
            signalQuality: EcgSignalQuality(rawValue: qualityRaw) ?? .unknown,
            signalQualityRaw: qualityRaw,
            flags: EcgLabradorFlags(raw: flagsRaw),
            arrhythmiaCheckResult: EcgArrhythmiaCheckResult(rawValue: 0),
            arrhythmiaCheckResultRaw: 0,
            classifierState: classifierState,
            progress: EcgHeartKeyProgress(raw: progressRaw),
            unreadable: EcgUnreadableMask(raw: 0),
            averageHR: 60,
            liveHR: 0,
            variabilityRaw: nil,
            reserved: 0,
            sampleCount: sampleCountOverride ?? UInt16(samples.count),
            samples: samples,
            sampleTags: Array(repeating: 0x00, count: samples.count),
            leadsOffCountRaw: leadsOffCountRaw,
            leadsOffIRaw: Array(repeating: 0, count: Whoop5Ecg.r16LeadsOffSlots),
            leadsOffQRaw: Array(repeating: 0, count: Whoop5Ecg.r16LeadsOffSlots),
            alignmentByte: 0
        )
    }

    private func ackAll(_ commands: [EcgSessionEngine.Command], on engine: inout EcgSessionEngine) -> [EcgSessionEngine.Command] {
        var next = [EcgSessionEngine.Command]()
        for c in commands {
            next += engine.handleCommandResponse(cmd: c.cmd, accepted: true)
        }
        return next
    }

    // MARK: - Full happy path

    func testHappyPathLifecycleWithExactWireCommands() {
        var engine = EcgSessionEngine()
        XCTAssertEqual(engine.state, .idle)

        // 1. Start emits wrist select 123: [01, 02] (left)
        let wristCmds = engine.start(config: .init(wrist: .left, enableFilteredLive: true, enableRawLive: true))
        XCTAssertEqual(engine.state, .selectingWrist)
        XCTAssertEqual(wristCmds, [.init(cmd: 123, arg: 2)])
        XCTAssertEqual(wristCmds[0].payload, [0x01, 0x02])

        // 2. Right wrist payload check as well
        XCTAssertEqual(EcgSessionEngine.Command.selectWrist(.right).payload, [0x01, 0x01])

        // 3. Wrist ACK emits explicit live output gates: 139=01 01 and 126=01 01
        let gateCmds = engine.handleCommandResponse(cmd: 123, accepted: true)
        XCTAssertEqual(engine.state, .enablingOutputs)
        XCTAssertEqual(gateCmds, [.init(cmd: 139, arg: 1), .init(cmd: 126, arg: 1)])
        XCTAssertEqual(gateCmds[0].payload, [0x01, 0x01])
        XCTAssertEqual(gateCmds[1].payload, [0x01, 0x01])

        // 4. First gate ACK stays in enablingOutputs; second emits generation start 124=01 02
        XCTAssertTrue(engine.handleCommandResponse(cmd: 139, accepted: true).isEmpty)
        XCTAssertEqual(engine.state, .enablingOutputs)
        let startCmds = engine.handleCommandResponse(cmd: 126, accepted: true)
        XCTAssertEqual(engine.state, .startingGeneration)
        XCTAssertEqual(startCmds, [.init(cmd: 124, arg: 2)])
        XCTAssertEqual(startCmds[0].payload, [0x01, 0x02])

        // 5. Start ACK moves to .settling — NOT .recording (ACK != waveform reception)
        XCTAssertTrue(engine.handleCommandResponse(cmd: 124, accepted: true).isEmpty)
        XCTAssertEqual(engine.state, .settling)
        XCTAssertTrue(engine.startAcknowledged)
        XCTAssertFalse(engine.waveformReceived)

        // 6. Active waveform record transitions to .recording
        let activeSamples: [Int16] = [0, 12, 48, -16, 0, 102, 240, -90]
        XCTAssertTrue(engine.ingestR17(makeR17(sequence: 1, progressRaw: 45, samples: activeSamples)).isEmpty)
        XCTAssertEqual(engine.state, .recording(progressPct: 45, sampleCount: 8))
        XCTAssertTrue(engine.waveformReceived)

        // 7. Terminal record triggers clean teardown: 124=01 01, 139=01 00, 126=01 00
        let finalSamples: [Int16] = [5, -10, 0, 15]
        let teardown = engine.ingestR17(makeR17(sequence: 2, classifierState: 2, progressRaw: 100, samples: finalSamples))
        XCTAssertEqual(engine.state, .stopping)
        XCTAssertEqual(teardown, [
            .init(cmd: 124, arg: 1),
            .init(cmd: 139, arg: 0),
            .init(cmd: 126, arg: 0),
        ])
        XCTAssertEqual(teardown[0].payload, [0x01, 0x01])
        XCTAssertEqual(teardown[1].payload, [0x01, 0x00])
        XCTAssertEqual(teardown[2].payload, [0x01, 0x00])

        // 8. ACKing all teardown commands completes the session and preserves counted zeros
        XCTAssertTrue(ackAll(teardown, on: &engine).isEmpty)
        guard case .completed(let samples, let summary) = engine.state else {
            return XCTFail("Expected .completed state, got \(engine.state)")
        }
        XCTAssertEqual(samples, [0, 12, 48, -16, 0, 102, 240, -90, 5, -10, 0, 15])
        XCTAssertEqual(summary.totalSampleCount, 12)
        XCTAssertEqual(summary.zeroSampleCount, 3)
        XCTAssertEqual(summary.r17RecordCount, 2)
        XCTAssertEqual(summary.anomalousRecordCount, 0)
        XCTAssertTrue(summary.requiresCompanionReconciliation)
    }

    // MARK: - Refusals and timeout

    func testWristRefusalFailsImmediatelyWithoutStartingOrTearingDown() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .right))
        let next = engine.handleCommandResponse(cmd: 123, accepted: false)
        XCTAssertTrue(next.isEmpty)
        XCTAssertEqual(engine.state, .failed(reason: .wristRefused))
        XCTAssertFalse(engine.startAcknowledged)
    }

    func testStartRefusalDisablesOnlyEnabledOutputGates() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .right, enableFilteredLive: true, enableRawLive: false))
        _ = engine.handleCommandResponse(cmd: 123, accepted: true)
        let startCmds = engine.handleCommandResponse(cmd: 139, accepted: true)
        XCTAssertEqual(startCmds, [.init(cmd: 124, arg: 2)])

        let teardown = engine.handleCommandResponse(cmd: 124, accepted: false)
        XCTAssertEqual(engine.state, .stopping)
        // Must disable 139 only (NOT 126, NOT 124 since start was refused)
        XCTAssertEqual(teardown, [.init(cmd: 139, arg: 0)])

        _ = ackAll(teardown, on: &engine)
        XCTAssertEqual(engine.state, .failed(reason: .startRefused))
    }

    func testAcknowledgedStartWithoutDataFailsAndCleansUp() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .left, enableFilteredLive: true, enableRawLive: false))
        _ = engine.handleCommandResponse(cmd: 123, accepted: true)
        _ = engine.handleCommandResponse(cmd: 139, accepted: true)
        _ = engine.handleCommandResponse(cmd: 124, accepted: true)
        XCTAssertEqual(engine.state, .settling)

        let teardown = engine.handleStartNoDataTimeout()
        XCTAssertEqual(engine.state, .stopping)
        XCTAssertEqual(teardown, [.init(cmd: 124, arg: 1), .init(cmd: 139, arg: 0)])

        _ = ackAll(teardown, on: &engine)
        XCTAssertEqual(engine.state, .failed(reason: .startAcknowledgedNoData))
        XCTAssertTrue(engine.startAcknowledged)
        XCTAssertFalse(engine.waveformReceived)
    }

    // MARK: - Settling zeros & repeated start guard

    func testSettlingZerosArePreservedAndKeepStateSettlingUntilSignalAppears() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .right, enableFilteredLive: true, enableRawLive: false))
        _ = engine.handleCommandResponse(cmd: 123, accepted: true)
        _ = engine.handleCommandResponse(cmd: 139, accepted: true)
        _ = engine.handleCommandResponse(cmd: 124, accepted: true)

        let zeros = Array(repeating: Int16(0), count: 50)
        _ = engine.ingestR17(makeR17(sequence: 1, qualityRaw: 0, flagsRaw: 0, progressRaw: 0, samples: zeros))
        XCTAssertEqual(engine.state, .settling)
        XCTAssertTrue(engine.waveformReceived)
        XCTAssertEqual(engine.statusSummary.zeroSampleCount, 50)
        XCTAssertEqual(engine.waveformSamples.count, 50)

        // Now a valid non-zero packet arrives; earlier zeros must remain intact!
        let active: [Int16] = [10, 0, -10, 25]
        _ = engine.ingestR17(makeR17(sequence: 2, qualityRaw: 2, flagsRaw: 0x0A, progressRaw: 12, samples: active))
        XCTAssertEqual(engine.state, .recording(progressPct: 12, sampleCount: 54))
        XCTAssertEqual(engine.statusSummary.zeroSampleCount, 51)
    }

    func testRepeatedStartIsBlockedSoCompanionShutdownIsNotDropped() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .left, enableFilteredLive: true, enableRawLive: false))
        _ = engine.handleCommandResponse(cmd: 123, accepted: true)
        _ = engine.handleCommandResponse(cmd: 139, accepted: true)
        _ = engine.handleCommandResponse(cmd: 124, accepted: true)
        XCTAssertEqual(engine.state, .settling)

        // Attempt a repeated start while active: must return NO commands and preserve session state
        let dup = engine.start(config: .init(wrist: .left, enableFilteredLive: true, enableRawLive: false))
        XCTAssertTrue(dup.isEmpty)
        XCTAssertEqual(engine.state, .settling)
        XCTAssertEqual(engine.blockedRepeatedStartCount, 1)

        // Explicit stop still emits full teardown (124 stop + 139 off)
        let teardown = engine.stop()
        XCTAssertEqual(teardown, [.init(cmd: 124, arg: 1), .init(cmd: 139, arg: 0)])
        _ = ackAll(teardown, on: &engine)
        if case .completed(_, let summary) = engine.state {
            XCTAssertEqual(summary.blockedRepeatedStartCount, 1)
            XCTAssertTrue(summary.requiresCompanionReconciliation)
        } else {
            XCTFail("Expected .completed after clean stop teardown")
        }
    }

    // MARK: - Anomalous count bounds rejection

    func testAnomalousR17AndR16CountsAreRejectedWithoutTruncation() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .right, enableFilteredLive: true, enableRawLive: true))
        _ = engine.handleCommandResponse(cmd: 123, accepted: true)
        _ = engine.handleCommandResponse(cmd: 139, accepted: true)
        _ = engine.handleCommandResponse(cmd: 126, accepted: true)
        _ = engine.handleCommandResponse(cmd: 124, accepted: true)

        // R17 declared count 101 (> 100 capacity) must be quarantined
        let badR17 = makeR17(sequence: 1, sampleCountOverride: 101, samples: Array(repeating: Int16(5), count: 101))
        XCTAssertTrue(engine.ingestR17(badR17).isEmpty)
        XCTAssertEqual(engine.waveformSamples.count, 0)
        XCTAssertEqual(engine.statusSummary.anomalies, [.r17SampleCountOverCapacity(declared: 101)])

        // R16 declared count 501 (> 500 capacity) must be quarantined
        let badR16 = makeR16(sequence: 2, sampleCountOverride: 501, samples: Array(repeating: Int32(7), count: 501))
        XCTAssertTrue(engine.ingestR16(badR16).isEmpty)
        XCTAssertEqual(engine.waveformSamples.count, 0)
        XCTAssertTrue(engine.statusSummary.anomalies.contains(.r16SampleCountOverCapacity(declared: 501)))

        // R16 lead-off count 12 (> 11 capacity) must be quarantined
        let badLeads = makeR16(sequence: 3, leadsOffCountRaw: 12, samples: Array(repeating: Int32(7), count: 10))
        XCTAssertTrue(engine.ingestR16(badLeads).isEmpty)
        XCTAssertEqual(engine.waveformSamples.count, 0)
        XCTAssertTrue(engine.statusSummary.anomalies.contains(.r16LeadsOffCountOverCapacity(declared: 12)))

        // Valid R16 (<= 500) is accepted cleanly
        let goodR16 = makeR16(sequence: 4, progressRaw: 25, leadsOffCountRaw: 10, samples: [100, -131_072, 131_071, 0])
        XCTAssertTrue(engine.ingestR16(goodR16).isEmpty)
        XCTAssertEqual(engine.state, .recording(progressPct: 25, sampleCount: 4))
        XCTAssertEqual(engine.waveformSamples, [100, -131_072, 131_071, 0])
        XCTAssertEqual(engine.statusSummary.r16RecordCount, 1)
        XCTAssertEqual(engine.statusSummary.anomalousRecordCount, 3)
    }

    func testOutputGateRefusalCleansUpAlreadyEnabledGatesOnly() {
        var engine = EcgSessionEngine()
        _ = engine.start(config: .init(wrist: .left, enableFilteredLive: true, enableRawLive: true))
        _ = engine.handleCommandResponse(cmd: 123, accepted: true)
        _ = engine.handleCommandResponse(cmd: 139, accepted: true)
        let teardown = engine.handleCommandResponse(cmd: 126, accepted: false)

        // 139 was enabled before 126 refused, so only 139 must be turned off
        XCTAssertEqual(teardown, [.init(cmd: 139, arg: 0)])
        _ = ackAll(teardown, on: &engine)
        XCTAssertEqual(engine.state, .failed(reason: .outputGateRefused(cmd: 126)))
    }
}
