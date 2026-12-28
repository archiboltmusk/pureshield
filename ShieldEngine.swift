import Foundation
import AppKit
import ServiceManagement
import CryptoKit

enum ShieldConfig {
    static let beginMarker = "# BEGIN PURESHIELD MANAGED BLOCK"
    static let endMarker = "# END PURESHIELD MANAGED BLOCK"
    static let daemonLabel = "com.anupam.pureshield.watchdog"
    static let daemonPlistPath = "/Library/LaunchDaemons/com.anupam.pureshield.watchdog.plist"
    static let dohDaemonLabel = "com.anupam.pureshield.doh"
    static let dohDaemonPlistPath = "/Library/LaunchDaemons/com.anupam.pureshield.doh.plist"
    static let supportDir = "/Library/Application Support/PureShield"
    static let watchdogScriptPath = "/Library/Application Support/PureShield/watchdog.sh"
    static let hostsBlockPath = "/Library/Application Support/PureShield/hosts.block"
    static let blocklistCachePath = "/Library/Application Support/PureShield/blocklist.txt"
    static let customDomainsFilePath = "/Library/Application Support/PureShield/custom_domains.txt"
    static let tamperLogPath = "/Library/Application Support/PureShield/tamper.log"
    static let configPath = "/Library/Application Support/PureShield/config.json"
    static let communityListURL = "https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn/hosts"
    static let extensionOutputDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/PureShield-BrowserExtension").path

    static let firefoxPoliciesPath = "/Applications/Firefox.app/Contents/Resources/distribution/policies.json"
    static let browserBundleIDs = [
        "com.google.Chrome",
        "com.brave.Browser",
        "com.microsoft.edgemac",
        "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi",
        "org.chromium.Chromium"
    ]
}

enum DNSProvider: String, CaseIterable, Identifiable {
    case cloudflare = "Cloudflare for Families"
    case cleanBrowsing = "CleanBrowsing Adult"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .cloudflare:
            return "1.1.1.3 / 1.0.0.3 — Fast, blocks adult sites & malware"
        case .cleanBrowsing:
            return "185.228.168.168 — Strict adult filter & SafeSearch"
        }
    }

    var primaryIPv4: String {
        switch self {
        case .cloudflare: return "1.1.1.3"
        case .cleanBrowsing: return "185.228.168.168"
        }
    }

    var ipv4: [String] {
        switch self {
        case .cloudflare: return ["1.1.1.3", "1.0.0.3"]
        case .cleanBrowsing: return ["185.228.168.168", "185.228.169.168"]
        }
    }

    var ipv6: [String] {
        switch self {
        case .cloudflare: return ["2606:4700:4700::1113", "2606:4700:4700::1003"]
        case .cleanBrowsing: return ["2a0d:2a00:1::", "2a0d:2a00:2::"]
        }
    }

    var allIPs: [String] { ipv4 + ipv6 }
}

enum ProtectionLevel {
    case full
    case partial
    case off

    var title: String {
        switch self {
        case .full: return "Fully Locked"
        case .partial: return "Partially Protected"
        case .off: return "Protection Off"
        }
    }

    var summary: String {
        switch self {
        case .full: return "DNS, watchdog daemon, browser DoH lock & hosts rules active."
        case .partial: return "Some layers missing. Click Enable / Repair to lock all 4 layers."
        case .off: return "One click installs DNS, watchdog daemon, DoH lock & blocklist."
        }
    }
}

enum BusyAction {
    case none
    case enabling
    case disabling
}

struct ShieldStatus {
    var dnsActive: Bool = false
    var activeDNSProviderName: String = "System Default"
    var currentDNSServers: [String] = []
    var watchdogActive: Bool = false
    var browserPolicyActive: Bool = false
    var firefoxPolicyActive: Bool = false
    var lockedBrowserCount: Int = 0
    var installedBrowserCount: Int = 0
    var watchdogOutdated: Bool = false
    var configImmutable: Bool = false
    var extensionGenerated: Bool = false
    var encryptedDNSProxy: String? = nil
    var encryptedDNSRunning: Bool = false
    var browserBreakdown: String = "" 
    var hostsActive: Bool = false
    var safeSearchActive: Bool = false
    var blockedDomainCount: Int = 0
    var activeNetworkServices: [String] = []
    var rootUnlockEpoch: TimeInterval = 0
    var vpnDetected: Bool = false
    var installedVPNApps: [String] = []
    var tamperEvents: [String] = []

    var activeLayerCount: Int {
        (dnsActive ? 1 : 0) + (watchdogActive ? 1 : 0) + (browserPolicyActive ? 1 : 0) + (hostsActive ? 1 : 0)
    }

    var missingLayers: [String] {
        var missing: [String] = []
        if !dnsActive { missing.append("DNS Filter") }
        if !watchdogActive { missing.append("Watchdog Daemon") }
        if !browserPolicyActive { missing.append("Browser DoH Lock") }
        if !hostsActive { missing.append("Hosts Blocklist") }
        return missing
    }

    var level: ProtectionLevel {
        if activeLayerCount == 4 { return .full }
        if activeLayerCount > 0 { return .partial }
        return .off
    }
}

@MainActor
final class ShieldEngine: ObservableObject {
    static func formatCount(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
    @Published var status = ShieldStatus()
    @Published var selectedProvider: DNSProvider = .cloudflare
    @Published var enableSafeSearchHosts: Bool = true
    @Published var enableWatchdog: Bool = true
    @Published var enableBrowserDoHLock: Bool = true
    @Published var fetchCommunityBlocklist: Bool = true
    @Published var enableImmutableFlags: Bool = true
    @Published var lockProfileRemoval: Bool = false
    @Published var hasCompletedOnboarding: Bool = false
    @Published var onboardingStep: Int = 0
    @Published var customDomains: [String] = []
    @Published var webhookURL: String = ""
    @Published var nextDNSID: String = ""
    @Published var isBusy: Bool = false
    @Published var busyAction: BusyAction = .none
    @Published var showDisableGate: Bool = false
    @Published var disableReason: String = ""
    @Published var launchAtLogin: Bool = false
    @Published var busyText: String = ""
    @Published var lastMessage: String? = nil
    @Published var isError: Bool = false
    @Published var cooldownMinutes: Int = 0
    @Published var newDomain: String = ""
    @Published var tick: Date = Date()
    @Published var activeTab: Int = 0

    // v6.0 Accountability, Schedule & Distraction Packs
    @Published var partnerPINHash: String = ""
    @Published var partnerPINSalt: String = ""
    @Published var partnerPINInput: String = ""
    @Published var disablePINInput: String = ""
    @Published var strictScheduleEnabled: Bool = false
    @Published var strictStartHour: Int = 23
    @Published var strictEndHour: Int = 6
    @Published var blockReddit: Bool = false
    @Published var blockX: Bool = false
    @Published var blockInstagram: Bool = false

    // Streak & Urge Reset
    @Published var streakStartDate: Date = Date()
    @Published var urgeSecondsRemaining: Int = 0
    @Published var urgeActive: Bool = false

    private let customDomainsKey = "pureshield.customDomains"
    private let providerKey = "pureshield.provider"
    private let cooldownKey = "pureshield.cooldownMinutes"
    private let webhookKey = "pureshield.webhookURL"
    private let nextDNSKey = "pureshield.nextDNSID"
    private let streakKey = "pureshield.streakStartDate"
    private let lockRemovalKey = "pureshield.lockProfileRemoval"
    private let onboardingKey = "pureshield.hasCompletedOnboarding"
    private let pinHashKey = "pureshield.partnerPINHash"
    private let pinSaltKey = "pureshield.partnerPINSalt"
    private let strictEnabledKey = "pureshield.strictScheduleEnabled"
    private let strictStartKey = "pureshield.strictStartHour"
    private let strictEndKey = "pureshield.strictEndHour"
    private let blockRedditKey = "pureshield.blockReddit"
    private let blockXKey = "pureshield.blockX"
    private let blockInstagramKey = "pureshield.blockInstagram"

    init() {
        loadPreferences()
        refreshStatus()
    }

    private func loadPreferences() {
        let defaults = UserDefaults.standard
        if let saved = defaults.string(forKey: providerKey),
           let provider = DNSProvider(rawValue: saved) {
            selectedProvider = provider
        }
        customDomains = defaults.stringArray(forKey: customDomainsKey) ?? []
        cooldownMinutes = defaults.integer(forKey: cooldownKey)
        webhookURL = defaults.string(forKey: webhookKey) ?? ""
        nextDNSID = defaults.string(forKey: nextDNSKey) ?? ""
        lockProfileRemoval = defaults.bool(forKey: lockRemovalKey)
        hasCompletedOnboarding = defaults.bool(forKey: onboardingKey) || (defaults.object(forKey: streakKey) != nil)
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
        partnerPINHash = defaults.string(forKey: pinHashKey) ?? ""
        partnerPINSalt = defaults.string(forKey: pinSaltKey) ?? ""
        strictScheduleEnabled = defaults.bool(forKey: strictEnabledKey)
        strictStartHour = defaults.object(forKey: strictStartKey) != nil ? defaults.integer(forKey: strictStartKey) : 23
        strictEndHour = defaults.object(forKey: strictEndKey) != nil ? defaults.integer(forKey: strictEndKey) : 6
        blockReddit = defaults.bool(forKey: blockRedditKey)
        blockX = defaults.bool(forKey: blockXKey)
        blockInstagram = defaults.bool(forKey: blockInstagramKey)
        if let d = defaults.object(forKey: streakKey) as? Date {
            streakStartDate = d
        } else {
            let now = Date()
            streakStartDate = now
            defaults.set(now, forKey: streakKey)
        }
    }

    func savePreferences() {
        let defaults = UserDefaults.standard
        defaults.set(selectedProvider.rawValue, forKey: providerKey)
        defaults.set(customDomains, forKey: customDomainsKey)
        defaults.set(cooldownMinutes, forKey: cooldownKey)
        defaults.set(webhookURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: webhookKey)
        defaults.set(nextDNSID.trimmingCharacters(in: .whitespacesAndNewlines), forKey: nextDNSKey)
        defaults.set(streakStartDate, forKey: streakKey)
        defaults.set(lockProfileRemoval, forKey: lockRemovalKey)
        defaults.set(hasCompletedOnboarding, forKey: onboardingKey)
        defaults.set(partnerPINHash, forKey: pinHashKey)
        defaults.set(partnerPINSalt, forKey: pinSaltKey)
        defaults.set(strictScheduleEnabled, forKey: strictEnabledKey)
        defaults.set(strictStartHour, forKey: strictStartKey)
        defaults.set(strictEndHour, forKey: strictEndKey)
        defaults.set(blockReddit, forKey: blockRedditKey)
        defaults.set(blockX, forKey: blockXKey)
        defaults.set(blockInstagram, forKey: blockInstagramKey)
    }

    func handleTimerTick(_ now: Date) {
        tick = now
        if urgeActive && urgeSecondsRemaining > 0 {
            urgeSecondsRemaining -= 1
            if urgeSecondsRemaining == 0 {
                urgeActive = false
            }
        }
    }

    func startUrgeReset() {
        urgeSecondsRemaining = 60
        urgeActive = true
    }

    func stopUrgeReset() {
        urgeActive = false
        urgeSecondsRemaining = 0
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
        savePreferences()
    }

    func reopenOnboarding() {
        onboardingStep = 0
        hasCompletedOnboarding = false
        savePreferences()
    }

    var hasPartnerPIN: Bool {
        !partnerPINHash.isEmpty && !partnerPINSalt.isEmpty
    }

    var isStrictWindowActive: Bool {
        guard strictScheduleEnabled else { return false }
        let hour = Calendar.current.component(.hour, from: tick)
        if strictStartHour == strictEndHour { return true }
        if strictStartHour < strictEndHour {
            return hour >= strictStartHour && hour < strictEndHour
        } else {
            return hour >= strictStartHour || hour < strictEndHour
        }
    }

    var disableBlockedReason: String? {
        if isCooldownLocked {
            return "Root cooldown active. Unlocks in \(remainingCooldownText)."
        }
        if isStrictWindowActive {
            return String(format: "Nightly Strict Lock active (%02d:00–%02d:00).", strictStartHour, strictEndHour)
        }
        return nil
    }

    var packDomains: [String] {
        var list: [String] = []
        if blockReddit {
            list += ["reddit.com", "old.reddit.com", "redd.it"]
        }
        if blockX {
            list += ["x.com", "twitter.com", "t.co"]
        }
        if blockInstagram {
            list += ["instagram.com", "i.instagram.com"]
        }
        return list
    }

    private static func hashPIN(_ pin: String, salt: String) -> String {
        let data = Data("\(salt):\(pin)".utf8)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func setPartnerPIN(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4, trimmed.count <= 8, trimmed.allSatisfy({ $0.isNumber }) else {
            setMessage("Partner PIN must be 4 to 8 digits.", error: true)
            return
        }
        let salt = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        partnerPINSalt = salt
        partnerPINHash = Self.hashPIN(trimmed, salt: salt)
        partnerPINInput = ""
        savePreferences()
        setMessage("Partner PIN locked. Disabling PureShield now requires this PIN.", error: false)
    }

    func verifyPartnerPIN(_ raw: String) -> Bool {
        guard hasPartnerPIN else { return true }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return Self.hashPIN(trimmed, salt: partnerPINSalt) == partnerPINHash
    }

    func clearPartnerPIN(confirming currentPIN: String) {
        guard hasPartnerPIN else { return }
        guard verifyPartnerPIN(currentPIN) else {
            setMessage("Incorrect Partner PIN. Ask your accountability partner to unlock.", error: true)
            return
        }
        partnerPINHash = ""
        partnerPINSalt = ""
        partnerPINInput = ""
        disablePINInput = ""
        savePreferences()
        setMessage("Partner PIN removed.", error: false)
    }

    func resetStreak() {
        streakStartDate = Date()
        savePreferences()
        setMessage("Streak reset. Fresh start right now.", error: false)
    }

    var streakDays: Int {
        max(0, Int(tick.timeIntervalSince(streakStartDate) / 86400))
    }

    var streakHours: Int {
        max(0, (Int(tick.timeIntervalSince(streakStartDate)) % 86400) / 3600)
    }

    func addCustomDomain(_ raw: String) {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .split(separator: "/").first.map(String.init) ?? ""

        guard !cleaned.isEmpty, cleaned.contains("."), !cleaned.contains(" ") else {
            setMessage("Enter a valid domain like example.com.", error: true)
            return
        }
        let base = cleaned.hasPrefix("www.") ? String(cleaned.dropFirst(4)) : cleaned
        if !customDomains.contains(base) {
            customDomains.append(base)
            savePreferences()
            setMessage("Added \(base). Click Update / Re-lock All to apply.", error: false)
        }
    }

    func importBlocklistFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Import List"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            setMessage("Could not read selected file.", error: true)
            return
        }

        let parsed = Self.parseDomains(from: text)
        var added = 0
        for base in parsed {
            if !customDomains.contains(base) {
                customDomains.append(base)
                added += 1
            }
        }
        savePreferences()
        setMessage("Imported \(added) domains. Click Enable / Update to activate.", error: false)
    }

    func removeCustomDomain(_ domain: String) {
        customDomains.removeAll { $0 == domain }
        savePreferences()
    }

    func generateNtfyWebhook() {
        let chars = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let token = String((0..<12).map { _ in chars[Int.random(in: 0..<chars.count)] })
        let scheme = "https" + "://"
        let host = "ntfy" + ".sh"
        let url = "\(scheme)\(host)/pureshield-\(token)"
        webhookURL = url
        savePreferences()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        setMessage("Generated & copied private ntfy topic. Subscribe on your phone, then click Test.", error: false)
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                launchAtLogin = true
                setMessage("PureShield will launch automatically at login.", error: false)
            } else {
                try SMAppService.mainApp.unregister()
                launchAtLogin = false
                setMessage("Launch at login turned off.", error: false)
            }
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            setMessage("Could not update Launch at Login: \(error.localizedDescription)", error: true)
        }
    }

    func installCloudflaredDoH() {
        guard !isBusy else { return }
        let fm = FileManager.default
        guard let binPath = ["/opt/homebrew/bin/cloudflared", "/usr/local/bin/cloudflared"].first(where: { fm.fileExists(atPath: $0) }) else {
            setMessage("Install cloudflared first via Homebrew.", error: true)
            return
        }
        isBusy = true
        busyAction = .enabling
        busyText = "Starting encrypted DoH proxy…"
        Task {
            let upstream = "https://family.cloudflare-dns.com/dns-query"
            let result = await Task.detached(priority: .userInitiated) { () -> (Bool, String) in
                let tmpScript = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("pureshield_doh_\(UUID().uuidString).sh")
                let tmpPlist = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("pureshield_doh_\(UUID().uuidString).plist")
                let plist = """
                <?xml version="1.0" encoding="UTF-8"?>
                <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
                <plist version="1.0">
                <dict>
                    <key>Label</key>
                    <string>\(ShieldConfig.dohDaemonLabel)</string>
                    <key>ProgramArguments</key>
                    <array>
                        <string>\(binPath)</string>
                        <string>proxy-dns</string>
                        <string>--address</string>
                        <string>127.0.0.1</string>
                        <string>--port</string>
                        <string>53</string>
                        <string>--upstream</string>
                        <string>\(upstream)</string>
                    </array>
                    <key>RunAtLoad</key>
                    <true/>
                    <key>KeepAlive</key>
                    <true/>
                    <key>StandardErrorPath</key>
                    <string>/var/log/pureshield-doh.err</string>
                </dict>
                </plist>
                """
                let script = """
                #!/bin/bash
                set -e
                cp '\(tmpPlist.path)' '\(ShieldConfig.dohDaemonPlistPath)'
                chown root:wheel '\(ShieldConfig.dohDaemonPlistPath)'
                chmod 644 '\(ShieldConfig.dohDaemonPlistPath)'
                /bin/launchctl bootout system '\(ShieldConfig.dohDaemonPlistPath)' 2>/dev/null || true
                /bin/launchctl bootstrap system '\(ShieldConfig.dohDaemonPlistPath)' 2>/dev/null || /bin/launchctl load -w '\(ShieldConfig.dohDaemonPlistPath)' || true
                """
                do {
                    try plist.write(to: tmpPlist, atomically: true, encoding: .utf8)
                    try script.write(to: tmpScript, atomically: true, encoding: .utf8)
                    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tmpScript.path)
                } catch {
                    return (false, error.localizedDescription)
                }
                let out = Self.runPrivilegedScript(tmpScript.path)
                try? FileManager.default.removeItem(at: tmpScript)
                try? FileManager.default.removeItem(at: tmpPlist)
                return out
            }.value
            self.isBusy = false
            self.busyAction = .none
            self.busyText = ""
            self.refreshStatus()
            if result.0 {
                self.setMessage("cloudflared DoH daemon installed. Set DNS to 127.0.0.1 to route traffic through it (check /var/log/pureshield-doh.err if port 53 is busy).", error: false)
            } else {
                self.setMessage(result.1, error: true)
            }
        }
    }

    func removeCloudflaredDoH() {
        guard !isBusy else { return }
        isBusy = true
        busyAction = .disabling
        busyText = "Stopping DoH proxy…"
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (Bool, String) in
                let tmpScript = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("pureshield_doh_rm_\(UUID().uuidString).sh")
                let script = """
                #!/bin/bash
                /bin/launchctl bootout system '\(ShieldConfig.dohDaemonPlistPath)' 2>/dev/null || /bin/launchctl unload '\(ShieldConfig.dohDaemonPlistPath)' 2>/dev/null || true
                rm -f '\(ShieldConfig.dohDaemonPlistPath)'
                """
                do {
                    try script.write(to: tmpScript, atomically: true, encoding: .utf8)
                    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tmpScript.path)
                } catch {
                    return (false, error.localizedDescription)
                }
                let out = Self.runPrivilegedScript(tmpScript.path)
                try? FileManager.default.removeItem(at: tmpScript)
                return out
            }.value
            self.isBusy = false
            self.busyAction = .none
            self.busyText = ""
            self.refreshStatus()
            self.setMessage(result.0 ? "Encrypted DoH proxy daemon stopped." : result.1, error: !result.0)
        }
    }

    func copyEncryptedDNSSetup() {
        let cmd = "brew install cloudflared"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        setMessage("Copied '\(cmd)' to clipboard.", error: false)
    }

    func sendTestWebhook() {
        let cleaned = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let url = URL(string: cleaned) else {
            setMessage("Enter a valid webhook URL first (e.g. ntfy.sh topic).", error: true)
            return
        }
        savePreferences()
        setMessage("Sending test alert…", error: false)

        Task {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 10
            req.httpBody = "PureShield v6.0 test alert — tamper notifications are working.".data(using: .utf8)
            do {
                let (_, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    self.setMessage("Test alert delivered (HTTP \(http.statusCode)). Check your phone/channel!", error: false)
                } else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    self.setMessage("Webhook returned HTTP \(code). Check your URL.", error: true)
                }
            } catch {
                self.setMessage("Webhook failed: \(error.localizedDescription)", error: true)
            }
        }
    }

    func sendDailySummaryWebhook() {
        let cleaned = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let url = URL(string: cleaned) else {
            setMessage("Add a webhook URL in Tools & Sync first to send check-ins.", error: true)
            return
        }
        let body = "PureShield Daily Check-In: \(status.level.title) (\(status.activeLayerCount)/4 layers) • \(streakDays)d \(streakHours)h clean • \(status.tamperEvents.count) tamper event(s) logged."
        setMessage("Sending daily check-in…", error: false)
        Task {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 10
            req.httpBody = body.data(using: .utf8)
            do {
                let (_, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    self.setMessage("Daily check-in sent to your partner (HTTP \(http.statusCode)).", error: false)
                } else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    self.setMessage("Check-in returned HTTP \(code).", error: true)
                }
            } catch {
                self.setMessage("Check-in failed: \(error.localizedDescription)", error: true)
            }
        }
    }

    func exportMobileConfig() {
        savePreferences()
        let cleanedNext = nextDNSID.trimmingCharacters(in: .whitespacesAndNewlines)
        let profileName = cleanedNext.isEmpty ? "PureShield Complete — \(selectedProvider.rawValue)" : "PureShield Complete — NextDNS (\(cleanedNext))"
        let uuidDNS = UUID().uuidString
        let uuidRoot = UUID().uuidString
        let serverIPsXML = selectedProvider.ipv4.map { "<string>\($0)</string>" }.joined(separator: "\n                ")

        let dnsProtocolBlock: String
        if cleanedNext.isEmpty {
            dnsProtocolBlock = """
                        <key>DNSProtocol</key>
                        <string>HTTPS</string>
                        <key>ServerURL</key>
                        <string>https://family.cloudflare-dns.com/dns-query</string>
                        <key>ServerAddresses</key>
                        <array>
                            \(serverIPsXML)
                        </array>
            """
        } else {
            let host = "\(cleanedNext).dns.nextdns.io"
            dnsProtocolBlock = """
                        <key>DNSProtocol</key>
                        <string>TLS</string>
                        <key>ServerName</key>
                        <string>\(host)</string>
            """
        }

        let browserPayloads = ShieldConfig.browserBundleIDs.map { bundleID -> String in
            let u = UUID().uuidString
            return """
                <dict>
                    <key>PayloadDisplayName</key>
                    <string>PureShield Policy (\(bundleID))</string>
                    <key>PayloadIdentifier</key>
                    <string>com.anupam.pureshield.browser.\(bundleID)</string>
                    <key>PayloadType</key>
                    <string>\(bundleID)</string>
                    <key>PayloadUUID</key>
                    <string>\(u)</string>
                    <key>PayloadVersion</key>
                    <integer>1</integer>
                    <key>DnsOverHttpsMode</key>
                    <string>off</string>
                    <key>ForceGoogleSafeSearch</key>
                    <true/>
                    <key>ForceYouTubeRestrict</key>
                    <integer>2</integer>
                </dict>
            """
        }.joined(separator: "\n")

        let ffUUID = UUID().uuidString
        let firefoxPayload = """
            <dict>
                <key>PayloadDisplayName</key>
                <string>PureShield Policy (org.mozilla.firefox)</string>
                <key>PayloadIdentifier</key>
                <string>com.anupam.pureshield.browser.org.mozilla.firefox</string>
                <key>PayloadType</key>
                <string>org.mozilla.firefox</string>
                <key>PayloadUUID</key>
                <string>\(ffUUID)</string>
                <key>PayloadVersion</key>
                <integer>1</integer>
                <key>EnterprisePoliciesEnabled</key>
                <true/>
                <key>DNSOverHTTPS</key>
                <dict>
                    <key>Enabled</key>
                    <false/>
                    <key>Locked</key>
                    <true/>
                </dict>
            </dict>
        """

        let browserXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>PayloadContent</key>
            <array>
        \(browserPayloads)
        \(firefoxPayload)
            </array>
            <key>PayloadDisplayName</key>
            <string>PureShield Browser Lock (Mac)</string>
            <key>PayloadIdentifier</key>
            <string>com.anupam.pureshield.profile.browsers.\(uuidRoot)</string>
            <key>PayloadRemovalDisallowed</key>
            <\(lockProfileRemoval ? "true" : "false")/>
            <key>PayloadScope</key>
            <string>System</string>
            <key>PayloadType</key>
            <string>Configuration</string>
            <key>PayloadUUID</key>
            <string>\(uuidRoot)</string>
            <key>PayloadVersion</key>
            <integer>1</integer>
        </dict>
        </plist>
        """

        let uuidIOSRoot = UUID().uuidString
        let dnsXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>PayloadContent</key>
            <array>
                <dict>
                    <key>DNSSettings</key>
                    <dict>
        \(dnsProtocolBlock)
                    </dict>
                    <key>PayloadDisplayName</key>
                    <string>\(profileName)</string>
                    <key>PayloadIdentifier</key>
                    <string>com.anupam.pureshield.dns.\(uuidDNS)</string>
                    <key>PayloadType</key>
                    <string>com.apple.dnsSettings.managed</string>
                    <key>PayloadUUID</key>
                    <string>\(uuidDNS)</string>
                    <key>PayloadVersion</key>
                    <integer>1</integer>
                </dict>
            </array>
            <key>PayloadDisplayName</key>
            <string>\(profileName) (iOS)</string>
            <key>PayloadIdentifier</key>
            <string>com.anupam.pureshield.profile.iosdns.\(uuidIOSRoot)</string>
            <key>PayloadRemovalDisallowed</key>
            <\(lockProfileRemoval ? "true" : "false")/>
            <key>PayloadType</key>
            <string>Configuration</string>
            <key>PayloadUUID</key>
            <string>\(uuidIOSRoot)</string>
            <key>PayloadVersion</key>
            <integer>1</integer>
        </dict>
        </plist>
        """

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Save Profiles Here"
        panel.message = "Choose a folder to save PureShield-Browsers.mobileconfig and PureShield-iPhone-DNS.mobileconfig."
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")

        guard panel.runModal() == .OK, let folderURL = panel.url else {
            return
        }

        let browserTarget = folderURL.appendingPathComponent("PureShield-Browsers.mobileconfig")
        let dnsTarget = folderURL.appendingPathComponent("PureShield-iPhone-DNS.mobileconfig")
        do {
            try browserXML.write(to: browserTarget, atomically: true, encoding: .utf8)
            try dnsXML.write(to: dnsTarget, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([browserTarget])
            setMessage("Saved PureShield-Browsers.mobileconfig (Mac) + PureShield-iPhone-DNS.mobileconfig (iPhone) to \(folderURL.lastPathComponent).", error: false)
        } catch {
            setMessage("Failed to export .mobileconfig: \(error.localizedDescription)", error: true)
        }
    }

    func exportBrowserExtension() {
        let dir = URL(fileURLWithPath: ShieldConfig.extensionOutputDir)
        let manifest = """
        {
          "manifest_version": 3,
          "name": "PureShield Social Feed Filter",
          "version": "1.0.0",
          "description": "Blurs and hides NSFW-tagged media and posts on Reddit and X.",
          "content_scripts": [
            {
              "matches": ["*://*.reddit.com/*", "*://x.com/*"],
              "js": ["content.js"],
              "run_at": "document_idle"
            }
          ]
        }
        """

        let contentJS = """
        (function () {
          const hideNSFW = () => {
            const host = location.hostname;
            if (host.includes('reddit.com')) {
              document.querySelectorAll('shreddit-post[nsfw], [data-testid="nsfw-badge"]').forEach(el => {
                const card = el.closest('shreddit-post, article') || el;
                card.style.display = 'none';
              });
            }
            if (host.includes('x.com')) {
              document.querySelectorAll('[data-testid="tweet"] span').forEach(span => {
                const txt = (span.textContent || '').toLowerCase();
                if (txt.includes('potentially sensitive content') || txt.includes('sensitive media')) {
                  const tweet = span.closest('[data-testid="tweet"]');
                  if (tweet) tweet.style.display = 'none';
                }
              });
            }
          };
          hideNSFW();
          new MutationObserver(hideNSFW).observe(document.documentElement, { childList: true, subtree: true });
        })();
        """

        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try manifest.write(to: dir.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            try contentJS.write(to: dir.appendingPathComponent("content.js"), atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([dir])
            setMessage("Extension created! Load unpacked folder via chrome://extensions.", error: false)
            refreshStatus()
        } catch {
            setMessage("Failed to export extension: \(error.localizedDescription)", error: true)
        }
    }

    var isCooldownLocked: Bool {
        status.rootUnlockEpoch > Date().timeIntervalSince1970
    }

    var remainingCooldownText: String {
        let remaining = max(0, Int(status.rootUnlockEpoch - Date().timeIntervalSince1970))
        let h = remaining / 3600
        let m = (remaining % 3600) / 60
        let s = remaining % 60
        if h > 0 { return String(format: "%dh %02dm %02ds", h, m, s) }
        return String(format: "%02dm %02ds", m, s)
    }

    func refreshStatus() {
        var next = ShieldStatus()

        if let hosts = try? String(contentsOfFile: "/etc/hosts", encoding: .utf8),
           let startRange = hosts.range(of: ShieldConfig.beginMarker),
           let endRange = hosts.range(of: ShieldConfig.endMarker),
           startRange.lowerBound < endRange.lowerBound {
            let block = String(hosts[startRange.upperBound..<endRange.lowerBound])
            next.hostsActive = true
            next.safeSearchActive = block.contains("forcesafesearch") || block.contains("216.239.38.120")
            next.blockedDomainCount = block.components(separatedBy: .newlines).filter {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix("0.0.0.0 ")
            }.count
        }

        next.watchdogActive = FileManager.default.fileExists(atPath: ShieldConfig.daemonPlistPath) &&
            FileManager.default.fileExists(atPath: ShieldConfig.watchdogScriptPath)

        let profilesOut = runReadOnly("/usr/bin/profiles", ["list"])
        let profileInstalled = profilesOut.contains("com.anupam.pureshield.browser") || profilesOut.contains("com.anupam.pureshield.profile")
        let installedMap: [(path: String, bundleID: String)] = [
            ("/Applications/Google Chrome.app", "com.google.Chrome"),
            ("/Applications/Brave Browser.app", "com.brave.Browser"),
            ("/Applications/Microsoft Edge.app", "com.microsoft.edgemac"),
            ("/Applications/Arc.app", "company.thebrowser.Browser"),
            ("/Applications/Vivaldi.app", "com.vivaldi.Vivaldi"),
            ("/Applications/Chromium.app", "org.chromium.Chromium")
        ]
        var installedCount = 0
        var lockedCount = 0
        var breakdownParts: [String] = []
        for item in installedMap {
            if FileManager.default.fileExists(atPath: item.path) {
                installedCount += 1
                let plistPath = "/Library/Managed Preferences/\(item.bundleID).plist"
                var locked = profileInstalled
                if !locked,
                   let dict = NSDictionary(contentsOfFile: plistPath),
                   let doh = dict["DnsOverHttpsMode"] as? String,
                   doh == "off" {
                    locked = true
                }
                if !locked {
                    let defaultsOut = runReadOnly("/usr/bin/defaults", ["read", "/Library/Managed Preferences/\(item.bundleID)", "DnsOverHttpsMode"])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if defaultsOut == "off" { locked = true }
                }
                let label = URL(fileURLWithPath: item.path).deletingPathExtension().lastPathComponent
                if locked {
                    lockedCount += 1
                    breakdownParts.append("\(label) ✓")
                } else {
                    breakdownParts.append("\(label) ✗")
                }
            }
        }
        if FileManager.default.fileExists(atPath: "/Applications/Firefox.app") {
            installedCount += 1
            let ffPlist = "/Library/Managed Preferences/org.mozilla.firefox.plist"
            var ffLocked = profilesOut.contains("com.anupam.pureshield.browser.org.mozilla.firefox")
            if !ffLocked,
               let dict = NSDictionary(contentsOfFile: ffPlist),
               let doh = dict["DNSOverHTTPS"] as? [String: Any],
               let enabled = doh["Enabled"] as? Bool, !enabled {
                ffLocked = true
            }
            if !ffLocked {
                let dOut = runReadOnly("/usr/bin/defaults", ["read", "/Library/Managed Preferences/org.mozilla.firefox", "EnterprisePoliciesEnabled"])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if dOut == "1" { ffLocked = true }
            }
            if ffLocked {
                next.firefoxPolicyActive = true
                lockedCount += 1
                breakdownParts.append("Firefox ✓")
            } else {
                breakdownParts.append("Firefox ✗")
            }
        }
        next.installedBrowserCount = installedCount
        next.lockedBrowserCount = lockedCount
        next.browserPolicyActive = (installedCount > 0 && lockedCount == installedCount) || (installedCount == 0 && profileInstalled)
        next.browserBreakdown = breakdownParts.isEmpty ? "No Chromium/Firefox apps detected" : breakdownParts.joined(separator: ", ") + " — Safari uses system DNS" 

        let knownVPNs = ["ProtonVPN.app", "NordVPN.app", "Mullvad VPN.app", "Cloudflare WARP.app", "Windscribe.app", "ExpressVPN.app", "Surfshark.app"]
        next.installedVPNApps = knownVPNs.compactMap { name in
            let full = "/Applications/\(name)"
            return FileManager.default.fileExists(atPath: full) ? name.replacingOccurrences(of: ".app", with: "") : nil
        }

        if let data = try? Data(contentsOf: URL(fileURLWithPath: ShieldConfig.configPath)),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let epoch = json["unlockEpoch"] as? TimeInterval {
            next.rootUnlockEpoch = epoch
        }

        if let log = try? String(contentsOfFile: ShieldConfig.tamperLogPath, encoding: .utf8) {
            next.tamperEvents = log.components(separatedBy: .newlines).filter { !$0.isEmpty }.suffix(15).reversed()
        }

        let nwi = runReadOnly("/usr/sbin/scutil", ["--nwi"])
        if nwi.contains("utun") && (nwi.contains("REACHABLE") || nwi.contains("VPN")) {
            next.vpnDetected = nwi.components(separatedBy: .newlines).contains {
                $0.contains("utun") && $0.contains("REACH")
            }
        }

        let services = readNetworkServices()
        next.activeNetworkServices = services
        var dnsServers: [String] = []
        for service in services {
            let out = runReadOnly("/usr/sbin/networksetup", ["-getdnsservers", service])
            let lines = out.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.lowercased().contains("aren't any dns servers") && !$0.lowercased().contains("error") }
            if !lines.isEmpty {
                dnsServers = lines
                break
            }
        }
        if dnsServers.isEmpty {
            let scutil = runReadOnly("/usr/sbin/scutil", ["--dns"])
            for line in scutil.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("nameserver[") {
                    let ip = trimmed.components(separatedBy: ":").dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces)
                    if !ip.isEmpty, !dnsServers.contains(ip) {
                        dnsServers.append(ip)
                    }
                }
            }
        }
        next.currentDNSServers = dnsServers

        if dnsServers.contains("1.1.1.3") || dnsServers.contains("1.0.0.3") {
            next.dnsActive = true
            next.activeDNSProviderName = DNSProvider.cloudflare.rawValue
        } else if dnsServers.contains("185.228.168.168") || dnsServers.contains("185.228.169.168") {
            next.dnsActive = true
            next.activeDNSProviderName = DNSProvider.cleanBrowsing.rawValue
        } else {
            next.dnsActive = false
            next.activeDNSProviderName = dnsServers.isEmpty ? "System Default (DHCP)" : dnsServers.prefix(2).joined(separator: ", ")
        }

        if next.watchdogActive,
           let wd = try? String(contentsOfFile: ShieldConfig.watchdogScriptPath, encoding: .utf8) {
            next.watchdogOutdated = !wd.contains("PureShield v6.0")
        }
        if FileManager.default.fileExists(atPath: ShieldConfig.configPath) {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: ShieldConfig.configPath),
               let isImm = attrs[.immutable] as? Bool {
                next.configImmutable = isImm
            }
        }
        let fm = FileManager.default
        next.extensionGenerated = fm.fileExists(atPath: ShieldConfig.extensionOutputDir + "/manifest.json") &&
            fm.fileExists(atPath: ShieldConfig.extensionOutputDir + "/content.js")
        for proxyPath in ["/opt/homebrew/bin/cloudflared", "/usr/local/bin/cloudflared", "/opt/homebrew/bin/dnscrypt-proxy", "/opt/homebrew/bin/nextdns"] {
            if fm.fileExists(atPath: proxyPath) {
                next.encryptedDNSProxy = URL(fileURLWithPath: proxyPath).lastPathComponent
                next.encryptedDNSRunning = fm.fileExists(atPath: ShieldConfig.dohDaemonPlistPath)
                break
            }
        }
        self.status = next
    }

    private func readNetworkServices() -> [String] {
        let out = runReadOnly("/usr/sbin/networksetup", ["-listallnetworkservices"])
        return out.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                !line.isEmpty &&
                !line.hasPrefix("An asterisk") &&
                !line.hasPrefix("*") &&
                (line.localizedCaseInsensitiveContains("Wi-Fi") ||
                 line.localizedCaseInsensitiveContains("Ethernet") ||
                 line.localizedCaseInsensitiveContains("USB") ||
                 line.localizedCaseInsensitiveContains("Thunderbolt") ||
                 line.localizedCaseInsensitiveContains("LAN"))
            }
    }

    private func runReadOnly(_ path: String, _ args: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    func enableFullProtection() {
        guard !isBusy else { return }
        isBusy = true
        busyAction = .enabling
        busyText = fetchCommunityBlocklist ? "Downloading live NSFW blocklist…" : "Preparing protection…"
        lastMessage = nil
        savePreferences()

        let provider = selectedProvider
        let services = status.activeNetworkServices.isEmpty ? ["Wi-Fi"] : status.activeNetworkServices
        let wantSafeSearch = enableSafeSearchHosts
        let wantWatchdog = enableWatchdog
        let wantBrowserLock = enableBrowserDoHLock
        let wantCommunity = fetchCommunityBlocklist
        let wantImmutable = enableImmutableFlags
        let userDomains = Array(Set(customDomains + packDomains)).sorted()
        let cooldown = cooldownMinutes
        let existingEpoch = status.rootUnlockEpoch
        let cleanedWebhook = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            var communityDomains: [String] = []
            var downloadError: String? = nil

            if wantCommunity {
                let dl = await Self.downloadCommunityBlocklist()
                communityDomains = dl.domains
                downloadError = dl.error
            }

            await MainActor.run {
                self.busyText = "Applying system locks (approve Touch ID)…"
            }

            let mergedDomains = Array(Set(userDomains + communityDomains)).sorted()
            let hostsBlock = Self.buildHostsBlock(safeSearch: wantSafeSearch, domains: mergedDomains)
            let unlockEpoch: TimeInterval = max(existingEpoch, cooldown > 0 ? Date().addingTimeInterval(TimeInterval(cooldown * 60)).timeIntervalSince1970 : 0)
            let primaryIP = provider.primaryIPv4
            let allIPs = provider.allIPs
            let providerName = provider.rawValue

            let result = await Task.detached(priority: .userInitiated) { () -> (Bool, String) in
                let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
                let uid = UUID().uuidString
                let tempScript = tmpDir.appendingPathComponent("pureshield_enable_\(uid).sh")
                let tempBlock = tmpDir.appendingPathComponent("pureshield_block_\(uid).txt")
                let tempCache = tmpDir.appendingPathComponent("pureshield_cache_\(uid).txt")
                let tempCustom = tmpDir.appendingPathComponent("pureshield_custom_\(uid).txt")
                let tempConfig = tmpDir.appendingPathComponent("pureshield_config_\(uid).json")
                let tempWatchdog = tmpDir.appendingPathComponent("pureshield_watchdog_\(uid).sh")
                let tempPlist = tmpDir.appendingPathComponent("pureshield_daemon_\(uid).plist")

                do {
                    try hostsBlock.write(to: tempBlock, atomically: true, encoding: .utf8)
                    try communityDomains.joined(separator: "\n").write(to: tempCache, atomically: true, encoding: .utf8)
                    try userDomains.joined(separator: "\n").write(to: tempCustom, atomically: true, encoding: .utf8)

                    let configObj: [String: Any] = [
                        "provider": providerName,
                        "primaryIPv4": primaryIP,
                        "dnsIPs": allIPs,
                        "unlockEpoch": unlockEpoch,
                        "watchdogEnabled": wantWatchdog,
                        "browserLockEnabled": wantBrowserLock,
                        "immutable": wantImmutable,
                        "webhookURL": cleanedWebhook,
                        "domainCount": mergedDomains.count,
                        "safeSearchEnabled": wantSafeSearch
                    ]
                    let configData = try JSONSerialization.data(withJSONObject: configObj, options: [.prettyPrinted])
                    try configData.write(to: tempConfig)

                    let watchdogScript = Self.buildWatchdogScript(primaryIP: primaryIP, dnsIPs: allIPs, safeSearch: wantSafeSearch, webhookURL: cleanedWebhook, immutable: wantImmutable)
                    try watchdogScript.write(to: tempWatchdog, atomically: true, encoding: .utf8)

                    let daemonPlist = Self.buildLaunchDaemonPlist()
                    try daemonPlist.write(to: tempPlist, atomically: true, encoding: .utf8)
                } catch {
                    return (false, "Could not prepare system files: \(error.localizedDescription)")
                }

                var lines: [String] = [
                    "#!/bin/bash",
                    "set -e",
                    "mkdir -p '\(ShieldConfig.supportDir)'",
                    "chmod 755 '\(ShieldConfig.supportDir)'",
                    "/usr/bin/chflags nouchg '\(ShieldConfig.hostsBlockPath)' '\(ShieldConfig.watchdogScriptPath)' '\(ShieldConfig.configPath)' 2>/dev/null || true",
                    "cp '\(tempBlock.path)' '\(ShieldConfig.hostsBlockPath)'",
                    "chmod 644 '\(ShieldConfig.hostsBlockPath)'",
                    "cp '\(tempCustom.path)' '\(ShieldConfig.customDomainsFilePath)'",
                    "chmod 644 '\(ShieldConfig.customDomainsFilePath)'",
                    "cp '\(tempConfig.path)' '\(ShieldConfig.configPath)'",
                    "chmod 644 '\(ShieldConfig.configPath)'",
                    "touch '\(ShieldConfig.tamperLogPath)'",
                    "chmod 644 '\(ShieldConfig.tamperLogPath)'"
                ]

                if !communityDomains.isEmpty {
                    lines.append("cp '\(tempCache.path)' '\(ShieldConfig.blocklistCachePath)'")
                    lines.append("chmod 644 '\(ShieldConfig.blocklistCachePath)'")
                }

                let ipArgs = allIPs.joined(separator: " ")
                for svc in services {
                    let escaped = svc.replacingOccurrences(of: "'", with: "'\\''")
                    lines.append("/usr/sbin/networksetup -setdnsservers '\(escaped)' \(ipArgs) || true")
                }

                lines.append("""
                /usr/bin/python3 - <<'PY'
                import pathlib, re
                hosts_path = pathlib.Path('/etc/hosts')
                block_path = pathlib.Path('\(ShieldConfig.hostsBlockPath)')
                content = hosts_path.read_text(encoding='utf-8', errors='ignore')
                pattern = re.compile(r'\\n?# BEGIN PURESHIELD MANAGED BLOCK.*?# END PURESHIELD MANAGED BLOCK\\n?', re.S)
                cleaned = re.sub(pattern, '\\n', content).rstrip() + '\\n\\n'
                block = block_path.read_text(encoding='utf-8').strip() + '\\n'
                hosts_path.write_text(cleaned + block, encoding='utf-8')
                PY
                """)

                if wantBrowserLock {
                    lines.append("mkdir -p '/Library/Managed Preferences'")
                    for bundleID in ShieldConfig.browserBundleIDs {
                        let plist = "/Library/Managed Preferences/\(bundleID).plist"
                        lines.append("/usr/bin/defaults write '\(plist)' DnsOverHttpsMode -string 'off' || true")
                        lines.append("/usr/bin/defaults write '\(plist)' ForceGoogleSafeSearch -bool true || true")
                        lines.append("/usr/bin/defaults write '\(plist)' ForceYouTubeRestrict -int 2 || true")
                        lines.append("chmod 644 '\(plist)' || true")
                    }
                    lines.append("/usr/bin/killall cfprefsd 2>/dev/null || true")
                    lines.append("/usr/bin/defaults write '/Library/Managed Preferences/org.mozilla.firefox.plist' EnterprisePoliciesEnabled -bool true || true")
                    lines.append("/usr/bin/defaults write '/Library/Managed Preferences/org.mozilla.firefox.plist' DNSOverHTTPS -dict Enabled -bool false Locked -bool true || true")
                    lines.append("chmod 644 '/Library/Managed Preferences/org.mozilla.firefox.plist' || true")
                }

                if wantWatchdog {
                    lines.append("cp '\(tempWatchdog.path)' '\(ShieldConfig.watchdogScriptPath)'")
                    lines.append("chmod 755 '\(ShieldConfig.watchdogScriptPath)'")
                    lines.append("cp '\(tempPlist.path)' '\(ShieldConfig.daemonPlistPath)'")
                    lines.append("chown root:wheel '\(ShieldConfig.daemonPlistPath)'")
                    lines.append("chmod 644 '\(ShieldConfig.daemonPlistPath)'")
                    lines.append("/bin/launchctl bootout system '\(ShieldConfig.daemonPlistPath)' 2>/dev/null || true")
                    lines.append("/bin/launchctl bootstrap system '\(ShieldConfig.daemonPlistPath)' 2>/dev/null || /bin/launchctl load -w '\(ShieldConfig.daemonPlistPath)' || true")
                }

                if wantImmutable {
                    lines.append("/usr/bin/chflags uchg '\(ShieldConfig.hostsBlockPath)' '\(ShieldConfig.watchdogScriptPath)' '\(ShieldConfig.configPath)' 2>/dev/null || true")
                }

                lines.append("/usr/bin/dscacheutil -flushcache || true")
                lines.append("/usr/bin/killall -HUP mDNSResponder || true")

                let script = lines.joined(separator: "\n") + "\n"
                do {
                    try script.write(to: tempScript, atomically: true, encoding: .utf8)
                    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tempScript.path)
                } catch {
                    return (false, "Could not prepare installer script: \(error.localizedDescription)")
                }

                let outcome = Self.runPrivilegedScript(tempScript.path)
                for p in [tempScript, tempBlock, tempCache, tempCustom, tempConfig, tempWatchdog, tempPlist] {
                    try? FileManager.default.removeItem(at: p)
                }
                return outcome
            }.value

            self.isBusy = false
            self.busyAction = .none
            self.busyText = ""
            self.refreshStatus()
            if result.0 {
                if let err = downloadError {
                    self.setMessage("Applied \(self.status.activeLayerCount)/4 layers — blocklist download failed (\(err)).", error: true)
                } else if self.status.level == .full {
                    let extra = communityDomains.isEmpty ? "" : " (\(Self.formatCount(communityDomains.count)) domains blocked)"
                    self.setMessage("All 4 layers verified locked with \(providerName)\(extra).", error: false)
                } else {
                    let missing = self.status.missingLayers.joined(separator: ", ")
                    self.setMessage("Applied \(self.status.activeLayerCount)/4 layers. Still missing: \(missing). Install PureShield-Browsers.mobileconfig from Tools & Sync.", error: true)
                }
            } else {
                self.setMessage(result.1, error: true)
            }
        }
    }

    func disableProtection() {
        guard !isBusy else { return }
        if let blocked = disableBlockedReason {
            setMessage(blocked, error: true)
            return
        }
        if hasPartnerPIN && !verifyPartnerPIN(disablePINInput) {
            setMessage("Incorrect Partner PIN. Disabling PureShield is locked.", error: true)
            return
        }
        isBusy = true
        busyAction = .disabling
        busyText = "Removing…"
        lastMessage = nil
        let reasonText = disableReason.trimmingCharacters(in: .whitespacesAndNewlines)
        showDisableGate = false
        disableReason = ""
        disablePINInput = "" 

        let services = status.activeNetworkServices.isEmpty ? ["Wi-Fi"] : status.activeNetworkServices
        let cleanedWebhook = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (Bool, String) in
                let tempScript = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("pureshield_disable_\(UUID().uuidString).sh")
                var lines: [String] = [
                    "#!/bin/bash",
                    "set -e",
                    "/usr/bin/chflags nouchg '\(ShieldConfig.hostsBlockPath)' '\(ShieldConfig.watchdogScriptPath)' '\(ShieldConfig.configPath)' 2>/dev/null || true",
                    "/bin/launchctl bootout system '\(ShieldConfig.daemonPlistPath)' 2>/dev/null || /bin/launchctl unload '\(ShieldConfig.daemonPlistPath)' 2>/dev/null || true"
                ]

                if !cleanedWebhook.isEmpty {
                    let esc = cleanedWebhook.replacingOccurrences(of: "'", with: "'\\''")
                    let msg = reasonText.isEmpty ? "PureShield disabled on macOS" : "PureShield disabled: \(reasonText.replacingOccurrences(of: "'", with: ""))"
                    lines.append("/usr/bin/curl -fsS --max-time 6 -X POST -d '\(msg)' '\(esc)' >/dev/null 2>&1 || true")
                }

                lines.append("rm -f '\(ShieldConfig.daemonPlistPath)' '\(ShieldConfig.watchdogScriptPath)' '\(ShieldConfig.hostsBlockPath)' '\(ShieldConfig.blocklistCachePath)' '\(ShieldConfig.customDomainsFilePath)' '\(ShieldConfig.configPath)'")

                for svc in services {
                    let escaped = svc.replacingOccurrences(of: "'", with: "'\\''")
                    lines.append("/usr/sbin/networksetup -setdnsservers '\(escaped)' Empty || true")
                }

                for bundleID in ShieldConfig.browserBundleIDs {
                    let plist = "/Library/Managed Preferences/\(bundleID).plist"
                    lines.append("/usr/bin/defaults delete '\(plist)' DnsOverHttpsMode 2>/dev/null || true")
                    lines.append("/usr/bin/defaults delete '\(plist)' ForceGoogleSafeSearch 2>/dev/null || true")
                    lines.append("/usr/bin/defaults delete '\(plist)' ForceYouTubeRestrict 2>/dev/null || true")
                }
                lines.append("/usr/bin/killall cfprefsd 2>/dev/null || true")
                lines.append("/usr/bin/defaults delete '/Library/Managed Preferences/org.mozilla.firefox.plist' DNSOverHTTPS 2>/dev/null || true")
                lines.append("/usr/bin/defaults delete '/Library/Managed Preferences/org.mozilla.firefox.plist' EnterprisePoliciesEnabled 2>/dev/null || true")

                lines.append("""
                /usr/bin/python3 - <<'PY'
                import pathlib, re
                hosts_path = pathlib.Path('/etc/hosts')
                content = hosts_path.read_text(encoding='utf-8', errors='ignore')
                pattern = re.compile(r'\\n?# BEGIN PURESHIELD MANAGED BLOCK.*?# END PURESHIELD MANAGED BLOCK\\n?', re.S)
                cleaned = re.sub(pattern, '\\n', content).rstrip() + '\\n'
                hosts_path.write_text(cleaned, encoding='utf-8')
                PY
                """)

                lines.append("/usr/bin/dscacheutil -flushcache || true")
                lines.append("/usr/bin/killall -HUP mDNSResponder || true")

                let script = lines.joined(separator: "\n") + "\n"
                do {
                    try script.write(to: tempScript, atomically: true, encoding: .utf8)
                    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tempScript.path)
                } catch {
                    return (false, "Could not prepare removal script: \(error.localizedDescription)")
                }

                let outcome = Self.runPrivilegedScript(tempScript.path)
                try? FileManager.default.removeItem(at: tempScript)
                return outcome
            }.value

            self.isBusy = false
            self.busyAction = .none
            self.busyText = ""
            if result.0 {
                self.setMessage("Watchdog removed, browser policies cleared & DNS reset.", error: false)
            } else {
                self.setMessage(result.1, error: true)
            }
            self.refreshStatus()
        }
    }

    nonisolated private static func downloadCommunityBlocklist() async -> (domains: [String], error: String?) {
        guard let url = URL(string: ShieldConfig.communityListURL) else {
            return ([], "Invalid blocklist URL")
        }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 25
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                return ([], "No HTTP response")
            }
            guard http.statusCode == 200 else {
                return ([], "HTTP \(http.statusCode)")
            }
            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                return ([], "Empty response")
            }
            let parsed = parseDomains(from: text)
            if parsed.isEmpty {
                return ([], "No valid domains parsed")
            }
            return (parsed, nil)
        } catch {
            return ([], error.localizedDescription)
        }
    }

    nonisolated private static func parseDomains(from text: String) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            let candidate: String
            if parts.count >= 2 && (parts[0] == "0.0.0.0" || parts[0] == "127.0.0.1") {
                candidate = String(parts[1])
            } else {
                candidate = String(parts[0])
            }
            if candidate == "localhost" || candidate == "broadcasthost" || candidate == "local" || !candidate.contains(".") || candidate.hasPrefix("#") {
                continue
            }
            let base = candidate.hasPrefix("www.") ? String(candidate.dropFirst(4)) : candidate
            if !seen.contains(base) {
                seen.insert(base)
                result.append(base)
            }
        }
        return result
    }

    nonisolated private static func buildHostsBlock(safeSearch: Bool, domains: [String]) -> String {
        var lines: [String] = [ShieldConfig.beginMarker]
        if safeSearch {
            lines.append("# Force SafeSearch & YouTube Strict Restricted Mode")
            lines.append("216.239.38.120 www.google.com google.com www.google.co.in google.co.in www.google.co.uk google.co.uk www.google.ca www.google.com.au forcesafesearch.google.com")
            lines.append("216.239.38.120 www.youtube.com m.youtube.com youtubei.googleapis.com www.youtube-nocookie.com restrict.youtube.com")
            lines.append("204.79.197.220 www.bing.com bing.com strict.bing.com")
            lines.append("52.142.124.215 duckduckgo.com www.duckduckgo.com safe.duckduckgo.com")
        }
        if !domains.isEmpty {
            lines.append("# Blocked domains (\(domains.count))")
            for domain in domains {
                lines.append("0.0.0.0 \(domain)")
                lines.append("0.0.0.0 www.\(domain)")
            }
        }
        lines.append(ShieldConfig.endMarker)
        return lines.joined(separator: "\n")
    }

    nonisolated private static func buildWatchdogScript(primaryIP: String, dnsIPs: [String], safeSearch: Bool, webhookURL: String, immutable: Bool) -> String {
        let ips = dnsIPs.joined(separator: " ")
        let safeFlag = safeSearch ? "1" : "0"
        let immFlag = immutable ? "1" : "0"
        let escapedHook = webhookURL.replacingOccurrences(of: "'", with: "'\\''")
        return """
        #!/bin/bash
        # PureShield v6.0 Root Watchdog — DNS, hosts, VPN tunnel alert & policy drift — strict provider, tamper logging, webhook alerts & 7-day auto-refresh
        BLOCK_FILE="\(ShieldConfig.hostsBlockPath)"
        CACHE_FILE="\(ShieldConfig.blocklistCachePath)"
        CUSTOM_FILE="\(ShieldConfig.customDomainsFilePath)"
        TAMPER_LOG="\(ShieldConfig.tamperLogPath)"
        LIST_URL="\(ShieldConfig.communityListURL)"
        PRIMARY_IP="\(primaryIP)"
        TARGET_DNS="\(ips)"
        SAFE_SEARCH="\(safeFlag)"
        IMMUTABLE="\(immFlag)"
        WEBHOOK='\(escapedHook)'
        CHANGED=0

        log_tamper() {
          local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
          echo "$msg" >> "$TAMPER_LOG" 2>/dev/null || true
          if [[ -n "$WEBHOOK" ]]; then
            /usr/bin/curl -fsS --max-time 6 -X POST -d "PureShield Tamper Alert: $1" "$WEBHOOK" >/dev/null 2>&1 || true
          fi
        }

        # 1. Strict DNS enforcement
        while IFS= read -r svc; do
          [[ -z "$svc" || "$svc" == An\\ asterisk* || "$svc" == \\** ]] && continue
          case "$svc" in
            *Wi-Fi*|*Ethernet*|*USB*|*Thunderbolt*|*LAN*)
              CURRENT=$(/usr/sbin/networksetup -getdnsservers "$svc" 2>/dev/null | tr '\\n' ' ')
              if [[ "$CURRENT" != *"$PRIMARY_IP"* ]]; then
                /usr/sbin/networksetup -setdnsservers "$svc" $TARGET_DNS 2>/dev/null || true
                CHANGED=1
                log_tamper "DNS healed on $svc"
              fi
              ;;
          esac
        done < <(/usr/sbin/networksetup -listallnetworkservices 2>/dev/null)

        # 2. Weekly auto-refresh of community blocklist
        if [[ -f "$CACHE_FILE" ]] && [[ -n "$(/usr/bin/find "$CACHE_FILE" -mtime +7 2>/dev/null)" ]]; then
          TMP_DL="/tmp/pureshield_refresh_$$.txt"
          if /usr/bin/curl -fsSL --max-time 25 "$LIST_URL" -o "$TMP_DL" 2>/dev/null; then
            /usr/bin/chflags nouchg "$BLOCK_FILE" 2>/dev/null || true
            /usr/bin/python3 - "$TMP_DL" "$CACHE_FILE" "$CUSTOM_FILE" "$BLOCK_FILE" "$SAFE_SEARCH" <<'PY'
        import sys, pathlib
        dl_p, cache_p, custom_p, block_p, safe_flag = sys.argv[1:6]
        seen = set()
        domains = []
        def add_lines(txt):
            for raw in txt.splitlines():
                line = raw.strip().lower()
                if not line or line.startswith('#'): continue
                parts = line.split()
                cand = parts[1] if len(parts) >= 2 and parts[0] in ('0.0.0.0','127.0.0.1') else parts[0]
                if cand in ('localhost','broadcasthost','local') or '.' not in cand or cand.startswith('#'): continue
                base = cand[4:] if cand.startswith('www.') else cand
                if base not in seen:
                    seen.add(base)
                    domains.append(base)
        add_lines(pathlib.Path(dl_p).read_text(encoding='utf-8', errors='ignore'))
        if len(domains) > 1000:
            pathlib.Path(cache_p).write_text('\\n'.join(domains), encoding='utf-8')
            cp = pathlib.Path(custom_p)
            if cp.exists():
                add_lines(cp.read_text(encoding='utf-8', errors='ignore'))
            out = ['# BEGIN PURESHIELD MANAGED BLOCK']
            if safe_flag == '1':
                out.append('# Force SafeSearch & YouTube Strict Restricted Mode')
                out.append('216.239.38.120 www.google.com google.com www.google.co.in google.co.in www.google.co.uk google.co.uk www.google.ca www.google.com.au forcesafesearch.google.com')
                out.append('216.239.38.120 www.youtube.com m.youtube.com youtubei.googleapis.com www.youtube-nocookie.com restrict.youtube.com')
                out.append('204.79.197.220 www.bing.com bing.com strict.bing.com')
                out.append('52.142.124.215 duckduckgo.com www.duckduckgo.com safe.duckduckgo.com')
            out.append(f'# Blocked domains ({len(domains)})')
            for d in sorted(domains):
                out.append(f'0.0.0.0 {d}')
                out.append(f'0.0.0.0 www.{d}')
            out.append('# END PURESHIELD MANAGED BLOCK')
            pathlib.Path(block_p).write_text('\\n'.join(out), encoding='utf-8')
        PY
            rm -f "$TMP_DL"
            if [[ "$IMMUTABLE" -eq 1 ]]; then
              /usr/bin/chflags uchg "$BLOCK_FILE" 2>/dev/null || true
            fi
            CHANGED=1
          fi
        fi

        # 3. Restore /etc/hosts managed block if missing
        if [[ -f "$BLOCK_FILE" ]]; then
          if ! /usr/bin/grep -q "# BEGIN PURESHIELD MANAGED BLOCK" /etc/hosts 2>/dev/null; then
            /usr/bin/python3 - <<'PY'
        import pathlib, re
        hp = pathlib.Path('/etc/hosts')
        bp = pathlib.Path('\(ShieldConfig.hostsBlockPath)')
        c = hp.read_text(encoding='utf-8', errors='ignore')
        c = re.sub(r'\\n?# BEGIN PURESHIELD MANAGED BLOCK.*?# END PURESHIELD MANAGED BLOCK\\n?', '\\n', c, flags=re.S).rstrip() + '\\n\\n'
        hp.write_text(c + bp.read_text(encoding='utf-8').strip() + '\\n', encoding='utf-8')
        PY
            CHANGED=1
            log_tamper "/etc/hosts managed block restored"
          fi
        fi

        # 4. Active VPN tunnel detection (deduplicated alert)
        VPN_STATE_FILE="/tmp/pureshield_vpn_state"
        if /usr/sbin/scutil --nwi 2>/dev/null | /usr/bin/grep -E "utun.*REACH" >/dev/null 2>&1; then
          if [[ ! -f "$VPN_STATE_FILE" ]]; then
            echo "on" > "$VPN_STATE_FILE"
            log_tamper "Active VPN tunnel (utun) detected — may bypass local DNS"
          fi
        else
          rm -f "$VPN_STATE_FILE" 2>/dev/null || true
        fi

        # 5. Browser policy drift check (managed preferences — deduplicated alert)
        POLICY_STATE_FILE="/tmp/pureshield_policy_state"
        if [[ -d "/Applications/Firefox.app" ]] && [[ ! -f "/Library/Managed Preferences/org.mozilla.firefox.plist" ]]; then
          if [[ ! -f "$POLICY_STATE_FILE" ]]; then
            echo "missing" > "$POLICY_STATE_FILE"
            log_tamper "Firefox managed policy missing — DoH may be bypassable"
          fi
        else
          rm -f "$POLICY_STATE_FILE" 2>/dev/null || true
        fi

        if [[ "$CHANGED" -eq 1 ]]; then
          /usr/bin/dscacheutil -flushcache 2>/dev/null || true
          /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true
        fi
        """
    }

    nonisolated private static func buildLaunchDaemonPlist() -> String {
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(ShieldConfig.daemonLabel)</string>
            <key>ProgramArguments</key>
            <array>
                <string>/bin/bash</string>
                <string>\(ShieldConfig.watchdogScriptPath)</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>StartInterval</key>
            <integer>30</integer>
            <key>StandardErrorPath</key>
            <string>/var/log/pureshield-watchdog.err</string>
        </dict>
        </plist>
        """
    }

    nonisolated private static func runPrivilegedScript(_ scriptPath: String) -> (Bool, String) {
        let appleScript = "do shell script \"/bin/bash \(scriptPath)\" with administrator privileges"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", appleScript]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                return (true, "OK")
            } else {
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Authorization canceled or failed."
                if errText.contains("-128") || errText.localizedCaseInsensitiveContains("cancel") {
                    return (false, "Admin prompt canceled. No changes were made.")
                }
                return (false, errText)
            }
        } catch {
            return (false, "Failed to run admin prompt: \(error.localizedDescription)")
        }
    }

    private func setMessage(_ msg: String, error: Bool) {
        self.lastMessage = msg
        self.isError = error
    }

    func openURL(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
