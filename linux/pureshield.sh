#!/usr/bin/env bash
# PureShield for Linux — One-click adult content blocker (Ubuntu/Debian/Fedora/Arch)
# Usage: sudo ./pureshield.sh [enable|disable|status] [cloudflare|cleanbrowsing]

set -euo pipefail

CMD="${1:-enable}"
PROVIDER="${2:-cloudflare}"

BEGIN_MARKER="# BEGIN PURESHIELD MANAGED BLOCK"
END_MARKER="# END PURESHIELD MANAGED BLOCK"
SUPPORT_DIR="/etc/pureshield"
BLOCK_FILE="$SUPPORT_DIR/hosts.block"
WATCHDOG="/usr/local/bin/pureshield-watchdog"
LIST_URL="https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn/hosts"

if [[ "$PROVIDER" == "cleanbrowsing" ]]; then
  DNS_V4="185.228.168.168 185.228.169.168"
  DNS_V6="2a0d:2a00:1:: 2a0d:2a00:2::"
  PRIMARY="185.228.168.168"
else
  DNS_V4="1.1.1.3 1.0.0.3"
  DNS_V6="2606:4700:4700::1113 2606:4700:4700::1003"
  PRIMARY="1.1.1.3"
fi

require_root() {
  if [[ "$EUID" -ne 0 ]]; then
    echo "Please run as root: sudo $0 $CMD" >&2
    exit 1
  fi
}

status_check() {
  echo "=== PureShield Linux Status ==="
  grep -q "$BEGIN_MARKER" /etc/hosts && echo "Hosts Blocklist : ACTIVE" || echo "Hosts Blocklist : OFF"
  grep -q "$PRIMARY" /etc/resolv.conf 2>/dev/null && echo "DNS Filter      : ACTIVE ($PRIMARY)" || echo "DNS Filter      : CHECK (systemd-resolved/NM)"
  [[ -f /etc/opt/chrome/policies/managed/pureshield.json ]] && echo "Browser DoH Lock: ACTIVE" || echo "Browser DoH Lock: OFF"
  systemctl is-active --quiet pureshield-watchdog.timer 2>/dev/null && echo "Watchdog Timer  : ACTIVE (60s)" || echo "Watchdog Timer  : OFF"
}

enable_shield() {
  require_root
  mkdir -p "$SUPPORT_DIR"

  echo "[1/5] Downloading live adult blocklist..."
  TMP_DL="$(mktemp)"
  curl -fsSL --max-time 30 "$LIST_URL" -o "$TMP_DL"

  python3 - "$TMP_DL" "$BLOCK_FILE" <<'PY'
import sys, pathlib
dl_p, out_p = sys.argv[1], sys.argv[2]
seen = set()
for raw in pathlib.Path(dl_p).read_text(encoding='utf-8', errors='ignore').splitlines():
    line = raw.strip().lower()
    if not line or line.startswith('#'): continue
    parts = line.split()
    if len(parts) >= 2 and parts[0] in ('0.0.0.0', '127.0.0.1'):
        d = parts[1]
        if d not in ('localhost', 'broadcasthost', 'local') and '.' in d:
            seen.add(d)
lines = [
    '# BEGIN PURESHIELD MANAGED BLOCK',
    '# Force SafeSearch & YouTube Strict Restricted Mode',
    '216.239.38.120 www.google.com google.com www.google.co.in google.co.in forcesafesearch.google.com',
    '216.239.38.120 www.youtube.com m.youtube.com youtubei.googleapis.com www.youtube-nocookie.com restrict.youtube.com',
    '204.79.197.220 www.bing.com bing.com strict.bing.com',
    '52.142.124.215 duckduckgo.com www.duckduckgo.com safe.duckduckgo.com',
    f'# Blocked domains ({len(seen)})',
]
for d in sorted(seen):
    lines.append(f'0.0.0.0 {d}')
lines.append('# END PURESHIELD MANAGED BLOCK')
pathlib.Path(out_p).write_text('\n'.join(lines) + '\n', encoding='utf-8')
print(f'  Prepared {len(seen)} blocked domains.')
PY
  rm -f "$TMP_DL"

  echo "[2/5] Updating /etc/hosts..."
  chattr -i /etc/hosts 2>/dev/null || true
  python3 - "$BLOCK_FILE" <<'PY'
import sys, re, pathlib
hp = pathlib.Path('/etc/hosts')
bp = pathlib.Path(sys.argv[1])
content = hp.read_text(encoding='utf-8', errors='ignore')
cleaned = re.sub(r'\n?# BEGIN PURESHIELD MANAGED BLOCK.*?# END PURESHIELD MANAGED BLOCK\n?', '\n', content, flags=re.S).rstrip() + '\n\n'
hp.write_text(cleaned + bp.read_text(encoding='utf-8').strip() + '\n', encoding='utf-8')
PY

  echo "[3/5] Configuring system DNS ($PROVIDER)..."
  if [[ -d /etc/systemd/resolved.conf.d ]] || command -v systemd-resolve >/dev/null 2>&1 || systemctl is-active --quiet systemd-resolved 2>/dev/null; then
    mkdir -p /etc/systemd/resolved.conf.d
    cat > /etc/systemd/resolved.conf.d/pureshield.conf <<RESCONF
[Resolve]
DNS=$DNS_V4 $DNS_V6
FallbackDNS=
Domains=~.
RESCONF
    systemctl restart systemd-resolved 2>/dev/null || true
  elif command -v nmcli >/dev/null 2>&1; then
    while IFS= read -r conn; do
      [[ -z "$conn" ]] && continue
      nmcli con mod "$conn" ipv4.ignore-auto-dns yes ipv4.dns "$DNS_V4" >/dev/null 2>&1 || true
      nmcli con up "$conn" >/dev/null 2>&1 || true
    done < <(nmcli -t -f NAME connection show --active 2>/dev/null || true)
  fi

  echo "[4/5] Locking Chrome, Brave, Edge & Firefox DoH policies..."
  POLICY_JSON='{"DnsOverHttpsMode":"off","ForceGoogleSafeSearch":true,"ForceYouTubeRestrict":2}'
  for dir in \
    /etc/opt/chrome/policies/managed \
    /etc/brave/policies/managed \
    /etc/opt/edge/policies/managed \
    /etc/chromium/policies/managed; do
    mkdir -p "$dir"
    echo "$POLICY_JSON" > "$dir/pureshield.json"
  done
  mkdir -p /etc/firefox/policies
  cat > /etc/firefox/policies/policies.json <<'FFEOF'
{
  "policies": {
    "DNSOverHTTPS": {
      "Enabled": false,
      "Locked": true
    }
  }
}
FFEOF

  echo "[5/5] Installing 60s systemd watchdog timer..."
  cat > "$WATCHDOG" <<WDEOF
#!/usr/bin/env bash
if [[ -f "$BLOCK_FILE" ]] && ! grep -q "$BEGIN_MARKER" /etc/hosts 2>/dev/null; then
  chattr -i /etc/hosts 2>/dev/null || true
  python3 - "$BLOCK_FILE" <<'PY'
import sys, pathlib
hp = pathlib.Path('/etc/hosts')
bp = pathlib.Path(sys.argv[1])
hp.write_text(hp.read_text(encoding='utf-8', errors='ignore').rstrip() + '\n\n' + bp.read_text(encoding='utf-8').strip() + '\n', encoding='utf-8')
PY
fi
WDEOF
  chmod 755 "$WATCHDOG"

  if command -v systemctl >/dev/null 2>&1 && [[ -d /etc/systemd/system ]]; then
    cat > /etc/systemd/system/pureshield-watchdog.service <<SVCEOF
[Unit]
Description=PureShield Self-Healing Watchdog
[Service]
Type=oneshot
ExecStart=$WATCHDOG
SVCEOF
    cat > /etc/systemd/system/pureshield-watchdog.timer <<TMREOF
[Unit]
Description=Run PureShield Watchdog every 60s
[Timer]
OnBootSec=30s
OnUnitActiveSec=60s
[Install]
WantedBy=timers.target
TMREOF
    systemctl daemon-reload
    systemctl enable --now pureshield-watchdog.timer >/dev/null 2>&1 || true
  fi

  echo "PureShield ACTIVE on Linux! Restart open browsers to apply DoH locks."
}

disable_shield() {
  require_root
  systemctl disable --now pureshield-watchdog.timer >/dev/null 2>&1 || true
  rm -f /etc/systemd/system/pureshield-watchdog.service /etc/systemd/system/pureshield-watchdog.timer "$WATCHDOG"
  systemctl daemon-reload 2>/dev/null || true
  rm -f /etc/systemd/resolved.conf.d/pureshield.conf
  systemctl restart systemd-resolved 2>/dev/null || true
  chattr -i /etc/hosts 2>/dev/null || true
  python3 - <<'PY'
import re, pathlib
hp = pathlib.Path('/etc/hosts')
content = hp.read_text(encoding='utf-8', errors='ignore')
cleaned = re.sub(r'\n?# BEGIN PURESHIELD MANAGED BLOCK.*?# END PURESHIELD MANAGED BLOCK\n?', '\n', content, flags=re.S).rstrip() + '\n'
hp.write_text(cleaned, encoding='utf-8')
PY
  rm -f \
    /etc/opt/chrome/policies/managed/pureshield.json \
    /etc/brave/policies/managed/pureshield.json \
    /etc/opt/edge/policies/managed/pureshield.json \
    /etc/chromium/policies/managed/pureshield.json \
    /etc/firefox/policies/policies.json
  rm -rf "$SUPPORT_DIR"
  echo "PureShield removed cleanly."
}

case "$CMD" in
  enable)  enable_shield ;;
  disable) disable_shield ;;
  status)  status_check ;;
  *) echo "Usage: sudo $0 [enable|disable|status] [cloudflare|cleanbrowsing]" >&2; exit 1 ;;
esac
