import AppKit
import SwiftUI

// Pro in the panel: what Pro is and how to get it, the license entry, the locked states and the schedule.
// Same look as the rest of Settings: 11 pt rows, section titles, dividers; no cards or accent strips.

/// A short row for a Pro feature that is locked: says what it is and opens the Pro page.
struct ProLockedRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Get Pro") { NSWorkspace.shared.open(ProAccess.purchaseURL) }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
        }
    }
}

struct ProSettingsView: View {
    @ObservedObject var model: MonitorModel
    @AppStorage("glassButtons") private var glassButtons = true
    @State private var entered = ""
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch model.pro {
            case .earlyAdopter:
                headline("Pro is on: early user gift", icon: "gift.fill")
                note("You used PanelLight before Pro existed, so every Pro feature stays free on this Mac. Thank you!")
            case .licensed:
                headline("Pro is on", icon: "checkmark.seal.fill")
                note("The license is saved on this Mac. On a new Mac, enter the same key again.")
                Button("Remove license from this Mac") { ProAccess.deactivate() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
            case .trial(let days):
                Group {
                    if days == 1 { headline("Pro trial: 1 day left", icon: "hourglass") }
                    else { headline("Pro trial: \(days) days left", icon: "hourglass") }
                }
                note("When the trial ends, the free version carries on. Your settings are kept.")
                buy
            case .free:
                headline("Free version", icon: "lock.open")
                note("Pro is a one-time purchase: no subscription, updates included.")
                buy
            }
            Text("Pro includes software dimming for displays without DDC/CI and the brightness schedule. Brightness and contrast over DDC/CI stay free.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.pro != .licensed && model.pro != .earlyAdopter { entry }
        }
        .onReceive(NotificationCenter.default.publisher(for: ProAccess.didChange)) { _ in
            entered = ""
            failed = false
        }
    }

    private func headline(_ text: LocalizedStringKey, icon: String) -> some View {
        Label(text, systemImage: icon).font(.system(size: 12, weight: .semibold))
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var buy: some View {
        Button("Get Pro") { NSWorkspace.shared.open(ProAccess.purchaseURL) }
            .modifier(PanelButtonStyle(glass: glassButtons))
            .controlSize(.small)
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("License key")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField("BEA1-…", text: $entered)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
                    .onSubmit(activate)
                Button("Activate", action: activate)
                    .modifier(PanelButtonStyle(glass: glassButtons))
                    .controlSize(.small)
                    .disabled(entered.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            // The line is always there, so the panel does not jump when a wrong key is typed.
            Text("This key is not valid, or it is not for PanelLight.")
                .font(.system(size: 10))
                .foregroundStyle(.orange)
                .opacity(failed ? 1 : 0)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("After buying, the link on the page activates Pro by itself.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Link("I lost my license", destination: ProAccess.restoreURL)
                .font(.system(size: 11))
        }
    }

    private func activate() {
        failed = !ProAccess.activate(entered)
    }
}

struct ScheduleSettingsView: View {
    @ObservedObject var model: MonitorModel
    let tint: Color

    var body: some View {
        if !model.isPro {
            ProLockedRow(title: "Brightness schedule", detail: "A day and a night level that switch by themselves. Included in Pro.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Brightness schedule", isOn: edit(\.enabled))
                if model.schedule.enabled {
                    HStack {
                        Text("Night starts")
                        Spacer()
                        DatePicker("Night starts", selection: time(\.nightStart), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    levelRow("Night brightness", edit(\.nightBrightness))
                    HStack {
                        Text("Day starts")
                        Spacer()
                        DatePicker("Day starts", selection: time(\.nightEnd), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                    levelRow("Day brightness", edit(\.dayBrightness))
                }
                Text("Sets every display once when the day or the night begins. Changes you make in between stay.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func levelRow(_ title: LocalizedStringKey, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue.rounded()))%").monospacedDigit().foregroundStyle(.secondary)
            }
            ColorSlider(value: value, tint: tint, enabled: true, label: String(localized: "Brightness"))
        }
    }

    private func edit<T>(_ path: WritableKeyPath<BrightnessSchedule, T>) -> Binding<T> {
        Binding(get: { model.schedule[keyPath: path] },
                set: { value in
                    var next = model.schedule
                    next[keyPath: path] = value
                    model.setSchedule(next)
                })
    }

    private func time(_ path: WritableKeyPath<BrightnessSchedule, Int>) -> Binding<Date> {
        Binding(get: {
            Calendar.current.date(byAdding: .minute, value: model.schedule[keyPath: path],
                                  to: Calendar.current.startOfDay(for: Date())) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            var next = model.schedule
            next[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            model.setSchedule(next)
        })
    }
}
