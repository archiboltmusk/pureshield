import SwiftUI
import AppKit

@main
struct PureShieldApp: App {
    @StateObject private var engine = ShieldEngine()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("PureShield", id: "main") {
            ContentView(engine: engine)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        MenuBarExtra {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(menuColor.opacity(0.22))
                            .frame(width: 34, height: 34)
                        Image(systemName: menuIcon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(menuColor)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("PureShield v5.2")
                            .font(.subheadline.bold())
                            .foregroundColor(.primary)
                        Text("\(engine.status.level.title) • \(engine.status.activeLayerCount)/4 layers")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(menuColor)
                    }
                    Spacer()
                }

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Streak")
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(engine.streakDays)d \(engine.streakHours)h")
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                    }
                    HStack {
                        Text("DNS")
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(engine.status.dnsActive ? engine.status.activeDNSProviderName : "Default")
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                    }
                    HStack {
                        Text("Watchdog")
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(engine.status.watchdogActive ? "Active (30s)" : "Off")
                            .fontWeight(.semibold)
                            .foregroundColor(engine.status.watchdogActive ? .green : .orange)
                    }
                }
                .font(.caption)

                if engine.status.vpnDetected {
                    Label("VPN tunnel (utun) active", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.orange)
                }

                Divider()

                Button {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Open Dashboard", systemImage: "macwindow")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)
                .tint(menuColor)

                HStack(spacing: 8) {
                    Button {
                        engine.activeTab = 2
                        engine.startUrgeReset()
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    } label: {
                        Label(engine.urgeActive ? "\(engine.urgeSecondsRemaining)s" : "Urge Reset", systemImage: "wind")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        engine.refreshStatus()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Refresh live status")
                }

                HStack {
                    Button("Onboarding") {
                        engine.reopenOnboarding()
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundColor(.secondary)

                    Spacer()

                    Button("Quit") {
                        NSApplication.shared.terminate(nil)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
            .padding(14)
            .frame(width: 268)
            .background(.ultraThinMaterial)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: menuIcon)
                Text("\(engine.status.activeLayerCount)/4")
                    .font(.caption2)
            }
        }
        .menuBarExtraStyle(.window)
    }

    private var menuColor: Color {
        switch engine.status.level {
        case .full: return .green
        case .partial: return .orange
        case .off: return .secondary
        }
    }

    private var menuIcon: String {
        switch engine.status.level {
        case .full: return "lock.shield.fill"
        case .partial: return "exclamationmark.shield.fill"
        case .off: return "shield"
        }
    }
}
