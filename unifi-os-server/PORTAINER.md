# UniFi OS Server mit Portainer

Dieselbe Einrichtung wie im [README](README.md), nur als Stack in Portainer. Hintergründe
und Einschränkungen stehen dort.

Wichtig: Als **Stack** anlegen, nicht über „Add container“. Die nötige Einstellung
`cgroup: host` kommt nur über den Stack sicher an.

## 1. Stack anlegen (der alte Controller läuft weiter)

1. In Portainer **Stacks > Add stack**, Name `unifi-os-server`, **Web editor**.
2. Den ganzen Inhalt von [portainer-stack.yml](portainer-stack.yml) einfügen.
3. Unter **Environment variables** anlegen: `UOS_SYSTEM_IP` = IP-Adresse des Linux-Servers.
4. **Deploy the stack**. Die Daten liegen danach in `/opt/unifi-os-server`.
5. `https://SERVER-IP:11443` öffnen und sofort die Einrichtung mit einem lokalen Benutzer
   durchlaufen, ohne Wiederherstellung.

Das Log des neuen Containers ist kurz und beginnt mit Zeilen wie `Setting UOS_SYSTEM_IP to`.
Lange Java-Ausgaben mit `logback` stammen vom alten Controller.

## 2. Backup probeweise einspielen

Die Network-Version im neuen Server muss mindestens so neu sein wie die im alten. Das Image
bringt 10.6.109 mit. Dann wie im [README, Schritt 3](README.md#3-backup-probeweise-einspielen).

## 3. Umschalten

1. Bei Änderungen seit Schritt 2 ein neues Backup machen und einspielen.
2. Unter **Containers** nacheinander `unifi_controller`, `unifi_logs` und `unifi_mongo`
   öffnen, die **Restart policy** auf **Never** stellen und übernehmen, dann **Stop**. Container,
   Stack und Volumes **nicht löschen**, sie sind der Rückweg.
3. Den Stack `unifi-os-server` öffnen, im **Editor** bei den sechs Zeilen unter „Erst beim
   Umschalten einkommentieren“ das `# ` am Anfang entfernen und **Update the stack** wählen.
4. Nach einigen Minuten sollten die Geräte online sein.

**Zurück:** den Container `unifi-os-server` stoppen, `unifi_mongo`, `unifi_controller` und
`unifi_logs` starten und deren Restart policy wieder auf **Always** stellen.
