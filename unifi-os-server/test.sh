#!/bin/bash
# Testet die Einrichtung auf einem Wegwerf-Rechner (GitHub Actions).
# NICHT auf dem echten Server ausführen: löscht am Ende den Container.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Nur für GitHub Actions gedacht." >&2; exit 2; }
cd "$(dirname "$0")"
box=unifi-os-server
ui=https://127.0.0.1:11443
want=10.6.111

wait_for() { # Beschreibung, Sekunden, Befehl
    local what=$1 limit=$2 start=$SECONDS; shift 2
    until "$@" >/dev/null 2>&1; do
        if ((SECONDS - start > limit)); then
            echo "FEHLER  $what nach $limit s nicht erreicht"
            docker logs --tail 50 "$box" || true
            docker exec "$box" systemctl --failed --no-pager || true
            docker exec "$box" journalctl -u unifi --no-pager -n 40 || true
            exit 1
        fi
        sleep 5
    done
    echo "ok      $what nach $((SECONDS - start)) s"
}
network_up() { [ "$(docker exec "$box" systemctl is-active unifi)" = active ]; }
version() { docker exec "$box" dpkg-query -W -f='${Version}' unifi; }
new_enough() { docker exec "$box" dpkg --compare-versions "$(version)" ge "$want"; }
unclaimed() { curl -ks -m 5 "$ui/api/system" | jq -e '.isSetup == false'; }
inform() { [ "$(curl -s -m 5 -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/status)" = 200 ]; }

./check-host.sh
sed 's/^UOS_SYSTEM_IP=.*/UOS_SYSTEM_IP=192.0.2.10/' .env.example > .env
docker compose up -d
wait_for "Weboberfläche bereit zur Einrichtung" 420 unclaimed
wait_for "Network läuft" 420 network_up
echo "Mitgeliefert: $(version)"
if inform; then echo "FEHLER  Geräte-Port ist schon offen"; exit 1; fi
echo "ok      Geräte-Port ist in der Vorbereitung geschlossen"

password="Test-$(openssl rand -hex 12)"
curl -ks -m 300 -H 'Content-Type: application/json' "$ui/api/setup" -d "{\"username\":\"owner\",\"password\":\"$password\",\"localOnly\":true,\"name\":\"Test\",\"timezone\":\"Europe/Berlin\",\"country\":276}" | grep -q unique_id
echo "ok      Einrichtung mit lokalem Benutzer"

./install-network.sh "$want"
wait_for "Network läuft mit $(version)" 420 network_up

echo "--- Umzug: Geräte-Ports öffnen, Container wird neu erstellt"
sed -i 's/^# COMPOSE_FILE=/COMPOSE_FILE=/' .env
docker compose up -d
wait_for "Network ist wieder mindestens $want" 420 new_enough
wait_for "Network läuft" 420 network_up
wait_for "Geräte-Port 8080 antwortet" 300 inform
login=$(curl -ks -m 60 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' "$ui/api/auth/login" -d "{\"username\":\"owner\",\"password\":\"$password\"}")
[ "$login" = 200 ] || { echo "FEHLER  Anmeldung nach Umzug: HTTP $login"; exit 1; }
echo "ok      Benutzer ist nach dem Neuerstellen noch da"
docker compose stop
[ "$(docker inspect -f '{{.State.ExitCode}}' "$box")" = 0 ] && echo "ok      sauber heruntergefahren"
docker compose down
