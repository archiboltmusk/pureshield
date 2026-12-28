# PureShield

**One-click, open-source adult content blocker for macOS, Windows & Linux.**  
Zero subscriptions. Zero tracking. 100% local, layered defense with self-healing watchdogs, browser DoH locks, and instant phone tamper alerts.

---

## Features

- **Native macOS App (v5.0 — Apple Liquid Glass UI):** Built in SwiftUI with frosted glass surfaces, specular rim lighting, menu bar live layer counter (`4/4`), **3-step First-Run Onboarding**, clean-day streak tracker, and a **60s Urge Reset** breathing timer.
- **One-Click Windows Setup:** `windows/PureShield-Enable.bat` auto-elevates via UAC, locks DNS, applies 120k+ hosts rules + SafeSearch, disables browser DoH via Registry, and installs a 5-minute Scheduled Task watchdog.
- **One-Click Linux Setup:** `linux/pureshield.sh` configures `systemd-resolved` / NetworkManager, hosts blocklist + SafeSearch, Chromium & Firefox enterprise policies, and a 60-second `systemd` timer.
- **Reddit & X Social Feed Filter:** Bundled Manifest V3 extension (`browser-extension/`) hides NSFW-tagged posts and sensitive media.
- **Tamper Accountability:** Optional webhook alerts via [`ntfy.sh`](https://ntfy.sh), Discord, or Slack notify your phone whenever DNS is altered, a VPN tunnel connects, or policies drift.

---

## Quick Start

### macOS (Apple Liquid Glass App)

```bash
APP_DIR="$(pwd)"
BUILD="$APP_DIR/build/PureShield.app"
mkdir -p "$BUILD/Contents/MacOS" "$BUILD/Contents/Resources"
cp Info.plist "$BUILD/Contents/Info.plist"
cp AppIcon.icns "$BUILD/Contents/Resources/AppIcon.icns"

swiftc -O -parse-as-library \
  -framework SwiftUI -framework AppKit -framework Combine -framework UniformTypeIdentifiers \
  PureShieldApp.swift ContentView.swift ShieldEngine.swift \
  -o "$BUILD/Contents/MacOS/PureShield"

codesign --force --deep --sign - "$BUILD"
cp -R "$BUILD" /Applications/PureShield.app
open /Applications/PureShield.app
```

Follow the **3-step onboarding** and approve one Touch ID / admin prompt. Optionally export `PureShield-Browsers.mobileconfig` (Chrome, Brave, Edge, Arc, Vivaldi, Chromium & Firefox) and `PureShield-iPhone-DNS.mobileconfig` from **Tools & Sync**.

### Windows (10 / 11)

1. Download or clone this repo.
2. Double-click **`windows\PureShield-Enable.bat`** and approve the Administrator prompt.
3. Restart your open browsers.

To disable later, run `windows\PureShield-Disable.ps1` as Administrator.

### Linux (Ubuntu / Debian / Fedora / Arch)

```bash
sudo bash linux/pureshield.sh enable
```

Check status or remove cleanly:

```bash
sudo bash linux/pureshield.sh status
sudo bash linux/pureshield.sh disable
```

---

## Phone Alerts (`ntfy.sh`) — 30 Seconds

1. Install the free **ntfy** app on iOS or Android.
2. In **PureShield → Tools & Sync**, click **New** to generate a random private topic URL.
3. Subscribe to that topic name inside the **ntfy** app.
4. Click **Test** — your phone buzzes immediately on any tamper event or VPN connect.

---

## Browser Extension (Reddit & X)

1. Open `chrome://extensions` (or `edge://extensions`, `brave://extensions`).
2. Enable **Developer Mode**.
3. Click **Load unpacked** and select the `browser-extension/` folder.

---

## Make It Virtually Unbeatable (Free Multi-Device Stack)

Pair **PureShield** with a friend's **`ntfy.sh`** phone alert, **iPhone Screen Time / Android Private DNS**, and **router-level `1.1.1.3`** — see the full 3-minute guide in [`docs/MULTI_DEVICE_SETUP.md`](docs/MULTI_DEVICE_SETUP.md).

---

## License

[MIT](LICENSE)
