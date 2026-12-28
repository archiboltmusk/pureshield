import SwiftUI

@main
struct PureShieldApp: App {
    @StateObject private var engine = ShieldEngine()

    var body: some Scene {
        WindowGroup("PureShield") {
            ContentView(engine: engine)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        MenuBarExtra {
            VStack(alignment: .leading, spacing: 6) {
                Text("PureShield v5.1 — \(engine.status.level.title)")
                    .font(.headline)
                Text("Streak: \(engine.streakDays)d \(engine.streakHours)h")
                    .font(.caption)
                Text("DNS: \(engine.status.dnsActive ? engine.status.activeDNSProviderName : "Default")")
                    .font(.caption)
                Text("Watchdog: \(engine.status.watchdogActive ? "Active (30s)" : "Off")")
                    .font(.caption)
                if engine.status.vpnDetected {
                    Text("⚠️ VPN tunnel (utun) active")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                Divider()
                Button(engine.urgeActive ? "Urge Reset: \(engine.urgeSecondsRemaining)s" : "Urge Reset (60s)") {
                    engine.activeTab = 2
                    engine.startUrgeReset()
                }
                Button("Show Onboarding") {
                    engine.reopenOnboarding()
                }
                Button("Refresh Status") {
                    engine.refreshStatus()
                }
                Button("Quit PureShield") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(8)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: engine.status.level == .full ? "lock.shield.fill" : (engine.status.level == .partial ? "exclamationmark.shield.fill" : "shield"))
                Text("\(engine.status.activeLayerCount)/4")
                    .font(.caption2)
            }
        }
    }
}
