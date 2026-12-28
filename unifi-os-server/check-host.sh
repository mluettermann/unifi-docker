#!/bin/bash
# Prüft, ob dieser Linux-Server UniFi OS Server in Docker ausführen kann.
# Liest nur, ändert nichts.
set -uo pipefail
bad=0
ok() { echo "ok      $*"; }
warn() { echo "Hinweis $*"; }
fail() { echo "FEHLER  $*"; bad=1; }

. /etc/os-release 2>/dev/null && echo "System: ${PRETTY_NAME:-unbekannt}, Kernel $(uname -r)"

case "$(uname -m)" in
    x86_64 | aarch64) ok "Prozessor $(uname -m)" ;;
    *) fail "Prozessor $(uname -m): nötig ist 64-Bit Intel/AMD oder ARM" ;;
esac

if v=$(docker version -f '{{.Server.Version}}' 2>/dev/null); then ok "Docker $v"; else
    fail "Docker antwortet nicht (läuft es, und darf dieser Benutzer es verwenden?)"; fi
if v=$(docker compose version --short 2>/dev/null); then ok "Docker Compose $v"; else
    fail "Das Compose-Plugin fehlt (docker compose)"; fi

if [ "$(stat -fc %T /sys/fs/cgroup 2>/dev/null)" = cgroup2fs ]; then ok "cgroup v2"; else
    warn "cgroup v1: damit ist diese Einrichtung nicht getestet"; fi

mem=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)
if [ "$mem" -ge 2048 ]; then ok "$mem MB Arbeitsspeicher frei"; else
    warn "nur $mem MB Arbeitsspeicher frei, 2048 MB sind empfohlen"; fi

here=$(cd "$(dirname "$0")" && pwd)
disk=$(df -Pm "$here" | awk 'NR==2 {print $4}')
if [ "$disk" -ge 20480 ]; then ok "$disk MB Speicherplatz frei"; else
    warn "nur $disk MB Speicherplatz frei, 20480 MB sind empfohlen"; fi

if ss -Hltn 2>/dev/null | awk '{print $4}' | grep -q ':11443$'; then
    fail "Port 11443 ist belegt"; else ok "Port 11443 ist frei"; fi

echo
echo "Laufende UniFi-Container:"
docker ps --format '  {{.Names}}  {{.Image}}  {{.Ports}}' 2>/dev/null | grep -i unifi || echo "  keine gefunden"
exit $bad
