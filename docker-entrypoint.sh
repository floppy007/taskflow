#!/bin/bash
set -e

DATA_DIR="/var/www/html/data"

# Data-Verzeichnis sicherstellen
mkdir -p "$DATA_DIR"
chown www-data:www-data "$DATA_DIR"

# .htaccess für Data-Schutz
if [ ! -f "$DATA_DIR/.htaccess" ]; then
    echo -e "Order Deny,Allow\nDeny from all" > "$DATA_DIR/.htaccess"
fi

# Admin-User nur beim ersten Start anlegen (komplett via PHP für sicheres Escaping).
# Ein bestehender Admin wird nicht verändert: ein in der App geändertes Passwort
# bleibt auch nach einem Neustart oder Image-Update erhalten.
php -r '
    $dataDir = getenv("DATA_DIR") ?: "/var/www/html/data";
    $usersFile = "$dataDir/users.json";
    $projectsFile = "$dataDir/projects.json";
    $activityFile = "$dataDir/activity.json";

    $adminUser = getenv("TASKFLOW_ADMIN_USER") ?: "admin";
    $adminPass = getenv("TASKFLOW_ADMIN_PASS") ?: "admin";
    $adminName = getenv("TASKFLOW_ADMIN_NAME") ?: "Administrator";

    function newAdmin($id, $user, $pass, $name) {
        return [
            "id" => $id,
            "username" => $user,
            "password" => password_hash($pass, PASSWORD_DEFAULT),
            "name" => $name,
            "role" => "admin",
            "source" => "local",
            "createdAt" => date("c")
        ];
    }

    function writeUsers($file, $users) {
        $written = file_put_contents($file, json_encode($users, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE));
        if ($written === false) {
            echo ">>> FEHLER: Konnte $file nicht schreiben!\n";
            exit(1);
        }
    }

    function verifyAdmin($file, $user, $pass) {
        $check = json_decode(file_get_contents($file), true);
        foreach ((array)$check as $u) {
            if (($u["username"] ?? "") === $user) {
                if (password_verify($pass, $u["password"] ?? "")) return;
                break;
            }
        }
        echo ">>> FEHLER: Passwort-Verify nach Schreiben fehlgeschlagen!\n";
        exit(1);
    }

    if (!file_exists($usersFile)) {
        // Erster Start: Admin-User aus ENV erstellen
        writeUsers($usersFile, [newAdmin(1, $adminUser, $adminPass, $adminName)]);
        if (!file_exists($projectsFile)) file_put_contents($projectsFile, "[]");
        if (!file_exists($activityFile)) file_put_contents($activityFile, "[]");
        verifyAdmin($usersFile, $adminUser, $adminPass);
        echo ">>> TaskFlow: Erster Start, Admin-User \"$adminUser\" erstellt.\n";
        exit(0);
    }

    $users = json_decode(file_get_contents($usersFile), true);
    if (!is_array($users)) {
        // Defekte Datei sichern und neu anlegen
        $backup = $usersFile . ".defekt-" . date("Ymd-His");
        copy($usersFile, $backup);
        echo ">>> FEHLER: users.json ist ungueltig, gesichert als " . basename($backup) . ". Erstelle neu.\n";
        writeUsers($usersFile, [newAdmin(1, $adminUser, $adminPass, $adminName)]);
        verifyAdmin($usersFile, $adminUser, $adminPass);
        echo ">>> TaskFlow: users.json neu erstellt.\n";
        exit(0);
    }

    foreach ($users as $u) {
        if (($u["username"] ?? "") === $adminUser && ($u["source"] ?? "local") === "local") {
            // Admin existiert: Passwort und Name bleiben unverändert
            echo ">>> TaskFlow: Admin-User \"$adminUser\" vorhanden, Passwort aus ENV wird nicht angewendet.\n";
            exit(0);
        }
    }

    // Admin-User existiert noch nicht (z. B. TASKFLOW_ADMIN_USER geändert): anlegen
    $maxId = 0;
    foreach ($users as $u) {
        if (($u["id"] ?? 0) > $maxId) $maxId = $u["id"];
    }
    $users[] = newAdmin($maxId + 1, $adminUser, $adminPass, $adminName);
    writeUsers($usersFile, $users);
    verifyAdmin($usersFile, $adminUser, $adminPass);
    echo ">>> TaskFlow: Admin-User \"$adminUser\" war nicht vorhanden, wurde angelegt.\n";
'

chown -R www-data:www-data "$DATA_DIR"

# Apache starten
exec apache2-foreground
