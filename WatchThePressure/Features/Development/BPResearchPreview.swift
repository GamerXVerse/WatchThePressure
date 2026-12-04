import SwiftUI

struct BPResearchPreview: View {
    let measurement: Measurement
    @State private var outcome: Outcome?
    private enum Outcome {
        case classified(BPResearchCategory), invalid, unavailable
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "XGBoost research preview",
                           detail: "Simulated readings only · example age \(BPResearchClassifier.exampleAge)")
            switch outcome {
            case .classified(let category):
                Text("Dataset category: \(category.rawValue.capitalized)")
                    .font(.headline).accessibilityIdentifier("research.bp.category")
            case .invalid:
                Text("This sample lacks valid pressure inputs for the preview.")
            case .unavailable:
                Text("The research model is unavailable.")
            case nil:
                ProgressView("Evaluating example…")
            }
            Text("This category reproduces training labels. It does not assess health or send alerts.")
                .font(.footnote).foregroundStyle(AppTheme.secondary)
        }
        .task(id: measurement.id) {
            outcome = nil
            let sample = measurement
            let result = await Task.detached(priority: .userInitiated) {
                do {
                    return Outcome.classified(try BPResearchClassifier.loadBundled().classify(sample))
                } catch BPResearchError.invalidMeasurement {
                    return Outcome.invalid
                } catch {
                    return Outcome.unavailable
                }
            }.value
            if !Task.isCancelled { outcome = result }
        }
    }
}
