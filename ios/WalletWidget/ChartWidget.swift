//
//  ChartWidget.swift
//  WalletWidget
//
//  Home-screen widget: this month's income and expense, and a chart of its
//  expenses. The app draws the chart (`WidgetService` on the Dart side) and
//  saves it as a picture in the App Group. A tap opens the app.
//

import SwiftUI
import WidgetKit

struct ChartEntry: TimelineEntry {
    let date: Date
    let title: String
    let income: String
    let expense: String
    let emptyText: String
    let chart: UIImage?
}

struct ChartProvider: TimelineProvider {
    /// What to show from `date` on: once the month is over, zeros and no chart.
    private func load(at date: Date = Date()) -> ChartEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let isOver = periodEnd(defaults, "chart_end").map { date >= $0 } ?? false
        let path = isOver ? nil : defaults?.string(forKey: "chart_image")
        return ChartEntry(
            date: date,
            title: defaults?.string(forKey: "chart_title") ?? "",
            income: defaults?.string(forKey: isOver ? "zero" : "chart_income") ?? "—",
            expense: defaults?.string(forKey: isOver ? "zero" : "chart_expense") ?? "—",
            emptyText: defaults?.string(forKey: "chart_empty") ?? "—",
            chart: path.flatMap { UIImage(contentsOfFile: $0) }
        )
    }

    func placeholder(in context: Context) -> ChartEntry {
        ChartEntry(date: Date(), title: "", income: "—", expense: "—", emptyText: "—", chart: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ChartEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ChartEntry>) -> Void) {
        var entries = [load()]
        let end = periodEnd(UserDefaults(suiteName: appGroupId), "chart_end")
        if let end, end > Date() { entries.append(load(at: end)) }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct ChartWidgetEntryView: View {
    var entry: ChartEntry

    private let expenseColor = Color(red: 0.898, green: 0.224, blue: 0.208)
    private let incomeColor = Color(red: 0.180, green: 0.490, blue: 0.196)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(entry.title).foregroundColor(.secondary)
                Spacer(minLength: 0)
                Label(entry.income, systemImage: "arrow.up").foregroundColor(incomeColor)
                Label(entry.expense, systemImage: "arrow.down").foregroundColor(expenseColor)
            }
            .font(.system(size: 12))
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            Group {
                if let chart = entry.chart {
                    Image(uiImage: chart).resizable().scaledToFit()
                } else {
                    Text(entry.emptyText)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(14)
        .widgetBackgroundCompat()
    }
}

struct ChartWidget: Widget {
    // Must match `WidgetService._iOSChartWidgetName` on the Dart side.
    let kind: String = "ChartWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ChartProvider()) { entry in
            ChartWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Expenses")
        .description("This month's expenses by category.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
