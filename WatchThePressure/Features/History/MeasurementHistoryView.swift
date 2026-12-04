import SwiftUI

struct MeasurementHistoryView: View {
    @ObservedObject var model: DashboardViewModel
    @ObservedObject private var pager: MeasurementHistoryViewModel
    init(model: DashboardViewModel) {
        self.model = model
        self.pager = model.history
    }
    private var records: [Measurement] { pager.page?.measurements ?? model.measurements }
    private var cursor: MeasurementCursor? { pager.page?.nextCursor ?? model.feed?.nextCursor }
    private var hasMore: Bool { pager.page?.hasMore ?? model.feed?.hasMore ?? false }
    private var days: [Date] {
        Set(records.map { Calendar.current.startOfDay(for: $0.timestamp) }).sorted(by: >)
    }
    var body: some View {
        List {
            Section {
                if model.isLoading && records.isEmpty { MeasurementLoadingView() }
                MeasurementFeedStatusView(model: model)
            }.listRowBackground(Color.clear)
            if pager.page == nil, records.isEmpty, let feed = model.feed, !feed.isFromCache,
               feed.invalidCount == 0, feed.pendingCount == 0, model.loadError == nil {
                AppEmptyState(title: "No measurements yet", symbol: "clock",
                              message: "Any previously saved readings will appear here.")
                    .accessibilityIdentifier("history.empty")
            }
            if let error = pager.errorMessage { AppErrorView(title: "Older measurements couldn’t be loaded", message: error) }
            if let page = pager.page {
                Section {
                    Text("Older measurements").font(.headline)
                    if page.invalidCount > 0 { Text("\(page.invalidCount) invalid record(s) could not be displayed.") }
                    Button("Back to latest measurements") { pager.reset() }
                    if records.isEmpty && !page.hasMore { Text("End of history.") }
                }
            }
            ForEach(days, id: \.self) { day in
                Section(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) {
                    ForEach(records.filter { Calendar.current.isDate($0.timestamp, inSameDayAs: day) }) { measurement in
                        NavigationLink {
                            MeasurementDetailView(measurement: measurement)
                        } label: { MeasurementSummaryView(measurement: measurement) }
                    }
                }
            }
            Section {
                if pager.isLoading { ProgressView("Loading older measurements…") }
                if hasMore, let cursor {
                    Button(pager.errorMessage == nil ? "Load older measurements" : "Retry older measurements") {
                        Task { await pager.loadOlder(after: cursor) }
                    }.disabled(pager.isLoading || model.feed?.isFromCache != false)
                }
                Text(pager.page == nil ? "Your latest saved observations, newest first." : "Return to latest to see newly saved observations.")
                    .font(.footnote).foregroundStyle(AppTheme.secondary)
            }
        }
        .scrollContentBackground(.hidden).background(AppTheme.canvas)
        .navigationTitle("History")
    }
}
