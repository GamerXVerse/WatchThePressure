import FirebaseAuth
import FirebaseCore
import FirebaseFunctions
import SwiftUI

/// Stateless educational requests: no app profile, readings, or forecasts are sent.
struct EducationChatView: View {
    let uid: String
    @State private var draft = ""
    @State private var consent = false
    @State private var exchanges: [Exchange] = []
    @State private var sending = false
    @State private var error: String?
    @State private var sendTask: Task<Void, Never>?
    private let prompts = ["What is the DASH eating plan?", "How can activity help?",
                           "How do I measure blood pressure at home?"]

    private struct Exchange: Identifiable {
        let id = UUID()
        let question: String
        let text: String
        let source: URL?
    }

    var body: some View {
        List {
            Section {
                SectionHeading(title: "Blood pressure education",
                               detail: "General information only. This chat cannot interpret your readings, advise on medication, or assess an emergency.")
                Text("For a medical emergency, use your local emergency services.")
                Toggle("Share my question with Groq", isOn: $consent)
                Text("Only the text you submit is sent for topic matching. Don’t include names, personal readings, or medical details.")
                    .font(.footnote).foregroundStyle(AppTheme.secondary)
            }
            Section("Suggested questions") {
                ForEach(prompts, id: \.self) { prompt in
                    Button(prompt) { draft = prompt }
                }.disabled(sending)
            }
            ForEach(exchanges) { exchange in
                Section {
                    Text(exchange.question).font(.headline)
                    Text(exchange.text)
                    if let source = exchange.source { Link("American Heart Association source", destination: source) }
                }
            }
            Section("Ask a general question") {
                TextField("For example, what is DASH?", text: $draft, axis: .vertical)
                    .lineLimit(2...4)
                Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                    .disabled(!consent || sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.utf16.count > 300)
                if sending { ProgressView("Finding a topic…") }
                if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.secondary) }
            }
        }
        .navigationTitle("Guidance Chat")
        .onDisappear { sendTask?.cancel() }
    }

    private static var vercelEndpoint: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "GuidanceEndpoint") as? String,
              let url = URL(string: value), url.scheme == "https",
              let host = url.host, host.hasSuffix(".vercel.app"),
              url.user == nil, url.password == nil, url.port == nil,
              url.query == nil, url.fragment == nil, url.path == "/api/guidance" else { return nil }
        return url
    }

    private func send() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard consent, !sending, (1...300).contains(question.utf16.count) else { return }
        sending = true
        error = nil
        sendTask = Task {
            defer { sending = false }
            do {
                guard let app = FirebaseApp.app(), Auth.auth(app: app).currentUser?.uid == uid else {
                    error = "Guidance is unavailable in this session."
                    return
                }
                let data: [String: Any]
                if let endpoint = Self.vercelEndpoint {
                    guard let user = Auth.auth(app: app).currentUser else { return }
                    let token = try await user.getIDToken()
                    var request = URLRequest(url: endpoint)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 20
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    request.httpBody = try JSONEncoder().encode(["question": question])
                    let (body, response) = try await URLSession.shared.data(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw URLError(.badServerResponse)
                    }
                    if http.statusCode == 429 {
                        error = "Guidance is busy. Please wait a few minutes and try again."
                        return
                    }
                    guard http.statusCode == 200, body.count <= 8192,
                          let decoded = try JSONSerialization.jsonObject(with: body) as? [String: Any] else {
                        throw URLError(.badServerResponse)
                    }
                    data = decoded
                } else {
                    let response = try await Functions.functions(app: app, region: "us-central1")
                        .httpsCallable("bloodPressureEducation").call(["question": question])
                    guard let decoded = response.data as? [String: Any] else {
                        throw URLError(.badServerResponse)
                    }
                    data = decoded
                }
                try Task.checkCancellation()
                guard Auth.auth(app: app).currentUser?.uid == uid,
                      let text = data["text"] as? String,
                      !text.isEmpty, text.count <= 600 else {
                    error = "The guidance response couldn't be loaded."
                    return
                }
                let url = (data["source"] as? String).flatMap { URL(string: $0) }
                let source = url.flatMap {
                    $0.scheme == "https" && ["www.heart.org", "professional.heart.org"].contains($0.host ?? "") ? $0 : nil
                }
                if exchanges.count == 8 { exchanges.removeFirst() }
                exchanges.append(Exchange(question: question, text: text, source: source))
                if draft.trimmingCharacters(in: .whitespacesAndNewlines) == question { draft = "" }
            } catch {
                if !Task.isCancelled { self.error = "Guidance is unavailable right now. Try again later." }
            }
        }
    }
}
