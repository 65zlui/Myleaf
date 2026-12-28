import Foundation
import Darwin
import OSLog

/// A single memory reading for the running process.
struct MemorySample: Codable, Sendable, Identifiable {
    let timestamp: Date
    /// Physical memory footprint reported by the kernel (includes compressed memory).
    let physicalFootprint: UInt64
    /// Resident set size (pages currently in RAM).
    let residentSize: UInt64
    let virtualSize: UInt64

    var id: Date { timestamp }
}

/// Aggregated jitter and leak-drift indicators computed over recent samples.
struct MemoryJitterMetrics: Equatable, Sendable {
    enum Status: String, Sendable {
        case stable
        case jittering
        case suspectedLeak

        var label: String {
            switch self {
            case .stable: return "Stable"
            case .jittering: return "Jitter"
            case .suspectedLeak: return "Leak Risk"
            }
        }
    }

    var lastDeltaBytes: Int64 = 0
    var maxJumpBytes: UInt64 = 0
    var windowRangeBytes: UInt64 = 0
    var meanAbsDeltaBytes: UInt64 = 0
    var spikeCount: Int = 0
    var driftBytesPerMinute: Double = 0
    var status: Status = .stable
}

/// Lightweight process memory monitor.
///
/// Samples `task_info(TASK_VM_INFO)` every few seconds and publishes the
/// current/peak footprint to SwiftUI. One JSONL sample is appended to
/// `~/Library/Logs/myleaf/memory-YYYYMMDD.jsonl` per minute (last 7 days kept).
@Observable
@MainActor
final class MemoryMonitor {

    static let shared = MemoryMonitor()

    private(set) var currentFootprint: UInt64 = 0
    private(set) var peakFootprint: UInt64 = 0
    private(set) var residentSize: UInt64 = 0
    private(set) var virtualSize: UInt64 = 0
    private(set) var lastSampleDate: Date?
    private(set) var sampleCount = 0
    private(set) var logFileURL: URL?
    private(set) var isRunning = false
    /// Live samples for the Performance panel (30 minutes at 2 s per sample).
    private(set) var history: [MemorySample] = []
    /// Sliding-window jitter & leak-drift metrics updated on every sample.
    private(set) var jitterMetrics = MemoryJitterMetrics()

    /// Jump threshold used to flag sudden allocation spikes (8 MB).
    static let spikeThresholdBytes: UInt64 = 8 * 1_048_576
    /// Recent sample window for jitter analysis (30 samples ≈ 1 minute at 2 s cadence).
    static let jitterWindowSize = 30
    /// Sustained upward drift threshold for flagging potential leaks (6 MB/min).
    static let leakDriftThresholdBytesPerMinute: Double = 6 * 1_048_576

    private let sampleInterval: TimeInterval = 2
    private let logInterval: TimeInterval = 60
    nonisolated private static let maxLogDays = 7
    private let maxHistoryCount = 900

    private var timer: DispatchSourceTimer?
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    private var nextLogDate = Date.distantPast
    private let sampleQueue = DispatchQueue(label: "com.65zlui.myleaf.memory", qos: .utility)
    private let logQueue = DispatchQueue(label: "com.65zlui.myleaf.memory.log", qos: .utility)
    private let logger = Logger(subsystem: "com.65zlui.myleaf", category: "memory")

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    nonisolated private static func dayStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: date)
    }

    private init() {}

    // MARK: - Lifecycle

    func start() {
        guard !isRunning else { return }
        isRunning = true

        // Give AppKit/SwiftUI a few seconds to finish launching before the
        // first persisted sample, otherwise it records a near-empty process.
        nextLogDate = Date().addingTimeInterval(10)
        sampleNow()

        // Directory scan + JSONL replay are disk I/O; keep them off launch.
        Task.detached(priority: .utility) {
            Self.prepareLogDirectory()
            let persisted = Self.loadRecentHistory()
            guard !persisted.isEmpty else { return }
            await MainActor.run {
                let merged = (persisted + self.history)
                    .sorted { $0.timestamp < $1.timestamp }
                self.history = Array(merged.suffix(self.maxHistoryCount))
            }
        }

        let timer = DispatchSource.makeTimerSource(queue: sampleQueue)
        timer.schedule(
            deadline: .now() + sampleInterval,
            repeating: sampleInterval,
            leeway: .milliseconds(500)
        )
        timer.setEventHandler { [weak self] in
            let sample = Self.capture()
            Task { @MainActor [weak self] in
                self?.apply(sample)
            }
        }
        timer.resume()
        self.timer = timer

        let pressureSource = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: sampleQueue
        )
        pressureSource.setEventHandler { [weak self, weak pressureSource] in
            guard let pressureSource else { return }
            let event = pressureSource.data
            let critical = event.contains(.critical)
            DispatchQueue.global(qos: .utility).async {
                BuildLogStore.trim(keeping: critical ? 5 : 10)
                PDFCache.prune(keeping: critical ? 1 : 2)
                _ = malloc_zone_pressure_relief(nil, 0)
            }
            Task { @MainActor [weak self] in
                self?.notifyMemoryPressure(critical: critical)
            }
        }
        pressureSource.resume()
        memoryPressureSource = pressureSource

        logger.info("Memory monitor started")
    }

    func stop() {
        timer?.cancel()
        timer = nil
        memoryPressureSource?.setEventHandler { }
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
        isRunning = false
        logger.info("Memory monitor stopped")
    }

    private func notifyMemoryPressure(critical: Bool) {
        logger.warning("Memory pressure \(critical ? "critical" : "warning", privacy: .public)")
        NotificationCenter.default.post(
            name: .myleafMemoryPressure,
            object: nil,
            userInfo: ["critical": critical]
        )
    }

    /// Asks the system allocator to return unused freed pages after releasing
    /// large buffers (e.g. closing a PDF reader or document tab).
    nonisolated static func releaseTransientMemory() {
        DispatchQueue.global(qos: .utility).async {
            _ = malloc_zone_pressure_relief(nil, 0)
        }
    }

    /// Takes a reading immediately (used by the Diagnostics panel and tests).
    func sampleNow() {
        apply(Self.capture())
    }

    // MARK: - Sampling

    private func apply(_ sample: MemorySample) {
        // task_info can fail transiently and return a zeroed struct; ignoring
        // those samples keeps the chart from dipping to 0.
        guard sample.physicalFootprint > 0 else { return }

        currentFootprint = sample.physicalFootprint
        peakFootprint = max(peakFootprint, sample.physicalFootprint)
        residentSize = sample.residentSize
        virtualSize = sample.virtualSize
        lastSampleDate = sample.timestamp
        sampleCount += 1

        history.append(sample)
        if history.count > maxHistoryCount {
            history.removeFirst(history.count - maxHistoryCount)
        }

        let previousStatus = jitterMetrics.status
        let updatedJitter = Self.computeJitter(
            from: Array(history.suffix(Self.jitterWindowSize)),
            spikeThresholdBytes: Self.spikeThresholdBytes,
            leakDriftThresholdBytesPerMinute: Self.leakDriftThresholdBytesPerMinute
        )
        jitterMetrics = updatedJitter

        if updatedJitter.lastDeltaBytes >= Int64(Self.spikeThresholdBytes) {
            let deltaMB = Double(updatedJitter.lastDeltaBytes) / 1_048_576
            logger.warning("Memory spike detected: +\(deltaMB, format: .fixed(precision: 1)) MB")
        }
        if updatedJitter.status == .suspectedLeak && previousStatus != .suspectedLeak {
            let driftMB = updatedJitter.driftBytesPerMinute / 1_048_576
            logger.warning("Sustained memory drift detected: +\(driftMB, format: .fixed(precision: 1)) MB/min")
        }

        if sample.timestamp >= nextLogDate {
            nextLogDate = sample.timestamp.addingTimeInterval(logInterval)
            writeLog(sample)
        }
    }

    /// Computes sample-to-sample jitter, spike count, range, and drift slope.
    nonisolated static func computeJitter(
        from samples: [MemorySample],
        spikeThresholdBytes: UInt64 = spikeThresholdBytes,
        leakDriftThresholdBytesPerMinute: Double = leakDriftThresholdBytesPerMinute
    ) -> MemoryJitterMetrics {
        guard samples.count >= 2 else {
            return MemoryJitterMetrics()
        }

        var minFootprint = UInt64.max
        var maxFootprint: UInt64 = 0
        var sumAbsDelta: UInt64 = 0
        var maxJump: UInt64 = 0
        var spikeCount = 0
        var lastDelta: Int64 = 0
        var risingPairs = 0

        for index in 0..<samples.count {
            let fp = samples[index].physicalFootprint
            minFootprint = min(minFootprint, fp)
            maxFootprint = max(maxFootprint, fp)

            if index > 0 {
                let prev = samples[index - 1].physicalFootprint
                let delta = Int64(bitPattern: fp) &- Int64(bitPattern: prev)
                lastDelta = delta
                let absDelta = delta >= 0 ? UInt64(delta) : UInt64(-(delta + 1)) + 1
                sumAbsDelta &+= absDelta

                if delta > 0 {
                    risingPairs += 1
                    let jump = UInt64(delta)
                    maxJump = max(maxJump, jump)
                    if jump >= spikeThresholdBytes {
                        spikeCount += 1
                    }
                }
            }
        }

        let pairCount = samples.count - 1
        let meanAbsDelta = sumAbsDelta / UInt64(pairCount)
        let windowRange = maxFootprint >= minFootprint ? (maxFootprint - minFootprint) : 0

        let elapsedSeconds = samples.last!.timestamp.timeIntervalSince(samples.first!.timestamp)
        let netDelta = Double(samples.last!.physicalFootprint) - Double(samples.first!.physicalFootprint)
        let driftPerMinute = elapsedSeconds > 0 ? (netDelta / elapsedSeconds) * 60.0 : 0

        let risingRatio = Double(risingPairs) / Double(pairCount)
        let status: MemoryJitterMetrics.Status
        if samples.count >= 10 && driftPerMinute >= leakDriftThresholdBytesPerMinute && risingRatio >= 0.7 {
            status = .suspectedLeak
        } else if spikeCount >= 2 || meanAbsDelta >= spikeThresholdBytes / 2 {
            status = .jittering
        } else {
            status = .stable
        }

        return MemoryJitterMetrics(
            lastDeltaBytes: lastDelta,
            maxJumpBytes: maxJump,
            windowRangeBytes: windowRange,
            meanAbsDeltaBytes: meanAbsDelta,
            spikeCount: spikeCount,
            driftBytesPerMinute: driftPerMinute,
            status: status
        )
    }

    nonisolated private static func capture() -> MemorySample {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
        )

        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return MemorySample(
                timestamp: Date(),
                physicalFootprint: 0,
                residentSize: 0,
                virtualSize: 0
            )
        }

        return MemorySample(
            timestamp: Date(),
            physicalFootprint: UInt64(info.phys_footprint),
            residentSize: UInt64(info.resident_size),
            virtualSize: UInt64(info.virtual_size)
        )
    }

    // MARK: - Persistence

    nonisolated private static var logDirectory: URL {
        AppPaths.logsDirectory
    }

    /// Seeds the chart with today's persisted samples after a relaunch.
    nonisolated private static func loadRecentHistory(limit: Int = 120) -> [MemorySample] {
        let url = logDirectory
            .appendingPathComponent("memory-\(dayStamp(Date())).jsonl")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return text
            .split(separator: "\n")
            .suffix(limit)
            .compactMap { line in
                try? decoder.decode(MemorySample.self, from: Data(line.utf8))
            }
            .filter { $0.physicalFootprint > 0 }
    }

    nonisolated private static func prepareLogDirectory() {
        let fm = FileManager.default
        try? fm.createDirectory(at: logDirectory, withIntermediateDirectories: true)

        guard let files = try? fm.contentsOfDirectory(
            at: logDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let memoryLogs = files
            .filter { $0.lastPathComponent.hasPrefix("memory-") && $0.pathExtension == "jsonl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for url in memoryLogs.dropLast(maxLogDays) {
            try? fm.removeItem(at: url)
        }
    }

    private func writeLog(_ sample: MemorySample) {
        let url = Self.logDirectory
            .appendingPathComponent("memory-\(Self.dayStamp(sample.timestamp)).jsonl")
        logFileURL = url

        guard var line = try? Self.encoder.encode(sample) else { return }
        line.append(0x0A)

        logQueue.async {
            let fm = FileManager.default
            if !fm.fileExists(atPath: url.path) {
                fm.createFile(atPath: url.path, contents: nil)
            }
            guard let handle = try? FileHandle(forWritingTo: url) else { return }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        }
    }
}

extension Notification.Name {
    static let myleafMemoryPressure = Notification.Name("com.65zlui.myleaf.memoryPressure")
}
