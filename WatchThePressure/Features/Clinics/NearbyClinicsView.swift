import CoreLocation
import MapKit
import Observation
import SwiftUI

@Observable
final class ClinicLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var pending = false
    private(set) var isLocating = false
    private(set) var location: CLLocation?
    private(set) var locationRevision = 0
    var isAuthorized: Bool {
        manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }
    private(set) var message: String?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func locate() {
        message = nil
        pending = true
        isLocating = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: finish("Location is unavailable. Search by city or ZIP code instead.")
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard pending else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        case .denied, .restricted: finish("Location access is off. Search by city or ZIP code instead.")
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard pending else { return }
        guard let last = locations.last, last.horizontalAccuracy >= 0 else {
            finish("Couldn't get your location. Search by city or ZIP code instead.")
            return
        }
        location = last
        locationRevision += 1
        finish(nil)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        if pending { finish("Couldn't get your location. Search by city or ZIP code instead.") }
    }

    private func finish(_ message: String?) {
        pending = false
        isLocating = false
        self.message = message
    }
}

struct NearbyClinicsView: View {
    @State private var location = ClinicLocation()
    @State private var area = ""
    @State private var request: Search?
    @State private var position: MapCameraPosition = .automatic
    @State private var results: [Clinic] = []
    @State private var busy = false
    @State private var message: String?
    @State private var searched = false
    @State private var asksToCall = false
    @Environment(\.openURL) private var openURL
    @FocusState private var editing: Bool

    private struct Search: Identifiable, Equatable {
        let id = UUID()
        let area: String
        let coordinate: CLLocationCoordinate2D?
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    }

    private struct Clinic: Identifiable {
        let id = UUID()
        let item: MKMapItem
        var name: String { item.name ?? "Clinic" }
        var coordinate: CLLocationCoordinate2D { item.location.coordinate }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionHeading(title: "Find care nearby",
                               detail: "Look up clinics in Apple Maps. Contact a clinic to confirm hours and services.")
                DisclosureGroup("Emergency help") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("If you believe you’re experiencing a medical emergency in the U.S., call 911. This is separate from example readings. The clinic finder does not contact providers or emergency services.")
                            .font(.subheadline).foregroundStyle(AppTheme.secondary)
                        Button("Call 911 (U.S.)", role: .destructive) { asksToCall = true }
                        if let guidance = URL(string: "https://www.heart.org/en/health-topics/high-blood-pressure/understanding-blood-pressure-readings/when-to-call-911-for-high-blood-pressure") {
                            Link("American Heart Association emergency guidance", destination: guidance)
                        }
                    }.padding(.top, 8)
                }
                VStack(alignment: .leading, spacing: 12) {
                    TextField("City or ZIP code", text: $area)
                        .textFieldStyle(.roundedBorder).submitLabel(.search)
                        .focused($editing).onSubmit(searchArea)
                    Button("Search clinics", action: searchArea).buttonStyle(.borderedProminent)
                        .disabled(location.isLocating || area.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Use my location", systemImage: "location") {
                        editing = false
                        location.locate()
                    }.disabled(location.isLocating)
                }
                if let note = location.message { Text(note).font(.footnote).foregroundStyle(AppTheme.secondary) }
                if busy || location.isLocating { ProgressView("Finding nearby clinics…") }
                if let message { AppErrorView(title: "Clinic search unavailable", message: message) }
                if searched && results.isEmpty && message == nil && !busy {
                    AppEmptyState(title: "No clinics found", symbol: "map",
                                  message: "Try a nearby city or a different ZIP code.")
                }
                if !results.isEmpty {
                    Map(position: $position) {
                        ForEach(results) { clinic in
                            Marker(clinic.name, systemImage: "cross.case.fill", coordinate: clinic.coordinate)
                        }
                    }.frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("Map of clinic results")
                    ForEach(results) { clinic in
                        Button {
                            clinic.item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
                        } label: {
                            Label(clinic.name, systemImage: "arrow.turn.up.right")
                                .frame(minHeight: 44, alignment: .leading)
                        }.accessibilityHint("Opens directions in Apple Maps")
                    }
                }
            }.padding(AppTheme.pagePadding).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .navigationTitle("Nearby Clinics")
        .background(AppTheme.canvas)
        .confirmationDialog("Call U.S. emergency services?", isPresented: $asksToCall, titleVisibility: .visible) {
            Button("Call 911", role: .destructive) {
                if let phone = URL(string: "tel:911") { openURL(phone) }
            }
        }
        .onAppear {
            if request == nil, location.isAuthorized, !location.isLocating { location.locate() }
        }
        .onChange(of: location.locationRevision) {
            if let found = location.location { request = Search(area: "", coordinate: found.coordinate) }
        }
        .task(id: request?.id) {
            guard let request else { return }
            await runSearch(request)
        }
    }

    private func searchArea() {
        let query = area.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !location.isLocating else { return }
        editing = false
        request = Search(area: query, coordinate: nil)
    }

    private func runSearch(_ search: Search) async {
        busy = true
        searched = false
        results = []
        message = nil
        defer { if request == search { busy = false } }
        let lookup = MKLocalSearch.Request()
        lookup.resultTypes = .pointOfInterest
        if let coordinate = search.coordinate {
            lookup.naturalLanguageQuery = "Medical clinics"
            lookup.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
        } else {
            lookup.naturalLanguageQuery = "Medical clinics near \(search.area)"
        }
        do {
            let response = try await MKLocalSearch(request: lookup).start()
            guard !Task.isCancelled, request == search else { return }
            let items: [MKMapItem]
            if let coordinate = search.coordinate {
                let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                items = response.mapItems.sorted {
                    $0.location.distance(from: origin) < $1.location.distance(from: origin)
                }
            } else {
                items = response.mapItems
            }
            results = items.prefix(15).map { Clinic(item: $0) }
            if !results.isEmpty { position = .region(response.boundingRegion) }
            searched = true
        } catch {
            guard !Task.isCancelled, request == search else { return }
            if (error as? MKError)?.code == .placemarkNotFound {
                searched = true
            } else {
                message = "Check your connection or try a different location."
            }
        }
    }
}
