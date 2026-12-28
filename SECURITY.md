# Security & Threat Model

PureShield is designed for **self-protection and friction-based deterrence** — no subscriptions, no cloud accounts, and no telemetry.

## Defense-in-Depth Layers
1. **System DNS Filtering:** Forces Cloudflare for Families (`1.1.1.3` / `1.0.0.3`) or CleanBrowsing Adult (`185.228.168.168`) across active network interfaces.
2. **Hosts Blocklist + SafeSearch:** Pulls the live [StevenBlack adult hosts list](https://github.com/StevenBlack/hosts) (120,000+ domains) and enforces Google, YouTube, Bing, and DuckDuckGo SafeSearch.
3. **Browser DoH Bypass Lock:** Disables DNS-over-HTTPS via OS-native enterprise policies for Chrome, Brave, Edge, Arc, Vivaldi, Chromium, and Firefox.
4. **Self-Healing Watchdog:** Runs every 30s (macOS LaunchDaemon), 60s (Linux systemd timer), or 5m (Windows Scheduled Task) to restore DNS/hosts if removed.
5. **Immutable Flags & Tamper Logging:** Uses `chflags uchg` (macOS) on `hosts.block`, `watchdog.sh`, and `config.json`, and supports optional webhook alerts (`ntfy.sh`, Discord, Slack).

## Honest Limitations
- **Local Administrator Access:** Any user with root/admin credentials can ultimately undo local controls. Pair PureShield with an accountability webhook (`ntfy.sh`) or cooldown lock.
- **VPNs:** Connecting a VPN tunnel (`utun` / WireGuard / OpenVPN) routes around local DNS and hosts filtering. PureShield detects and logs active VPN tunnels on macOS.
- **macOS 26.1+ / 27.x Manual DoH Profiles:** Apple rejects manual installation of `com.apple.dnsSettings.managed` profiles with a VPN Service error. PureShield splits browser policy (`.mobileconfig`) from iOS DNS profiles and flags plaintext UDP port 53 honestly.
- **Profile Removal Flag:** `PayloadRemovalDisallowed` is only strictly enforced by macOS on supervised/MDM-enrolled devices.

## Reporting Issues
Please open a GitHub issue for bugs or bypass reports. Never commit private webhook URLs, personal blocklists, or credentials.
