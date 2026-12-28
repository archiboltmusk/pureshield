# Multi-Device Unbeatable Setup (Mac + Phone + Router + Friend Accountability)

DNS/hosts blocking on one laptop is good — pairing it with **social accountability** and **phone/router filtering** beats 99% of paid blockers for free.

## 1. Real Accountability (`ntfy.sh` to a Trusted Friend)
1. Install the free **ntfy** app on **your friend's or family member's phone** (iOS / Android).
2. In **PureShield → Tools & Sync**, click **New** to generate a random topic (e.g. `pureshield-a8k2m9q1z4b7`).
3. Give that topic name to your accountability partner so they subscribe in **ntfy**.
4. Click **Test** — confirm their phone buzzes.
5. Now any DNS change, VPN connection, policy removal, or PureShield **Disable** (with your typed reason) sends them an instant push alert.

## 2. iPhone / iPad Protection
- **Option A (PureShield Profile):** In **PureShield → Tools & Sync**, export `PureShield-iPhone-DNS.mobileconfig`, AirDrop it to your iPhone, and install via **Settings → General → VPN & Device Management**.
- **Option B (Screen Time Lock):** Enable **Settings → Screen Time → Content & Privacy Restrictions → App Store, Media, Web & Games → Web Content → Limit Adult Websites**, and have your accountability partner set the 4-digit Screen Time passcode.

## 3. Android Protection
1. Open **Settings → Network & internet → Private DNS**.
2. Choose **Private DNS provider hostname**.
3. Enter `family.cloudflare-dns.com` (or your personal NextDNS endpoint) and save.

## 4. Home Wi-Fi Router Level (Covers Every Device)
1. Log in to your router admin page (typically `192.168.1.1` or `192.168.0.1`).
2. Set Primary / Secondary DNS to:
   - **Cloudflare for Families:** `1.1.1.3` / `1.0.0.3` (IPv6: `2606:4700:4700::1113` / `2606:4700:4700::1003`)
   - **or CleanBrowsing Adult:** `185.228.168.168` / `185.228.169.168`
3. Reboot the router. Every phone, tablet, smart TV, and laptop on your Wi-Fi is now filtered.
