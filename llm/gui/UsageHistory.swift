import Foundation
import Combine

enum UsageKind: String, Codable {
    case chat = "채팅", search = "검색·요약", url = "URL 요약"
}

enum UsageStatus: String, Codable {
    case running = "진행 중", completed = "완료", failed = "실패", cancelled = "중단", unfinished = "종료 미확인"
}

struct UsageSample: Decodable {
    let uptime: Double
    let cpuC: Double?
    let gpuC: Double?
    let ramMiB: Double?
    let watts: Double?
}

struct UsageRecord: Codable, Identifiable {
    let id: UUID
    let kind: UsageKind
    let route: String
    let startedAt: Date
    var endedAt: Date?
    var status = UsageStatus.running
    var durationSeconds = 0.0
    var sampleCount = 0
    var peakCPUC: Double?
    var peakGPUC: Double?
    var peakRAMMiB: Double?
    var peakWatts: Double?
    var averageWatts: Double?
    var energyWh: Double?
    var powerObservedSeconds = 0.0
    var sensorIssue: String?

    mutating func observe(_ sample: UsageSample, after previous: UsageSample?) {
        func peak(_ old: Double?, _ current: Double?) -> Double? {
            guard let current else { return old }
            return max(old ?? current, current)
        }
        sampleCount += 1
        peakCPUC = peak(peakCPUC, sample.cpuC)
        peakGPUC = peak(peakGPUC, sample.gpuC)
        peakRAMMiB = peak(peakRAMMiB, sample.ramMiB)
        peakWatts = peak(peakWatts, sample.watts)
        guard let previous, let from = previous.watts, let to = sample.watts else { return }
        let seconds = sample.uptime - previous.uptime
        // Only integrate adjacent observed samples. Gaps and unobserved endpoints stay excluded.
        guard seconds > 0, seconds <= 2.5 else { return }
        powerObservedSeconds += seconds
        let wh = (energyWh ?? 0) + (from + to) / 2 * seconds / 3600
        energyWh = wh
        averageWatts = wh * 3600 / powerObservedSeconds
    }
}

@MainActor
final class UsageHistory: ObservableObject {
    private final class Capture {
        var record: UsageRecord
        let start = ProcessInfo.processInfo.systemUptime
        var previous: UsageSample?
        var csv: FileHandle?
        init(_ record: UsageRecord) { self.record = record }
        var elapsed: Double { ProcessInfo.processInfo.systemUptime - start }
    }

    @Published private(set) var records: [UsageRecord] = []
    @Published private(set) var storageError = ""
    let directory: URL
    private var active: [UUID: Capture] = [:]
    private var sampler: Child?
    private var sampling: Task<Void, Never>?
    private let encoder = JSONEncoder()

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AGX LLM/Usage", isDirectory: true)
        let timestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var value = encoder.singleValueContainer()
            try value.encode(date.formatted(timestamp))
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            if let date = try? timestamp.parse(value) { return date }
            return try Date.ISO8601FormatStyle().parse(value)
        }
        do {
            let files = try FileManager.default.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil)
            records = files.filter { $0.pathExtension == "json" }.compactMap { file in
                guard var record = try? decoder.decode(UsageRecord.self, from: Data(contentsOf: file)) else { return nil }
                if record.status == .running { record.status = .unfinished }
                return record
            }.sorted { $0.startedAt > $1.startedAt }
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            // Created on the first operation.
        } catch { storageError = error.localizedDescription }
    }

    func file(_ id: UUID, _ ext: String) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension(ext)
    }

    private func save(_ run: Capture) {
        if let index = records.firstIndex(where: { $0.id == run.record.id }) {
            records[index] = run.record
        } else { records.insert(run.record, at: 0) }
        do { try encoder.encode(run.record).write(to: file(run.record.id, "json"), options: .atomic) }
        catch { storageError = error.localizedDescription }
    }

    func begin(_ kind: UsageKind, route: Route, sshOptions: [String]) -> UUID {
        let id = UUID()
        let run = Capture(UsageRecord(id: id, kind: kind, route: route.rawValue, startedAt: Date()))
        active[id] = run
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let csv = file(id, "csv")
            try Data("elapsed_s,jetson_uptime_s,cpu_c,gpu_c,ram_mib,module_w\n".utf8).write(to: csv)
            run.csv = try FileHandle(forWritingTo: csv)
            try run.csv?.seekToEnd()
        } catch { storageError = error.localizedDescription }
        save(run)
        if sampler == nil { startSampler(route: route, options: sshOptions) }
        return id
    }

    private func startSampler(route: Route, options: [String]) {
        do {
            guard let script = Bundle.main.url(forResource: "sample-usage", withExtension: "py") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let source = try String(contentsOf: script, encoding: .utf8)
            let command = "exec python3 -u -c '" + source.replacingOccurrences(of: "'", with: "'\\''") + "'"
            let child = try Child("/usr/bin/ssh", options + ["subin@" + route.host, command])
            sampler = child
            sampling = Task {
                for await line in child.lines {
                    guard !Task.isCancelled else { return }
                    if let sample = try? JSONDecoder().decode(UsageSample.self, from: Data(line.utf8)) {
                        observe(sample)
                    }
                }
                guard !Task.isCancelled else { return }
                sampler = nil
                sensorFailed("AGX 센서 연결이 종료되었습니다.")
            }
        } catch { sensorFailed("센서 연결 실패 · " + error.localizedDescription) }
    }

    private func sensorFailed(_ message: String) {
        for run in active.values { run.record.sensorIssue = message; save(run) }
    }

    private func observe(_ sample: UsageSample) {
        for run in active.values {
            run.record.durationSeconds = run.elapsed
            run.record.observe(sample, after: run.previous)
            run.previous = sample
            let values: [Double?] = [run.record.durationSeconds, sample.uptime, sample.cpuC, sample.gpuC, sample.ramMiB, sample.watts]
            let line = values.map { $0.map { String($0) } ?? "" }.joined(separator: ",") + "\n"
            do { try run.csv?.write(contentsOf: Data(line.utf8)) } catch { storageError = error.localizedDescription }
            save(run)
        }
    }

    func finish(_ id: UUID, _ status: UsageStatus) {
        guard let run = active.removeValue(forKey: id) else { return }
        run.record.durationSeconds = run.elapsed
        run.record.endedAt = Date()
        run.record.status = status
        do { try run.csv?.close() } catch { storageError = error.localizedDescription }
        save(run)
        if active.isEmpty {
            sampling?.cancel()
            sampler?.stop()
            sampler = nil
        }
    }

    func finishAll(_ status: UsageStatus) {
        for id in Array(active.keys) { finish(id, status) }
    }
}
