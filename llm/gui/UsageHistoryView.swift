import SwiftUI

struct UsageHistoryView: View {
    @ObservedObject var history: UsageHistory

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if !history.storageError.isEmpty {
                    Label("기록 파일 오류 · " + history.storageError, systemImage: "exclamationmark.triangle")
                        .textSelection(.enabled)
                }
                if history.records.isEmpty {
                    ContentUnavailableView("사용 기록이 없습니다", systemImage: "waveform.path.ecg",
                                           description: Text("채팅이나 검색·요약을 실행하면 여기에 AGX 측정값이 남습니다."))
                } else {
                    Text("AGX 전체 사용량 · 약 1초 간격 · 전력은 모듈 6개 레일 합계")
                        .font(.callout).foregroundStyle(.secondary)
                    ForEach(history.records) { record in
                        UsageCard(record: record, csv: history.file(record.id, "csv"))
                    }
                }
            }.padding(24).frame(maxWidth: 840, alignment: .leading).frame(maxWidth: .infinity)
        }.background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct UsageCard: View {
    let record: UsageRecord
    let csv: URL

    private func metric(_ value: Double?, _ unit: String, digits: Int = 1) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(digits))) + " " + unit
    }

    private func field(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).monospacedDigit().textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(record.kind.rawValue).font(.headline)
                Text(record.status.rawValue).foregroundStyle(.secondary)
                Spacer()
                Text(record.startedAt.formatted(date: .abbreviated, time: .standard))
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                field("소요 시간", metric(record.durationSeconds, "초"))
                field("최대 RAM", metric(record.peakRAMMiB.map { $0 / 1024 }, "GiB", digits: 2))
                field("최고 온도 (CPU / GPU)", metric(record.peakCPUC, "°C") + " / " + metric(record.peakGPUC, "°C"))
            }
            HStack {
                field("평균 전력", metric(record.averageWatts, "W"))
                field("최대 전력", metric(record.peakWatts, "W"))
                field("관측 전력량 (추정)", metric(record.energyWh, "Wh", digits: 4))
            }
            if let issue = record.sensorIssue {
                Text(issue).font(.caption).foregroundStyle(.secondary)
            } else if record.sampleCount > 0 && record.peakWatts == nil {
                Text("모듈 전력 센서 값을 읽을 수 없습니다.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text("\(record.route) · 표본 \(record.sampleCount)개 · 전력 관측 \(metric(record.powerObservedSeconds, "초"))")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("기록 파일 보기") {
                    NSWorkspace.shared.activateFileViewerSelecting([csv.deletingPathExtension().appendingPathExtension("json"), csv])
                }.controlSize(.small)
            }
        }.padding(16)
         .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }
}
