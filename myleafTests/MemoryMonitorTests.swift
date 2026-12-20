import Testing
import Foundation
@testable import myleaf

@MainActor
@Suite(.serialized)
struct MemoryMonitorTests {

    @Test func reportsMemoryFootprint() {
        let monitor = MemoryMonitor.shared
        monitor.sampleNow()

        #expect(monitor.currentFootprint > 0)
        #expect(monitor.peakFootprint >= monitor.currentFootprint)
        #expect(monitor.lastSampleDate != nil)
        #expect(monitor.sampleCount > 0)
        #expect(!monitor.history.isEmpty)
    }

    @Test func detectsMemoryJitterSpikes() {
        let base = Date()
        let mb: UInt64 = 1_048_576
        let samples = [
            MemorySample(timestamp: base, physicalFootprint: 50 * mb, residentSize: 0, virtualSize: 0),
            MemorySample(timestamp: base.addingTimeInterval(2), physicalFootprint: 62 * mb, residentSize: 0, virtualSize: 0),
            MemorySample(timestamp: base.addingTimeInterval(4), physicalFootprint: 51 * mb, residentSize: 0, virtualSize: 0),
            MemorySample(timestamp: base.addingTimeInterval(6), physicalFootprint: 64 * mb, residentSize: 0, virtualSize: 0),
        ]

        let metrics = MemoryMonitor.computeJitter(from: samples)
        #expect(metrics.spikeCount == 2)
        #expect(metrics.status == .jittering)
        #expect(metrics.maxJumpBytes == 13 * mb)
        #expect(metrics.windowRangeBytes == 14 * mb)
        #expect(metrics.lastDeltaBytes == Int64(13 * mb))
    }

    @Test func detectsSustainedLeakDrift() {
        let base = Date()
        let mb: UInt64 = 1_048_576
        let samples = (0..<12).map { index in
            MemorySample(
                timestamp: base.addingTimeInterval(Double(index) * 5),
                physicalFootprint: (100 + UInt64(index) * 2) * mb,
                residentSize: 0,
                virtualSize: 0
            )
        }

        let metrics = MemoryMonitor.computeJitter(from: samples)
        #expect(metrics.status == .suspectedLeak)
        #expect(metrics.driftBytesPerMinute > MemoryMonitor.leakDriftThresholdBytesPerMinute)
    }

    @Test func detectsStableMemory() {
        let base = Date()
        let mb: UInt64 = 1_048_576
        let samples = [
            MemorySample(timestamp: base, physicalFootprint: 80 * mb, residentSize: 0, virtualSize: 0),
            MemorySample(timestamp: base.addingTimeInterval(2), physicalFootprint: 80 * mb + 1024, residentSize: 0, virtualSize: 0),
            MemorySample(timestamp: base.addingTimeInterval(4), physicalFootprint: 80 * mb, residentSize: 0, virtualSize: 0),
        ]

        let metrics = MemoryMonitor.computeJitter(from: samples)
        #expect(metrics.status == .stable)
        #expect(metrics.spikeCount == 0)
    }

    @Test func retryWithoutOnlyCachedMatchesOfflineErrors() {
        #expect(LaTeXCompiler.shouldRetryWithoutOnlyCached(log: "error: not found in cache"))
        #expect(LaTeXCompiler.shouldRetryWithoutOnlyCached(log: "cannot download bundle index"))
        #expect(!LaTeXCompiler.shouldRetryWithoutOnlyCached(log: "! Undefined control sequence."))
    }
}
