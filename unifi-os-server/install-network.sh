#!/bin/bash
# Installiert eine bestimmte Version der Network-App im laufenden Container.
# Aufruf: ./install-network.sh 10.6.111
#
# Nötig, weil sich ein Backup nur in dieselbe oder eine neuere Version einspielen
# lässt und das Image eine ältere mitbringt. Das Paket kommt von Ubiquiti.
set -euo pipefail

want="${1:-}"
[[ "$want" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Aufruf: $0 VERSION, zum Beispiel 10.6.111" >&2; exit 2; }
box=unifi-os-server

installed() { docker exec "$box" dpkg-query -W -f='${Version}' unifi; }

now=$(installed)
echo "Installiert: $now"
if docker exec "$box" dpkg --compare-versions "${now%%-*}" ge "$want"; then
    echo "Das reicht für ein Backup aus Version $want. Nichts zu tun."
    exit 0
fi

# Den Link zum Paket aus Ubiquitis Update-Verzeichnis holen.
url=$(docker exec -i "$box" bash -s -- "$want" <<'IN'
set -euo pipefail
. /etc/os-release
platform="uos-deb${VERSION_ID}-$(dpkg --print-architecture)"
curl -fsS --max-time 60 "https://fw-update.ubnt.com/api/firmware?filter=eq~~product~~unifi&filter=eq~~platform~~${platform}&filter=eq~~channel~~release&sort=-version&limit=200" |
    jq -r --arg v "$1" '[._embedded.firmware[]? | select(.version | ltrimstr("v") | . == $v or startswith($v + "+") or startswith($v + "-"))][0]._links.data.href // empty'
IN
)
if [[ "$url" != https://fw-download.ubnt.com/* ]]; then
    echo "Version $want steht nicht in Ubiquitis Verzeichnis. Bitte in der Weboberfläche unter" >&2
    echo "Settings > Control Plane > Updates aktualisieren." >&2
    exit 1
fi

echo "Installiere $url"
docker exec "$box" uos runnable install unifi --direct-url "$url"

now=$(installed)
echo "Installiert: $now"
docker exec "$box" dpkg --compare-versions "${now%%-*}" ge "$want"
