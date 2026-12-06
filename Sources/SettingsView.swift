import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var monitor: BatteryMonitor

    var body: some View {
        Form {
            Section("Alert Levels") {
                Stepper(value: $settings.threshold, in: 1...50) { InfoLabel(info: .threshold, value: "\(settings.threshold)%") }
                Stepper(value: $settings.continuousAt, in: 0...settings.threshold) {
                    InfoLabel(info: .continuous, value: "\(settings.continuousAt)%")
                }
                Toggle(isOn: $settings.earlyWarning) { InfoLabel(info: .earlyWarning) }
                Stepper(value: $settings.earlyLevel, in: 5...90, step: 5) {
                    InfoLabel(info: .earlyLevel, value: "\(settings.earlyLevel)%")
                }.disabled(!settings.earlyWarning)
            }
            Section("Intervals") {
                Stepper(value: $settings.interval, in: 5...300, step: 5) { InfoLabel(info: .interval, value: "\(settings.interval) sec") }
                Stepper(value: $settings.criticalInterval, in: 5...300, step: 5) {
                    InfoLabel(info: .criticalInterval, value: "\(settings.criticalInterval) sec")
                }
            }
            Section("Sound") {
                Toggle(isOn: $settings.soundEnabled) { InfoLabel(info: .soundEnabled) }
                Toggle(isOn: Binding(get: { settings.anySound }, set: { settings.continuousSound = $0 })) {
                    InfoLabel(info: .continuousSound)
                }.disabled(settings.soundEnabled)
                Group {
                HStack {
                    Picker(selection: $settings.sound) {
                        ForEach(AlarmPlayer.sounds, id: \.self) { Text($0).tag($0) }
                    } label: { InfoLabel(info: .sound) }
                    Button("Play") { monitor.player.preview(settings.sound) }
                }
                Stepper(value: $settings.repeatCount, in: 1...10) { InfoLabel(info: .repeatCount, value: "\(settings.repeatCount)") }
                LabeledContent {
                    HStack {
                        Slider(value: Binding(get: { Double(settings.volume) },
                                              set: { settings.volume = Int($0.rounded()) }), in: 10...100)
                            .accessibilityLabel("Alert Volume")
                        Text("\(settings.volume)%").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }.frame(width: 210)
                } label: { InfoLabel(info: .volume) }
                }.disabled(!settings.anySound)
            }
            Section("General") {
                Toggle(isOn: Binding(get: { settings.launchAtLogin },
                                                        set: { settings.setLaunchAtLogin($0) })) { InfoLabel(info: .login) }
                if settings.loginStatus == .requiresApproval {
                    Button("Approve in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
                }
                Toggle(isOn: $settings.autoUpdateCheck) { InfoLabel(info: .updates) }
                if let e = settings.loginError { Text(e).font(.caption).foregroundStyle(.red) }
                if monitor.notificationsDenied {
                    HStack {
                        Text(settings.anySound ? "Notifications Off, Sound Only"
                             : "Notifications and Sound Off, No Alerts")
                        Spacer()
                        Button("Allow…") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                        }
                    }
                }
                HStack(spacing: 6) {
                    InfoIcon(info: .defaults)
                    Button("Restore Defaults") { settings.restoreDefaults() }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 760)
    }
}
