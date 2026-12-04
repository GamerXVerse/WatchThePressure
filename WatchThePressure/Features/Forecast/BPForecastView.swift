import SwiftUI

struct BPForecastView: View {
    let uid: String
    let recording: ExampleRecording
    @State private var model: BPForecast?
    @State private var outcome: Outcome?

    private struct Outcome {
        let input: BPForecast.Input
        let predicted: [Int]?
    }

    var body: some View {
        let input = BPForecast.Input(measurements: recording.readings.map(\.measurement))
        List {
            Section {
                SectionHeading(title: "Five-day blood pressure forecast",
                               detail: "Estimates the daily median five days after the latest example reading in your recording.")
            }
            Section {
                Button("Run Forecast", systemImage: "chart.line.uptrend.xyaxis") {
                    if let input { run(input) }
                }
                .disabled(input == nil)
                if let input {
                    LabeledContent("Latest input", value: formatted([input.latest.systolic, input.latest.diastolic]))
                        .accessibilityIdentifier("forecast.latest")
                    if let outcome, outcome.input == input {
                        if let predicted = outcome.predicted {
                            let forecast = predicted.map { $0.formatted() }.joined(separator: " / ")
                            LabeledContent("Forecast in 5 days", value: "\(forecast) mmHg")
                                .accessibilityIdentifier("forecast.predicted")
                        } else {
                            Text("The forecast couldn't be calculated. Try again.")
                        }
                    }
                } else {
                    Text("Start a recording on Home to get a reading for the forecast.")
                        .foregroundStyle(AppTheme.secondary)
                }
            } header: {
                Text("Current recording")
            } footer: {
                if let input {
                    if input.observedDays < 3 {
                        Text("This example recording has less history than the model was evaluated with. The model uses the median reading for each day.")
                    } else {
                        Text("The model uses the median reading for each day.")
                    }
                }
            }
            if let evaluation = model?.evaluation {
                Section("Study evaluation · \(evaluation.windows) later readings") {
                    Text("Mean absolute error · systolic / diastolic")
                        .font(.footnote).foregroundStyle(AppTheme.secondary)
                    metricRow("XGBoost (before rounding)", values: evaluation.mae_mmHg["xgboost"])
                    metricRow("Latest reading", values: evaluation.mae_mmHg["persistence"])
                    metricRow("Trailing 7-day mean", values: evaluation.mae_mmHg["trailing_mean_7d"])
                    Text("One participant is not enough to validate personal forecasts. These results don’t trigger alerts.")
                        .font(.footnote).foregroundStyle(AppTheme.secondary)
                }
            }
            Section("Learn about blood pressure") {
                NavigationLink {
                    EducationChatView(uid: uid)
                } label: {
                    Label("Guidance Chat", systemImage: "bubble.left.and.bubble.right")
                }
            }
        }
        .navigationTitle("Forecast")
        .task { if model == nil { model = try? BPForecast.load() } }
    }

    private func run(_ input: BPForecast.Input) {
        do {
            let model = try self.model ?? BPForecast.load()
            self.model = model
            outcome = Outcome(input: input, predicted: try model.predict(input))
        } catch {
            outcome = Outcome(input: input, predicted: nil)
        }
    }

    @ViewBuilder private func metricRow(_ label: String, values: [Double]?) -> some View {
        if let values, values.count == 2 {
            LabeledContent(label, value: formatted(values))
        }
    }

    private func formatted<T: BinaryFloatingPoint>(_ values: [T]) -> String {
        values.map { Double($0).formatted(.number.precision(.fractionLength(0...1))) }
            .joined(separator: " / ") + " mmHg"
    }
}
