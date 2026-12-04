import SwiftUI

struct DeviceView: View {
    @ObservedObject var model: DashboardViewModel
    @State private var selectedDevice: Device?
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "desktopcomputer").font(.largeTitle).foregroundStyle(AppTheme.accent).accessibilityHidden(true)
                    Text("Develop today. Connect later.").font(.title2.weight(.semibold))
                    Text("The simulator produces development observations. Hardware communication is not configured, so a registered record does not mean connected.")
                        .font(.subheadline).foregroundStyle(AppTheme.secondary)
                }.padding(.vertical, 16)
            }.listRowBackground(Color.clear)
            if model.isDeviceLoading {
                Section { Label("Loading device records…", systemImage: "externaldrive").redacted(reason: .placeholder).accessibilityLabel("Loading device records") }
            }
            if let error = model.deviceError {
                Section { AppErrorView(title: "Devices couldn't be loaded", message: error, retry: { model.retryObservation() }).disabled(model.isSaving) }
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if model.devices.isEmpty && !model.isDeviceLoading && model.deviceError == nil {
                Section {
                    AppEmptyState(title: "No device records yet", symbol: "externaldrive", message: "Your first saved test measurement adds a simulated development device to your account.")
                    Button("Generate Test Measurement") { Task { await model.generateAndSave() } }
                        .buttonStyle(.borderedProminent).tint(AppTheme.action).controlSize(.large)
                        .disabled(model.isSaving).accessibilityIdentifier("device.generate")
                }.listRowBackground(Color.clear)
            }
            if !model.devices.isEmpty {
                Section("Your devices") {
                    ForEach(model.devices) { device in
                        Button { selectedDevice = device } label: {
                            HStack(spacing: 16) {
                                Image(systemName: device.source == .simulated ? "desktopcomputer" : "externaldrive").font(.title2).foregroundStyle(AppTheme.accent)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(device.id == DevelopmentDevice.id ? DevelopmentDevice.displayName : "Device record").font(.headline)
                                    Text("\(device.source == .simulated ? "Simulated" : "Physical label · unverified") · \(device.status == .registered ? "Registered" : "Inactive")")
                                        .font(.subheadline).foregroundStyle(AppTheme.secondary)
                                }
                                Spacer(); Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                            }.padding(.vertical, 8).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("device.record")
                    }
                }
            }
            if let error = model.saveError { Section { AppErrorView(title: "Test measurement couldn't be saved", message: error) } }
            if model.isSaving { Section { ProgressView("Saving a simulated observation…") } }
            Section { Text("No pairing, sensor specifications, battery readings, or live connection are represented in this prototype.").font(.footnote).foregroundStyle(AppTheme.secondary) }
        }
        .scrollContentBackground(.hidden).background(AppTheme.canvas).navigationTitle("Device")
        .sheet(item: $selectedDevice) { device in
            NavigationStack {
                List {
                    Section {
                        Label(device.source == .simulated ? "Simulated device record" : "Physical-labeled record", systemImage: "externaldrive").font(.headline)
                        Text("This record does not verify hardware or indicate an active connection.").font(.subheadline).foregroundStyle(AppTheme.secondary)
                    }
                    Section("Record details") {
                        LabeledContent("Identifier", value: device.deviceId)
                        LabeledContent("Status", value: device.status == .registered ? "Registered" : "Inactive")
                        LabeledContent("Source", value: device.source == .simulated ? "Simulated" : "Physical label · unverified")
                        if let version = device.firmwareVersion { LabeledContent("Firmware", value: version) }
                        if let seen = device.lastSeen { LabeledContent("Last seen", value: seen.formatted()) }
                        LabeledContent("Registered", value: device.createdAt.formatted())
                    }
                }.navigationTitle("Device details").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton() } }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }
}
