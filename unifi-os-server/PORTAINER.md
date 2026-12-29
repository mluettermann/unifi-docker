# UniFi OS Server mit Portainer

Dieselbe Einrichtung wie im [README](README.md), nur als Stack in Portainer. Hintergründe
und Einschränkungen stehen dort.

Wichtig: Als **Stack** anlegen, nicht über „Add container“. Die nötige Einstellung
`cgroup: host` kommt nur über den Stack sicher an.

**Leere Ordner verwenden.** Der neue Server braucht eigene, leere Datenordner. Liegt dort schon
die Datenbank eines klassischen UniFi-Containers, auch nur von einem kurzen Fehlversuch,
übernimmt das neue Image sie. Es bringt aber MongoDB 3.6 mit und kann Dateien neuerer Versionen
nicht lesen. Die Oberfläche bleibt dann bei „UniFi OS Server Booting“ stehen, und in
`/data/unifi/logs/mongod.log` steht `WiredTiger metadata corruption detected`. Dann den Stack
stoppen, seinen Datenordner umbenennen und mit einem leeren neu beginnen. Eigene Stack-Dateien mit
einem Mount auf `/var/lib/unifi` sind dafür besonders anfällig, er ist nur für Upgrades nötig.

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

Zuerst die Version des alten Controllers prüfen: In Portainer den Container
`unifi_controller` öffnen, **Console > Connect** wählen und `dpkg-query -W unifi` eingeben.
Das Image des neuen Servers bringt 10.6.109 mit. Zeigt der alte eine neuere Version, vorher auf
dem Linux-Server `./install-network.sh VERSION` ausführen. Dann wie im [README, Schritt 3](README.md#3-backup-probeweise-einspielen).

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
