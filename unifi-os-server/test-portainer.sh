#!/bin/bash
# Prüft portainer-stack.yml mit einem echten Portainer auf einem Wegwerf-Rechner
# (GitHub Actions). NICHT auf dem echten Server ausführen.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Nur für GitHub Actions gedacht." >&2; exit 2; }
cd "$(dirname "$0")"
api=http://127.0.0.1:9000/api
box=unifi-os-server
pw="Test-$(openssl rand -hex 12)"

try() { local end=$((SECONDS + $1)); shift; until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || { echo "FEHLER  Zeit abgelaufen: $*"; docker logs --tail 30 "$box" || true; exit 1; }; sleep 3; done; }
expect() { [ "$2" = "$3" ] && echo "ok      $1: $2" || { echo "FEHLER  $1: $2, erwartet $3"; exit 1; }; }
box_is() { docker inspect -f "$1" "$box"; }
unclaimed() { curl -ks -m 5 https://127.0.0.1:11443/api/system | jq -e '.isSetup == false'; }
network_up() { [ "$(docker exec "$box" systemctl is-active unifi)" = active ]; }
inform() { [ "$(curl -s -m 5 -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/status)" = 200 ]; }

printf %s "$pw" > /tmp/portainer-pw
docker run -d --name portainer -v /tmp/portainer-pw:/pw:ro -p 127.0.0.1:9000:9000 -v /var/run/docker.sock:/var/run/docker.sock portainer/portainer-ce:lts --admin-password-file /pw >/dev/null
try 60 curl -fs "$api/system/status"
echo "Portainer $(curl -fs "$api/system/status" | jq -r .Version)"
jq -n --arg p "$pw" '{Username:"admin",Password:$p}' > /tmp/login.json
auth="Authorization: Bearer $(curl -fsS -H 'Content-Type: application/json' -d @/tmp/login.json "$api/auth" | jq -r .jwt)"
env=$(curl -fsS -H "$auth" "$api/endpoints" | jq -r '.[0].Id // empty')
[ -n "$env" ] || env=$(curl -fsS -H "$auth" -F Name=local -F EndpointCreationType=1 "$api/endpoints" | jq -r .Id)

vars='[{"name":"UOS_SYSTEM_IP","value":"192.0.2.10"}]'
jq -n --rawfile f portainer-stack.yml --argjson e "$vars" '{name:"unifi-os-server",stackFileContent:$f,env:$e}' > /tmp/stack.json
id=$(curl -sS --max-time 600 -H "$auth" -H 'Content-Type: application/json' -d @/tmp/stack.json "$api/stacks/create/standalone/string?endpointId=$env" | tee /tmp/answer | jq -r '.Id // empty')
[ -n "$id" ] || { echo "FEHLER  Portainer: $(head -c 500 /tmp/answer)"; exit 1; }
# Portainer legt den Stack im Hintergrund an.
running() { [ "$(box_is '{{.State.Running}}')" = true ]; }
try 300 running

expect "cgroup" "$(box_is '{{.HostConfig.CgroupnsMode}}')" host
expect "pids_limit" "$(box_is '{{.HostConfig.PidsLimit}}')" 65536
expect "Rechte" "$(docker inspect "$box" | jq -r '.[0].HostConfig.CapAdd | map(ltrimstr("CAP_")) | sort | join(",")')" NET_ADMIN,NET_RAW
expect "tmpfs" "$(docker inspect "$box" | jq -r '.[0].HostConfig.Tmpfs | to_entries | map(.key + ":" + .value) | sort | join(" ")')" "/run/lock: /run:exec /tmp:exec /var/lib/journal: /var/opt/unifi/tmp:size=64m"
expect "Wartezeit beim Stoppen" "$(box_is '{{.Config.StopTimeout}}')" 300
expect "Neustart" "$(box_is '{{.HostConfig.RestartPolicy.Name}}')" unless-stopped
try 240 unclaimed; echo "ok      Weboberfläche bereit"
try 240 network_up; echo "ok      Network läuft"
echo "--- Log des neuen Containers"; docker logs "$box" 2>&1 | head -30
expect "Java-Zeilen im Container-Log" "$(docker logs "$box" 2>&1 | grep -c logback || true)" 0
if inform; then echo "FEHLER  Geräte-Port ist schon offen"; exit 1; fi

echo "--- Umschalten"
sed -E 's/^( +)# (- "[0-9])/\1\2/' portainer-stack.yml > /tmp/open.yml
jq -n --rawfile f /tmp/open.yml --argjson e "$vars" '{stackFileContent:$f,env:$e,prune:false}' > /tmp/stack.json
curl -fsS --max-time 600 -X PUT -H "$auth" -H 'Content-Type: application/json' -d @/tmp/stack.json "$api/stacks/$id?endpointId=$env" >/dev/null
ports_open() { running && docker port "$box" 8080/tcp; }
try 300 ports_open
expect "Offene Ports" "$(docker inspect "$box" | jq -r '.[0].HostConfig.PortBindings | keys | sort | join(" ")')" "10002/udp 3478/udp 443/tcp 6789/tcp 8080/tcp 8444/tcp 8880/tcp 8881/tcp 8882/tcp"
try 300 inform; echo "ok      Geräte-Port 8080 antwortet"
