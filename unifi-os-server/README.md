# Umstieg auf UniFi OS Server in Docker

Ersetzt den alten UniFi Network Server aus diesem Repo durch UniFi OS Server, weiterhin
als Docker-Container auf einem Linux-Server. Der neue Server wird neben dem laufenden
alten vorbereitet. Umgeschaltet wird erst, wenn das Backup im neuen Server stimmt.

Du verwendest Portainer? Dann nimm die [Anleitung für Portainer](PORTAINER.md).

**Gut zu wissen**

- Ubiquiti bietet UniFi OS Server
  [nicht als Container an](https://help.ui.com/hc/en-us/articles/34210126298775).
  Verwendet wird das Community-Image
  [lemker/unifi-os-server](https://github.com/lemker/unifi-os-server). Es verpackt die
  originale Software von Ubiquiti, Support von Ubiquiti gibt es dafür nicht.
- Der Container braucht Schreibzugriff auf die cgroups des Hosts sowie `NET_ADMIN` und
  `NET_RAW`. Er ist damit weniger abgeschottet als der alte.
- MongoDB läuft im Container mit. Der eigene `mongo`-Container entfällt.

| | Bisher | Neu |
|---|---|---|
| Weboberfläche | `https://SERVER:8443` | `https://SERVER:11443` |
| Gästeportal (HTTPS) | Port 8843 | Port 8444 |
| Geräte | Port 8080 | Port 8080, unverändert |

Integrationen wie Home Assistant, die Port 8443 verwenden, müssen danach angepasst werden.

## 1. Vorbereiten (der alte Controller läuft weiter)

```sh
cd unifi-os-server
./check-host.sh          # prüft nur, ändert nichts
cp .env.example .env     # UOS_SYSTEM_IP eintragen
docker compose up -d
```

Nach ein paar Minuten `https://SERVER:11443` öffnen und die Einrichtung **ohne**
Wiederherstellung durchlaufen, mit einem lokalen Benutzer. Das sofort erledigen: Bis dahin
kann jeder im Netzwerk den Server übernehmen. Noch keine Geräte hinzufügen.

## 2. Network-Version angleichen

Ein Backup lässt sich nur in dieselbe oder eine neuere Network-Version einspielen. Das
Image bringt 10.6.109 mit, das bisherige Setup in diesem Repo verwendet 10.6.111. Welche
Version bei dir läuft, steht im alten Controller in den Einstellungen.

```sh
./install-network.sh 10.6.111
```

## 3. Backup probeweise einspielen

1. Im **alten** Controller unter Settings > System > Backups ein Backup herunterladen
   (`.unf`) und eine Kopie außerhalb des Servers ablegen.
2. Im **neuen** Server unter Settings > Control Plane > Backups > Restore einspielen.
3. Prüfen, ob WLANs, Netzwerke und Geräteliste stimmen. Die Geräte erscheinen als offline,
   sie sind noch mit dem alten Controller verbunden.

## 4. Umziehen

Das WLAN läuft währenddessen normalerweise weiter, nur die Verwaltung ist kurz weg. Ein
Gästeportal fällt in dieser Zeit aus.

1. Falls sich seit Schritt 3 etwas geändert hat: neues Backup machen und einspielen.
2. Den alten Controller stoppen. **Nicht** `docker compose down -v` verwenden, das löscht
   die alten Daten. Die erste Zeile verhindert, dass er nach einem Neustart des Servers
   wieder anläuft und die Ports belegt:

   ```sh
   docker update --restart=no unifi_controller unifi_mongo unifi_logs
   docker stop unifi_controller unifi_logs unifi_mongo
   ```

   Die Namen gelten für die `docker-compose.yml` dieses Repos. `docker ps` zeigt deine.
3. In `.env` die Zeile `COMPOSE_FILE=...` einkommentieren und die Ports öffnen:

   ```sh
   docker compose up -d
   ```

4. Nach einigen Minuten sollten die Geräte online sein. Bleibt eines offline, per SSH
   darauf anmelden und `set-inform http://SERVER:8080/inform` ausführen. Das ist vor allem
   nötig, wenn sich die Adresse des Servers geändert hat.

## Zurück zum alten Controller

```sh
docker compose stop      # im Ordner unifi-os-server
docker start unifi_mongo unifi_controller unifi_logs
docker update --restart=always unifi_controller unifi_mongo unifi_logs
```

Die alten Daten bleiben unverändert. Den alten Controller erst entfernen, wenn der neue
einige Wochen problemlos läuft.

## Betrieb

**Sichern** (die Verwaltung ist kurz weg):

```sh
docker compose stop
sudo tar --numeric-owner -czf unifi-os-$(date +%F).tgz data   # oder dein DATA_DIR
docker compose start
```

**Network-App aktualisieren:** in der Weboberfläche unter Settings > Control Plane >
Updates.

**UniFi OS aktualisieren:** erst sichern, dann in `docker-compose.yml` Version und Digest
ändern und `docker compose up -d` ausführen. Automatische Updater wie Watchtower für diesen
Container abschalten.

**Network startet nach einem Update nicht:** Dann ist die mitgelieferte Version vermutlich
älter als deine Daten ([Issue 244](https://github.com/lemker/unifi-os-server/issues/244)).
Die vorher benutzte Version wieder installieren:

```sh
./install-network.sh 10.6.111
docker exec unifi-os-server systemctl start unifi
```

## Lizenz

`docker-compose.yml` und `docker-compose.devices.yml` beruhen auf dem Beispiel von lemker
und stehen unter [AGPL-3.0](https://github.com/lemker/unifi-os-server/blob/main/LICENSE).
UniFi OS Server ist proprietäre Software von Ubiquiti und nicht Teil dieses Repos.
