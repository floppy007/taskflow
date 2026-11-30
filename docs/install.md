# TaskFlow Installation & Docker Dokumentation

---

## Installer (`install.php`)

### PHP-Funktionen

| Funktion | Parameter | Beschreibung | Rückgabe |
|----------|-----------|-------------|----------|
| `ghContext()` | – | Erstellt HTTP-Stream-Context für GitHub-API-Requests mit Timeout und User-Agent | Stream-Context-Ressource |
| `downloadFile($owner, $repo, $branch, $path, $destDir)` | Owner, Repo, Branch, Pfad, Zielverzeichnis | Lädt eine Datei von GitHub Raw-Content-URL herunter und speichert sie | boolean (true=Erfolg) |

### Installer-Ablauf

1. Prüft ob `users.json` bereits existiert (falls ja: Redirect zu `index.php`)
2. Zeigt Installations-Formular (Admin-Benutzername, Passwort, Name)
3. Lädt alle benötigten Dateien von GitHub herunter
4. Erstellt `data/`-Verzeichnis mit `.htaccess`-Schutz
5. Erstellt initialen Admin-Benutzer in `users.json`
6. Initialisiert leere `projects.json` und `activity.json`

---

## Docker Entrypoint (`docker-entrypoint.sh`)

### Operationen

| Schritt | Beschreibung |
|---------|-------------|
| `mkdir -p "$DATA_DIR"` | Stellt sicher, dass `/var/www/html/data` existiert |
| `chown www-data:www-data "$DATA_DIR"` | Setzt korrekte Berechtigungen für Webserver |
| `.htaccess`-Erstellung | Schützt Data-Verzeichnis vor direktem Web-Zugriff |
| PHP User-Setup | Legt den Admin-User komplett via PHP an (sicheres Escaping, keine Shell-Expansion) |
| Erster Start | Erstellt `users.json`, `projects.json`, `activity.json` mit Admin aus Umgebungsvariablen |
| Folgestarts | Ändert einen vorhandenen Admin nicht. Passwort und Name aus den Umgebungsvariablen gelten nur beim ersten Start; ein in der App geändertes Passwort bleibt erhalten |
| Korrupte Daten | Erkennt ungültige `users.json`, sichert sie als `users.json.defekt-<Zeitstempel>` und erstellt sie neu |
| Fehlender Admin | Legt Admin-User an, falls `TASKFLOW_ADMIN_USER` in bestehender `users.json` fehlt (z. B. nach Änderung des Namens) |
| Verifikation | Liest geschriebene Datei zurück und prüft Passwort-Hash; bricht bei Fehler ab |
| `exec apache2-foreground` | Startet Apache im Vordergrund |

### Umgebungsvariablen

| Variable | Standard | Beschreibung |
|----------|----------|-------------|
| `TASKFLOW_ADMIN_USER` | `admin` | Admin-Benutzername |
| `TASKFLOW_ADMIN_PASS` | `admin` | Admin-Passwort, nur beim ersten Start (bzw. beim Anlegen eines fehlenden Admins) |
| `TASKFLOW_ADMIN_NAME` | `Administrator` | Admin-Anzeigename, nur beim ersten Start |

---

## Betriebsnotizen

### Session-Verhalten

- Session-Cookies werden mit `HttpOnly` und `SameSite=Lax` gestartet
- nach erfolgreichem Login wird die Session-ID regeneriert
- beim Logout wird die Session vollständig beendet

### API / CORS / Debug

- Debug-Ausgaben in `api.php` sind standardmäßig deaktiviert
- `TASKFLOW_DEBUG=true` aktiviert PHP-Fehlerausgabe bewusst für Diagnosezwecke
- CORS wird nicht mehr pauschal mit `*` geöffnet, sondern nur same-origin zugelassen

### Update-Verhalten

- In-App-Updates laufen per `git pull` und funktionieren nur bei einer Installation per `git clone`
- In-App-Updates brechen ab, wenn lokale Änderungen im Git-Arbeitsbaum vorhanden sind
- es werden keine lokalen Anpassungen mehr automatisch gestasht oder verworfen
- ohne `.git` (Installer-Installation) meldet das Update das und verweist auf die README (Abschnitt Updates, Umstieg auf Git)
- im Docker-Container (erkannt an `/.dockerenv`) meldet das Update, dass ein neues Image nötig ist
- Docker-Update: `docker compose pull` und danach `docker compose up -d`; bei selbst gebautem Image `git pull`, `docker compose build` und `docker compose up -d`

---

## Frontend-Einstieg (`index.php`)

### Logik

| Element | Beschreibung |
|---------|-------------|
| Redirect-Check (Zeile 2-6) | Wenn `data/users.json` nicht existiert und `install.php` vorhanden ist, wird zum Installer umgeleitet |
| Keine eigenen PHP-Funktionen | Datei enthält nur HTML/CSS/JS-Frontend und den Redirect-Check |
| Version-Info | Kommentar zeigt aktuelle Version und Copyright |
