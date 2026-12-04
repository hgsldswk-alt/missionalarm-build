import Charts
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct WakeHistoryView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @EnvironmentObject private var model: AppModel
    @State private var showingFullHistory = false
    @State private var showingCharts = false
    @State private var chartPreview = false
    @State private var exporting = false
    @State private var exportDocument: HistoryCSV?
    @State private var exportPreview = false
    @State private var exportError = false
    let close: () -> Void

    private var history: WakeHistory { engine.ledger.history }
    private var chartVisible: Bool { showingCharts && (chartPreview || model.hasPro) }
    private var visibleRecords: [WakeRecord] {
        let records = model.hasPro || showingFullHistory ? history.records
            : history.recent(at: .now, days: Entitlement.freeHistoryDays, timeZone: .current)
        return records.sorted { $0.time > $1.time }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L.t("早起记录"), close: close)
                if !history.records.isEmpty {
                    controls
                }
                if chartVisible { chart }
                if visibleRecords.isEmpty {
                    Label(L.t("暂无记录"), systemImage: "sunrise").alarmCard()
                }
                LazyVStack(spacing: 8) {
                    ForEach(visibleRecords) { record in
                        Label(record.time.formatted(date: .abbreviated, time: .shortened),
                              systemImage: "checkmark.circle")
                            .alarmCard()
                    }
                }
                if exportError { Text(L.t("导出失败，请重试")).foregroundStyle(Palette.danger) }
            }
            .padding(22)
        }
        .fileExporter(isPresented: $exporting, document: exportDocument,
                      contentType: .commaSeparatedText, defaultFilename: "wake-history") { result in
            switch result {
            case .success:
                if exportPreview { model.usePreview(.export) }
            case .failure:
                exportError = true
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.hasPro && !showingFullHistory {
                Button {
                    model.access(.fullHistory) { preview in
                        showingFullHistory = true
                        if preview { model.usePreview(.fullHistory) }
                    }
                } label: {
                    Label(L.t("查看完整历史"), systemImage: "calendar")
                }
                .accessibilityIdentifier("fullWakeHistory")
            }
            Button {
                if chartVisible { showingCharts = false }
                else {
                    model.access(.charts) { preview in
                        chartPreview = preview
                        showingCharts = true
                        if preview { model.usePreview(.charts) }
                    }
                }
            } label: {
                Label(L.t(chartVisible ? "收起图表" : "查看打卡图表"), systemImage: "chart.bar")
            }
            Button {
                model.access(.export) { preview in
                    exportError = false
                    exportPreview = preview
                    exportDocument = HistoryCSV(records: history.records)
                    exporting = true
                }
            } label: {
                Label(L.t("导出 CSV"), systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("exportWakeHistory")
        }
        .font(.subheadline.weight(.semibold))
        .alarmCard()
    }

    private var chart: some View {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let calendar = Calendar.autoupdatingCurrent
        let counts = Dictionary(grouping: Set(visibleRecords.map(\.day))) {
            let month = utc.dateComponents([.year, .month], from: $0)
            return calendar.date(from: month) ?? $0
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text(L.t("每月打卡天数")).font(.headline)
            Chart(counts.keys.sorted(), id: \.self) { month in
                BarMark(x: .value(L.t("月份"), month, unit: .month),
                        y: .value(L.t("打卡天数"), counts[month]?.count ?? 0))
                    .foregroundStyle(Palette.accent)
            }
            .frame(height: 150)
        }
        .alarmCard()
    }
}

private struct HistoryCSV: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    private var data: Data

    init(records: [WakeRecord]) {
        let formatter = ISO8601DateFormatter()
        let rows = records.sorted { $0.time < $1.time }.map { record in
            "\(formatter.string(from: record.time)),\(record.timeZoneID)"
        }
        data = Data((["timestamp_utc,time_zone"] + rows).joined(separator: "\r\n").utf8)
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
