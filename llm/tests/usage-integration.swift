import Foundation

@main struct UsageIntegrationCheck {
    static func main() {
        var record = UsageRecord(id: UUID(), kind: .chat, route: "USB", startedAt: Date())
        let samples = [
            UsageSample(uptime: 20, cpuC: 50, gpuC: 48, ramMiB: 1024, watts: 10),
            UsageSample(uptime: 21, cpuC: 48, gpuC: 51, ramMiB: 2048, watts: 20),
            UsageSample(uptime: 22, cpuC: nil, gpuC: nil, ramMiB: nil, watts: nil),
            UsageSample(uptime: 23, cpuC: 46, gpuC: 47, ramMiB: 1000, watts: 16),
            UsageSample(uptime: 40, cpuC: 46, gpuC: 47, ramMiB: 1000, watts: 16),
            UsageSample(uptime: 42, cpuC: 46, gpuC: 48, ramMiB: 1000, watts: 22)
        ]
        var last: UsageSample?
        for sample in samples {
            record.observe(sample, after: last)
            last = sample
        }
        precondition(record.peakCPUC == 50 && record.peakGPUC == 51 && record.peakRAMMiB == 2048)
        precondition(record.peakWatts == 22 && record.sampleCount == 6)
        precondition(record.powerObservedSeconds == 3)
        // First pair: 15 J. Last pair: 38 J. Missing and widely spaced pairs contribute nothing.
        precondition(abs(record.energyWh! * 3600 - 53) < 1e-9)
        precondition(abs(record.averageWatts! - 53.0 / 3) < 1e-9)
        var short = UsageRecord(id: UUID(), kind: .search, route: "USB", startedAt: Date())
        short.observe(samples[0], after: nil)
        precondition(short.energyWh == nil && short.averageWatts == nil && short.peakWatts == 10)
        print("사용 기록의 단위, 최고값, 시간 가중 평균, 미관측 구간 처리 통과")
    }
}
