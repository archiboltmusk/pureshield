import SwiftUI
import Combine

// MARK: - Apple Liquid Glass Modifiers

private struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 16
    var tint: Color = .clear
    var borderOpacity: Double = 0.24

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    if tint != .clear {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tint.opacity(0.08))
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(borderOpacity),
                                Color.white.opacity(borderOpacity * 0.22),
                                tint.opacity(tint == .clear ? 0.05 : 0.32)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.16), radius: 10, x: 0, y: 4)
    }
}

private extension View {
    func liquidGlass(cornerRadius: CGFloat = 16, tint: Color = .clear, borderOpacity: Double = 0.24) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, tint: tint, borderOpacity: borderOpacity))
    }
}

// MARK: - Main View

struct ContentView: View {
    @ObservedObject var engine: ShieldEngine
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            ambientBackdrop

            if !engine.hasCompletedOnboarding {
                onboardingView
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                dashboardView
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: engine.hasCompletedOnboarding)
        .frame(width: 492, height: 748)
        .onReceive(timer) { now in
            engine.handleTimerTick(now)
        }
    }

    // MARK: - Ambient Liquid Backdrop

    private var ambientBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.08, blue: 0.11),
                    Color(red: 0.05, green: 0.06, blue: 0.09)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(statusColor.opacity(0.22))
                .frame(width: 280, height: 280)
                .blur(radius: 75)
                .offset(x: -130, y: -260)

            Circle()
                .fill(Color.cyan.opacity(0.12))
                .frame(width: 240, height: 240)
                .blur(radius: 80)
                .offset(x: 150, y: 260)
        }
        .ignoresSafeArea()
    }

    // MARK: - First-Run Onboarding (3 Steps)

    private var onboardingView: some View {
        VStack(spacing: 18) {
            Spacer()

            ZStack {
                Circle()
                    .fill(onboardingAccent.opacity(0.20))
                    .frame(width: 84, height: 84)
                Image(systemName: onboardingIcon)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(onboardingAccent)
            }
            .liquidGlass(cornerRadius: 42, tint: onboardingAccent, borderOpacity: 0.35)

            VStack(spacing: 8) {
                Text(onboardingTitle)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                Text(onboardingSubtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
            }

            VStack(alignment: .leading, spacing: 10) {
                if engine.onboardingStep == 0 {
                    onboardingFeature("shield.lefthalf.filled", "System-wide DNS + 120k+ blocklist", "Filters every browser and app in one click.")
                    onboardingFeature("arrow.triangle.2.circlepath.circle", "30s self-healing watchdog", "Auto-restores protection and logs tampering.")
                    onboardingFeature("lock.open.trianglebadge.exclamationmark", "Zero subscriptions, 100% local", "No cloud accounts, no tracking, open source.")
                } else if engine.onboardingStep == 1 {
                    ForEach(DNSProvider.allCases) { provider in
                        Button {
                            engine.selectedProvider = provider
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: engine.selectedProvider == provider ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(engine.selectedProvider == provider ? .green : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(provider.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.primary)
                                    Text(provider.subtitle)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .liquidGlass(cornerRadius: 12, tint: engine.selectedProvider == provider ? .green : .clear)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    onboardingFeature("checkmark.circle.fill", "DNS Filter + SafeSearch", "Locks adult queries across all active interfaces.")
                    onboardingFeature("checkmark.circle.fill", "Chrome, Brave, Edge & Firefox", "Disables browser DoH bypass via Managed Preferences.")
                    onboardingFeature("checkmark.circle.fill", "Immutable Watchdog Lock", "Arms chflags uchg on rules, watchdog & config.")
                }
            }
            .padding(16)
            .liquidGlass(cornerRadius: 18)
            .padding(.horizontal, 22)

            // Step dots
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { idx in
                    Capsule()
                        .fill(idx == engine.onboardingStep ? Color.green : Color.white.opacity(0.22))
                        .frame(width: idx == engine.onboardingStep ? 22 : 7, height: 7)
                }
            }

            HStack(spacing: 12) {
                if engine.onboardingStep > 0 {
                    Button("Back") {
                        withAnimation { engine.onboardingStep -= 1 }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                } else {
                    Button("Skip") {
                        engine.completeOnboarding()
                    }
                    .buttonStyle(.borderless)
                    .foregroundColor(.secondary)
                }

                Spacer()

                if engine.onboardingStep < 2 {
                    Button {
                        withAnimation { engine.onboardingStep += 1 }
                    } label: {
                        HStack(spacing: 6) {
                            Text("Continue")
                            Image(systemName: "arrow.right")
                        }
                        .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.large)
                } else {
                    Button {
                        engine.completeOnboarding()
                        engine.enableFullProtection()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.shield.fill")
                            Text("Activate Shield Now")
                        }
                        .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.large)
                }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 26)

            Spacer()
        }
    }

    private func onboardingFeature(_ icon: String, _ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.green)
                .frame(width: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(desc)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    private var onboardingIcon: String {
        switch engine.onboardingStep {
        case 0: return "lock.shield.fill"
        case 1: return "network.badge.shield.half.filled"
        default: return "bolt.shield.fill"
        }
    }

    private var onboardingAccent: Color {
        engine.onboardingStep == 1 ? .cyan : .green
    }

    private var onboardingTitle: String {
        switch engine.onboardingStep {
        case 0: return "Welcome to PureShield"
        case 1: return "Pick Your Filter DNS"
        default: return "Ready to Lock Down"
        }
    }

    private var onboardingSubtitle: String {
        switch engine.onboardingStep {
        case 0: return "One click blocks adult content across your Mac — free, private, and built to resist bypass."
        case 1: return "Both block adult domains at the network level. You can switch anytime."
        default: return "You'll see one Touch ID / password prompt to install the DNS lock, watchdog daemon & browser policies."
        }
    }

    // MARK: - Main Dashboard

    private var dashboardView: some View {
        VStack(spacing: 0) {
            headerCard
                .padding(.horizontal, 16)
                .padding(.top, 30)
                .padding(.bottom, 10)

            Picker("", selection: $engine.activeTab) {
                Text("Shield").tag(0)
                Text("Tools & Sync").tag(1)
                Text("Streak & Logs").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
            .onChange(of: engine.activeTab) { _, _ in
                engine.lastMessage = nil
            }

            if let message = engine.lastMessage {
                HStack(spacing: 8) {
                    Image(systemName: engine.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundColor(engine.isError ? .orange : .green)
                    Text(message)
                        .font(.caption)
                    Spacer()
                    Button {
                        engine.lastMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(9)
                .liquidGlass(cornerRadius: 12, tint: engine.isError ? .orange : .green, borderOpacity: 0.3)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }



            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    if engine.activeTab == 0 {
                        shieldTab
                    } else if engine.activeTab == 1 {
                        toolsTab
                    } else {
                        streakTab
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .padding(.bottom, 12)
            }
        }
    }

    private var vpnWarningText: String {
        if engine.status.vpnDetected {
            return "Active VPN tunnel (utun) detected — traffic may bypass local DNS filter."
        }
        let names = engine.status.installedVPNApps.joined(separator: ", ")
        return "VPN installed (\(names)) — connecting it can bypass local DNS blocking."
    }

    private var headerCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(statusColor.opacity(0.22))
                    .frame(width: 46, height: 46)
                Image(systemName: statusIcon)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(statusColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("PureShield")
                        .font(.headline.bold())
                    Text("v6.0")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                Text("\(engine.status.level.title) (\(engine.status.activeLayerCount)/4 layers)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(statusColor)
                Text("\(ShieldEngine.formatCount(engine.status.blockedDomainCount)) hosts rules • \(engine.streakDays)d \(engine.streakHours)h streak")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                engine.refreshStatus()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(7)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.borderless)
            .help("Refresh live status")
        }
        .padding(13)
        .liquidGlass(cornerRadius: 16, tint: statusColor, borderOpacity: 0.34)
    }

    private var shieldTab: some View {
        VStack(alignment: .leading, spacing: 11) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                pill("DNS Filter", active: engine.status.dnsActive, detail: engine.status.dnsActive ? "Active" : "Default")
                pill("Watchdog Daemon", active: engine.status.watchdogActive, detail: engine.status.watchdogActive ? "30s auto-heal" : "Off")
                pill("Browser DoH Lock", active: engine.status.browserPolicyActive, detail: engine.status.browserPolicyActive ? "All \(engine.status.lockedBrowserCount)/\(max(1, engine.status.installedBrowserCount)) locked" : "\(engine.status.lockedBrowserCount)/\(max(1, engine.status.installedBrowserCount)) locked")
                    .help(engine.status.browserBreakdown)
                pill("Hosts Blocklist", active: engine.status.hostsActive, detail: engine.status.hostsActive ? "\(ShieldEngine.formatCount(engine.status.blockedDomainCount)) lines" : "Empty")
            }

            HStack(spacing: 10) {
                Button {
                    engine.enableFullProtection()
                } label: {
                    HStack(spacing: 8) {
                        if engine.isBusy && engine.busyAction == .enabling {
                            ProgressView()
                                .controlSize(.small)
                            Text(engine.busyText.isEmpty ? "Applying…" : engine.busyText)
                                .font(.subheadline.weight(.semibold))
                        } else {
                            Image(systemName: "lock.shield.fill")
                            Text(engine.status.level == .full ? "Update / Re-lock All" : "Enable All 4 Layers")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(engine.isBusy)

                Button {
                    engine.showDisableGate.toggle()
                } label: {
                    HStack(spacing: 5) {
                        if engine.isBusy && engine.busyAction == .disabling {
                            ProgressView()
                                .controlSize(.small)
                            Text("Removing…")
                                .font(.subheadline)
                        } else {
                            Image(systemName: engine.disableBlockedReason != nil ? "hourglass" : (engine.hasPartnerPIN ? "lock.fill" : "shield.slash"))
                            Text(engine.isCooldownLocked ? engine.remainingCooldownText : (engine.isStrictWindowActive ? "Night Lock" : "Disable"))
                                .font(.subheadline)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                }
                .buttonStyle(.bordered)
                .disabled(engine.isBusy || engine.status.level == .off || engine.disableBlockedReason != nil)
            }

            if engine.showDisableGate {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pause before disabling — why turn PureShield off?")
                        .font(.caption.weight(.semibold))
                    TextField("Brief reason (optional, sent to webhook if set)", text: $engine.disableReason)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    if engine.hasPartnerPIN {
                        SecureField("Enter Partner PIN to unlock disable", text: $engine.disablePINInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                    }
                    HStack {
                        Button("Urge Reset (60s)") {
                            engine.showDisableGate = false
                            engine.activeTab = 2
                            engine.startUrgeReset()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .controlSize(.small)
                        Spacer()
                        Button("Cancel") {
                            engine.showDisableGate = false
                            engine.disableReason = ""
                            engine.disablePINInput = ""
                        }
                        .controlSize(.small)
                        Button("Confirm Disable") {
                            engine.disableProtection()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(10)
                .liquidGlass(cornerRadius: 12, tint: .orange, borderOpacity: 0.35)
            }

            if engine.status.watchdogOutdated || (engine.status.watchdogActive && !engine.status.configImmutable) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .foregroundColor(.orange)
                    Text("Live daemon or config.json lock is outdated — click Update / Re-lock All to deploy v6.0.")
                        .font(.caption2)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(8)
                .liquidGlass(cornerRadius: 10, tint: .orange, borderOpacity: 0.28)
            }

            if engine.status.vpnDetected || !engine.status.installedVPNApps.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "network.badge.shield.half.filled")
                        .foregroundColor(.orange)
                    Text(vpnWarningText)
                        .font(.caption2)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(8)
                .liquidGlass(cornerRadius: 10, tint: .orange, borderOpacity: 0.28)
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("System-Wide DNS Provider", systemImage: "network")
                    .font(.subheadline.weight(.semibold))

                ForEach(DNSProvider.allCases) { provider in
                    Button {
                        engine.selectedProvider = provider
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: engine.selectedProvider == provider ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(engine.selectedProvider == provider ? .green : .secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(provider.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.primary)
                                Text(provider.subtitle)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(engine.selectedProvider == provider ? Color.green.opacity(0.14) : Color.white.opacity(0.03)))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(engine.selectedProvider == provider ? Color.green.opacity(0.45) : Color.white.opacity(0.1), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                Label("Hardening Layers", systemImage: "checkmark.shield")
                    .font(.subheadline.weight(.semibold))

                Toggle("Root Watchdog Daemon (30s auto-heal + logs)", isOn: $engine.enableWatchdog)
                    .font(.caption)
                Toggle("Lock Browser Secure DNS (DoH Off + SafeSearch)", isOn: $engine.enableBrowserDoHLock)
                    .font(.caption)
                Toggle("Auto-sync Live Adult Blocklist (weekly refresh)", isOn: $engine.fetchCommunityBlocklist)
                    .font(.caption)
                Toggle("Force SafeSearch & YouTube Restricted Mode", isOn: $engine.enableSafeSearchHosts)
                    .font(.caption)
                Toggle("Immutable File Lock (chflags uchg)", isOn: $engine.enableImmutableFlags)
                    .font(.caption)
                Toggle("Launch PureShield at Login (menu bar)", isOn: Binding(
                    get: { engine.launchAtLogin },
                    set: { engine.toggleLaunchAtLogin($0) }
                ))
                .font(.caption)

                Divider()

                HStack {
                    Text("Root Cooldown Lock")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Picker("", selection: $engine.cooldownMinutes) {
                        Text("Off").tag(0)
                        Text("5 min").tag(5)
                        Text("30 min").tag(30)
                        Text("1 hour").tag(60)
                        Text("24 hours").tag(1440)
                    }
                    .labelsHidden()
                    .frame(width: 96)
                    .onChange(of: engine.cooldownMinutes) { _, _ in
                        engine.savePreferences()
                    }
                }

                Divider()

                Toggle("Nightly Strict Lock Window", isOn: $engine.strictScheduleEnabled)
                    .font(.caption)
                    .onChange(of: engine.strictScheduleEnabled) { _, _ in
                        engine.savePreferences()
                    }
                if engine.strictScheduleEnabled {
                    HStack(spacing: 8) {
                        Text("Disable blocked")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("From", selection: $engine.strictStartHour) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 74)
                        .onChange(of: engine.strictStartHour) { _, _ in engine.savePreferences() }
                        Text("to")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Picker("To", selection: $engine.strictEndHour) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 74)
                        .onChange(of: engine.strictEndHour) { _, _ in engine.savePreferences() }
                    }
                }
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                Label("Distraction Block Packs", systemImage: "square.grid.2x2")
                    .font(.subheadline.weight(.semibold))
                Text("Applied to /etc/hosts when you click Update / Re-lock All.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                HStack(spacing: 12) {
                    Toggle("Reddit", isOn: $engine.blockReddit)
                        .font(.caption)
                        .onChange(of: engine.blockReddit) { _, _ in engine.savePreferences() }
                    Toggle("X / Twitter", isOn: $engine.blockX)
                        .font(.caption)
                        .onChange(of: engine.blockX) { _, _ in engine.savePreferences() }
                    Toggle("Instagram", isOn: $engine.blockInstagram)
                        .font(.caption)
                        .onChange(of: engine.blockInstagram) { _, _ in engine.savePreferences() }
                }
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)
        }
    }

    private var toolsTab: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Apple Profiles (Mac + iPhone)", systemImage: "iphone.and.arrow.forward")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Onboarding") {
                        engine.onboardingStep = 0
                        engine.reopenOnboarding()
                    }
                    .controlSize(.mini)
                    .buttonStyle(.bordered)
                }
                Text("Exports PureShield-Browsers.mobileconfig (Chrome, Brave, Edge, Arc, Vivaldi, Chromium & Firefox) and PureShield-iPhone-DNS.mobileconfig (AirDrop to iPhone).")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                TextField("Optional NextDNS Config ID (leave blank for selected DNS)", text: $engine.nextDNSID)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                Toggle("Mark profile non-removable (MDM flag)", isOn: $engine.lockProfileRemoval)
                    .font(.caption2)
                    .onChange(of: engine.lockProfileRemoval) { _, _ in
                        engine.savePreferences()
                    }

                Button {
                    engine.exportMobileConfig()
                } label: {
                    Label("Export Mac Browser + iPhone DNS Profiles", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Social Feed Filter Extension (Reddit & X)", systemImage: "puzzlepiece.extension")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(engine.status.extensionGenerated ? "Generated" : "Not generated")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(engine.status.extensionGenerated ? .green : .secondary)
                }
                Text("Generates a Manifest V3 extension that hides NSFW-tagged posts on Reddit and X (works in Chrome, Brave, Edge & Chromium).")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                Button {
                    engine.exportBrowserExtension()
                } label: {
                    Label("Generate Browser Extension", systemImage: "folder.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                Label("Accountability Webhook Alert (ntfy.sh)", systemImage: "bell.badge")
                    .font(.subheadline.weight(.semibold))
                Text("POST alert sent when watchdog detects DNS tampering, VPN tunnel connect, or policy removal. Works with ntfy.sh, Discord, or Slack.")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                HStack {
                    TextField("https://ntfy.sh/your-private-topic", text: $engine.webhookURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit {
                            engine.savePreferences()
                        }
                    Button("New") {
                        engine.generateNtfyWebhook()
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .help("Generate private ntfy topic & copy")

                    Button("Test") {
                        engine.sendTestWebhook()
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                }
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Accountability Partner PIN Lock", systemImage: "key.fill")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(engine.hasPartnerPIN ? "Locked" : "Not set")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(engine.hasPartnerPIN ? .green : .secondary)
                }
                Text("Stored locally as a salted SHA-256 hash. Have a trusted friend set this 4–8 digit PIN to lock Disable.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                HStack {
                    SecureField(engine.hasPartnerPIN ? "Enter PIN to remove" : "4–8 digit PIN", text: $engine.partnerPINInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    if engine.hasPartnerPIN {
                        Button("Remove PIN") {
                            engine.clearPartnerPIN(confirming: engine.partnerPINInput)
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                    } else {
                        Button("Set PIN") {
                            engine.setPartnerPIN(engine.partnerPINInput)
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }
                }
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Encrypted DNS (macOS 27.3)", systemImage: "lock.icloud")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if engine.status.encryptedDNSRunning {
                        Text("DoH Active (127.0.0.1:53)")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.green)
                    } else if let proxy = engine.status.encryptedDNSProxy {
                        Text("\(proxy) idle (UDP 53)")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.orange)
                    } else {
                        Text("UDP Port 53")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.orange)
                    }
                }
                if engine.status.encryptedDNSProxy == nil {
                    HStack(spacing: 8) {
                        Text("macOS 27.3 blocks manual DoH profiles; install cloudflared for encrypted DNS.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Button("Copy cmd") {
                            engine.copyEncryptedDNSSetup()
                        }
                        .controlSize(.mini)
                        .buttonStyle(.bordered)
                    }
                } else if engine.status.encryptedDNSRunning {
                    Button("Stop DoH Proxy Daemon") {
                        engine.removeCloudflaredDoH()
                    }
                    .controlSize(.mini)
                    .buttonStyle(.bordered)
                } else {
                    Button("Start Encrypted DoH Daemon (cloudflared)") {
                        engine.installCloudflaredDoH()
                    }
                    .controlSize(.mini)
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                }
                Divider()
                HStack {
                    Label("Custom Domains & List Import", systemImage: "hand.raised")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Import .txt…") {
                        engine.importBlocklistFile()
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                }

                HStack {
                    TextField("Add domain (e.g. example.com)", text: $engine.newDomain)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit {
                            engine.addCustomDomain(engine.newDomain)
                            engine.newDomain = ""
                        }
                    Button("Add") {
                        engine.addCustomDomain(engine.newDomain)
                        engine.newDomain = ""
                    }
                    .controlSize(.small)
                    .disabled(engine.newDomain.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if !engine.customDomains.isEmpty {
                    ForEach(engine.customDomains.prefix(6), id: \.self) { domain in
                        HStack {
                            Text(domain)
                                .font(.system(.caption, design: .monospaced))
                            Spacer()
                            Button {
                                engine.removeCustomDomain(domain)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .padding(12)
            .liquidGlass(cornerRadius: 16)
        }
    }

    private var streakTab: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(spacing: 10) {
                Text("\(engine.streakDays)")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundColor(.green)
                Text("Days Clean  (\(engine.streakHours) hrs)")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.secondary)

                if engine.urgeActive {
                    VStack(spacing: 6) {
                        Text("Breathe in 4s • Hold 4s • Exhale 4s")
                            .font(.caption.weight(.semibold))
                        Text("\(engine.urgeSecondsRemaining)s")
                            .font(.title.bold())
                            .foregroundColor(.orange)
                        Button("Stop Timer") {
                            engine.stopUrgeReset()
                        }
                        .controlSize(.small)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .liquidGlass(cornerRadius: 12, tint: .orange, borderOpacity: 0.32)
                } else {
                    HStack(spacing: 10) {
                        Button {
                            engine.startUrgeReset()
                        } label: {
                            Label("Urge Reset (60s)", systemImage: "wind")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)

                        Button("Reset Streak") {
                            engine.resetStreak()
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Button {
                    engine.sendDailySummaryWebhook()
                } label: {
                    Label("Send Daily Check-In", systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .liquidGlass(cornerRadius: 18, tint: .green, borderOpacity: 0.28)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Watchdog Tamper Log", systemImage: "list.bullet.rectangle")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(engine.status.tamperEvents.count) events")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                if engine.webhookURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("No webhook set — tamper logs stay local only. Add one in Tools & Sync.")
                        .font(.caption2)
                        .foregroundColor(.orange)
                }

                if engine.status.tamperEvents.isEmpty {
                    Text("No tamper events recorded. Clean run.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 8)
                } else {
                    ForEach(engine.status.tamperEvents, id: \.self) { line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .padding(13)
            .liquidGlass(cornerRadius: 16)
        }
    }

    private func pill(_ title: String, active: Bool, detail: String) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(active ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 8, height: 8)
                .shadow(color: active ? Color.green.opacity(0.7) : .clear, radius: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text(detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .liquidGlass(cornerRadius: 12, tint: active ? .green : .clear, borderOpacity: active ? 0.30 : 0.16)
    }

    private var statusColor: Color {
        switch engine.status.level {
        case .full: return .green
        case .partial: return .orange
        case .off: return .secondary
        }
    }

    private var statusIcon: String {
        switch engine.status.level {
        case .full: return "lock.shield.fill"
        case .partial: return "exclamationmark.shield.fill"
        case .off: return "shield"
        }
    }
}
