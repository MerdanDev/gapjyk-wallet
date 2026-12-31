//
//  ChartWidget.swift
//  WalletWidget
//
//  Home-screen widgets showing a picture the app draws (`WidgetService` on the
//  Dart side) and saves in the App Group: a month's expenses in three kinds of
//  chart, and the state of the budgets. A tap opens the app.
//

import SwiftUI
import WidgetKit

struct PictureEntry: TimelineEntry {
    let date: Date
    let title: String
    /// Nil on the budget widget, which has no totals.
    let income: String?
    let expense: String?
    let emptyText: String
    let picture: UIImage?
}

struct PictureProvider: TimelineProvider {
    // The keys of the values the app saves.
    let titleKey: String
    let imageKey: String
    let emptyKey: String
    var showsTotals = true

    private func load() -> PictureEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let text = { (key: String) in defaults?.string(forKey: key) }
        return PictureEntry(
            date: Date(),
            title: text(titleKey) ?? "",
            income: showsTotals ? text("chart_income") ?? "—" : nil,
            expense: showsTotals ? text("chart_expense") ?? "—" : nil,
            emptyText: text(emptyKey) ?? "—",
            picture: text(imageKey).flatMap { UIImage(contentsOfFile: $0) }
        )
    }

    func placeholder(in context: Context) -> PictureEntry {
        PictureEntry(date: Date(), title: "", income: nil, expense: nil, emptyText: "—", picture: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PictureEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PictureEntry>) -> Void) {
        // The app reloads this whenever something shown changes.
        completion(Timeline(entries: [load()], policy: .never))
    }
}

struct PictureWidgetView: View {
    var entry: PictureEntry

    private let expenseColor = Color(red: 0.898, green: 0.224, blue: 0.208)
    private let incomeColor = Color(red: 0.180, green: 0.490, blue: 0.196)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(entry.title).foregroundColor(.secondary)
                Spacer(minLength: 0)
                if let income = entry.income, let expense = entry.expense {
                    Label(income, systemImage: "arrow.up").foregroundColor(incomeColor)
                    Label(expense, systemImage: "arrow.down").foregroundColor(expenseColor)
                }
            }
            .font(.system(size: 12))
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            Group {
                if let picture = entry.picture {
                    Image(uiImage: picture).resizable().scaledToFit()
                } else {
                    Text(entry.emptyText)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(14)
        .widgetBackgroundCompat()
    }
}

// Each `kind` must match its name in `WidgetService` on the Dart side.

private func expenseChart(kind: String, image: String, name: LocalizedStringKey)
    -> some WidgetConfiguration
{
    StaticConfiguration(
        kind: kind,
        provider: PictureProvider(titleKey: "chart_title", imageKey: image, emptyKey: "chart_empty")
    ) { PictureWidgetView(entry: $0) }
    .configurationDisplayName(name)
    .description("A month's expenses by category.")
    .supportedFamilies([.systemMedium, .systemLarge])
}

struct ChartWidget: Widget {
    var body: some WidgetConfiguration {
        expenseChart(kind: "ChartWidget", image: "chart_image_treemap", name: "Expenses: treemap")
    }
}

struct DonutWidget: Widget {
    var body: some WidgetConfiguration {
        expenseChart(kind: "DonutWidget", image: "chart_image_donut", name: "Expenses: donut")
    }
}

struct BarsWidget: Widget {
    var body: some WidgetConfiguration {
        expenseChart(kind: "BarsWidget", image: "chart_image_bars", name: "Expenses: bars")
    }
}

struct BudgetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "BudgetWidget",
            provider: PictureProvider(
                titleKey: "budget_title", imageKey: "budget_image", emptyKey: "budget_empty",
                showsTotals: false
            )
        ) { PictureWidgetView(entry: $0) }
        .configurationDisplayName("Budget status")
        .description("How much of each budget this month has used.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
