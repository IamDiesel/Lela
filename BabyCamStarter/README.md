# BabyCam-Starter

Schlanke Android-Hilfsapp für das Kamera-Handy (`com.arjonasoftware.babycam`), die im lokalen WLAN einen kleinen HTTP-Server bereitstellt und BabyCam auf Zuruf aus dem Hintergrund oder bei ausgeschaltetem Display öffnet – komplett **ohne Internet, Cloud oder Home Assistant**.

Entwickelt als Ergänzung zu **Lela OS** (M5Stack Tab5), funktioniert aber mit jedem beliebigen lokalen HTTP-Client (`curl`, Skripte, Smart-Home-Zentralen).

---

## Inhaltsverzeichnis

1. [Warum diese App? (Zusammenspiel mit Lela OS)](#1-warum-diese-app-zusammenspiel-mit-lela-os)
2. [Kompatibilität & Technik](#2-kompatibilität--technik)
3. [HTTP-Schnittstelle](#3-http-schnittstelle)
4. [Installation & Einrichtung auf dem Kamera-Handy](#4-installation--einrichtung-auf-dem-kamera-handy)
5. [Autostart nach Neustart](#5-autostart-nach-neustart)
6. [Einrichtung in Lela OS (Tab5)](#6-einrichtung-in-lela-os-tab5)
7. [Sicherheit & Schutzmechanismen](#7-sicherheit--schutzmechanismen)
8. [Aus dem Quellcode bauen](#8-aus-dem-quellcode-bauen)
9. [Projektstruktur](#9-projektstruktur)
10. [Fehlerbehebung](#10-fehlerbehebung)

---

## 1. Warum diese App? (Zusammenspiel mit Lela OS)

`com.arjonasoftware.babycam` exportiert nach außen nur die Launcher-Activity (`SplashScreenActivity`), besitzt keinen eigenen Boot-Autostart und keinen direkten Deep-Link in die Kamera-Ansicht:

- Läuft BabyCam **in der Kamera-Ansicht**, ist ihr Server auf **Port `8080`** erreichbar.
- Steht BabyCam **im Hauptmenü**, betreibt sie einen kleinen Server auf **Port `8081`**, über den `GET /cgi/initServer` die Kamera-Ansicht startet.
- Läuft BabyCam **gar nicht** (z. B. nach Neustart des Handys oder nach `power-off`), antwortet weder `8080` noch `8081`.

**BabyCam-Starter** schließt genau diese Lücke mit einem zweistufigen Fernstart in Lela OS (`BabyCamApi`):

```text
Tab5 (Lela OS)                          Kamera-Handy
──────────────                          ────────────
1. POST :8080/api/v1/client/online
   └─ schlägt fehl?
2. GET  :8081/cgi/initServer            (BabyCam steht schon im Hauptmenü?)
   └─ schlägt ebenfalls fehl?
3. POST :8082/launch [X-Token]  ──────► BabyCam-Starter weckt Display kurz auf
                                        und startet com.arjonasoftware.babycam
                                        (~3 s bis Hauptmenü & Port 8081)
4. GET  :8081/cgi/initServer    ──────► BabyCam öffnet die Kamera-Ansicht
                                        (~3 s bis Kameraserver auf Port 8080)
5. POST :8080/api/v1/client/online ───► Sitzung steht, Video & Ton laufen
```

---

## 2. Kompatibilität & Technik

- **Unterstützte Android-Versionen:** **Android 8.0 (API 26)** bis **Android 17 (API 37)** (`minSdk = 26`, `targetSdk = 35`, `compileSdk = 37`).
- **Keine Fremdbibliotheken:** Reines Java 17 + Android-SDK (kein AndroidX, kein Kotlin, keine eingebetteten Webserver-Dependencies → kleine APK unter 1 MB, kein Internetzugriff nötig).
- **Getestet auf:** Samsung Galaxy S8 (`SM-G950F`, Android 9 / API 28) zusammen mit M5Stack Tab5 (Lela OS) und BabyCam v2.56.
- **Berechtigungsweichen nach Android-Version:**
  - `SYSTEM_ALERT_WINDOW` (Overlay-Recht für Activity-Starts aus dem Hintergrund): erst **ab Android 10 (API 29)** nötig und geprüft.
  - `POST_NOTIFICATIONS`: Laufzeitabfrage erst **ab Android 13 (API 33)**.
  - `startForeground(..., FOREGROUND_SERVICE_TYPE_SPECIAL_USE)`: erst **ab Android 14 (API 34)** verwendet, um das 6-Stunden-Limit von `dataSync` unter Android 15+ zu vermeiden; darunter klassischer Foreground-Start.
  - `WifiLock`: `WIFI_MODE_FULL_LOW_LATENCY` ab API 29, `WIFI_MODE_FULL_HIGH_PERF` auf API 26–28.

---

## 3. HTTP-Schnittstelle

- **Standard-Port:** **`8082`** (in der App zwischen `1024` und `65535` frei einstellbar).
  - Bewusst gewählt neben den von BabyCam genutzten Ports: `6060`, `8080`, `8081`, `8443` (TCP) und `50001`/`50003` (UDP).
- **Bind-Adresse:** `0.0.0.0:<port>` (überlebt WLAN-Abbrüche und IP-Wechsel ohne Socket-Neustart).
- **Authentifizierung:** Über den Header **`X-Token: <token>`** oder **`Authorization: Bearer <token>`**.
  - Beim ersten App-Start wird automatisch ein 32-stelliges zufälliges Hex-Token erzeugt.
  - Das Token ist in der App jederzeit editierbar (z. B. um ein eigenes Token oder die `camUuid` einzutragen) und kann leer gelassen werden, um die Prüfung zu deaktivieren (nicht empfohlen).

### Endpunkte

| Methode & Pfad | Beschreibung | Antwort (Erfolg) |
| --- | --- | --- |
| `POST /launch` | Weckt das Display kurz auf und startet `com.arjonasoftware.babycam`. Innerhalb des 3-s-Cooldowns wird direkt mit `OK` geantwortet, ohne erneut zu starten. | `200 OK` (`text/plain`: `OK`) |
| `GET /status` | Liefert den Zustand der Hilfsapp und von BabyCam. | `200 OK` (`application/json`) |

Beispielantwort von `GET /status`:

```json
{
  "ok": true,
  "babycamInstalled": true,
  "babycamVersion": "2.56",
  "canLaunchFromBackground": true,
  "port": 8082,
  "lastLaunchMs": 1797211136500
}
```

### HTTP-Statuscodes

| Status | Body | Bedeutung |
| --- | --- | --- |
| `200 OK` | `OK` / JSON | Befehl ausgeführt (oder innerhalb von 3 s Cooldown bereits angestoßen) |
| `400 Bad Request` | `BAD_REQUEST` | Ungültige/zu große HTTP-Anfrage (> 4 KB Header) |
| `401 Unauthorized` | `UNAUTHORIZED` | Header `X-Token` fehlt oder stimmt nicht überein |
| `403 Forbidden` | `FORBIDDEN` | Client-IP nicht im privaten LAN (RFC 1918) oder nicht in der konfigurierten `Erlaubte Client-IP` |
| `404 Not Found` | `NOT_INSTALLED` / `NOT_FOUND` | Ziel-App `com.arjonasoftware.babycam` nicht installiert bzw. falscher Pfad |
| `405 Method Not Allowed` | `USE_POST` / `USE_GET` | Falsche HTTP-Methode (z. B. `GET /launch` statt `POST /launch`) |
| `500 Internal Server Error` | `ERROR` | Unerwarteter Fehler beim Starten der Activity |
| `503 Service Unavailable` | `NO_OVERLAY_PERMISSION` | Ab Android 10+: Overlay-Berechtigung fehlt |

### Test-Beispiele

**Linux / macOS / Git Bash (`curl`):**

```bash
curl -i -X POST http://192.168.10.137:8082/launch \
  -H "X-Token: <DEIN_TOKEN>"

curl -s http://192.168.10.137:8082/status \
  -H "X-Token: <DEIN_TOKEN>"
```

**Windows PowerShell:**

```powershell
Invoke-WebRequest -Uri "http://192.168.10.137:8082/launch" -Method POST -Headers @{ "X-Token" = "<DEIN_TOKEN>" }
```

---

## 4. Installation & Einrichtung auf dem Kamera-Handy

1. **APK installieren** (per USB mit `adb install -r app-debug.apk` oder APK direkt auf dem Handy öffnen).
2. **Displaysperre auf „Keine“ stellen (wichtig!):**
   - Eine normale Android-App darf keine PIN-/Muster-Sperre umgehen. Bei aktiver Sperre starten Hintergrund-Activities nicht zuverlässig über den Sperrbildschirm, und nach einem Neustart greift bei modernen Geräten (File-Based Encryption) `BOOT_COMPLETED` erst nach dem ersten Entsperren.
   - *Einstellungen → Sperrbildschirm / Sicherheit → Displaysperre → **Keine***.
3. **App „BabyCam-Starter“ einmal öffnen** und in der Checkliste unten prüfen:
   - **Hintergrundstart (Overlay)** *(nur ab Android 10)*: auf **Öffnen** tippen und *„Über anderen Apps einblenden“* aktivieren.
     - *Hinweis zu Android 13/14+ bei Sideloading:* Ist der Schalter ausgegraut, vorher in den System-App-Einstellungen von **BabyCam-Starter** oben rechts über `⋮` → **„Eingeschränkte Einstellungen zulassen“** freischalten (oder per USB: `adb shell appops set de.lela.babycamstarter SYSTEM_ALERT_WINDOW allow`).
   - **Benachrichtigungen** *(ab Android 13)*: auf **Freigeben** tippen, damit die stumme Statusmeldung des Dienstes sichtbar bleibt.
   - **Akku-Optimierung ignorieren**: auf **Öffnen** tippen und *Uneingeschränkt* / *Nicht optimieren* erlauben.
   - **Hersteller-Energiesparer (z. B. Samsung One UI, Xiaomi MIUI, Huawei):**
     - Bei Samsung unter *Einstellungen → Gerätewartung / Akku → Grenzen für Hintergrundnutzung → „Nie automatisch in Standby“* **BabyCam-Starter** (und am besten auch **BabyCam**) hinzufügen.
4. **Test:** Button **„BabyCam jetzt testen“** antippen – BabyCam sollte sofort öffnen.

---

## 5. Autostart nach Neustart

`BootReceiver` reagiert auf:
- `android.intent.action.BOOT_COMPLETED`
- `android.intent.action.MY_PACKAGE_REPLACED` (Dienst startet nach App-Update direkt wieder)
- `android.intent.action.QUICKBOOT_POWERON` / `com.htc.intent.action.QUICKBOOT_POWERON`

In der App stehen zwei Optionen zur Verfügung:
- **„Dienst nach Neustart automatisch starten“** *(Standard: an)* – startet `StarterService` direkt nach dem Booten als Foreground Service.
- **„BabyCam nach Neustart direkt öffnen“** *(Standard: aus)* – öffnet BabyCam automatisch 3 Sekunden nach dem Boot-Start des Dienstes einmalig (optional; auch ohne diese Option startet Lela OS BabyCam beim nächsten Verbindungsaufbau über `POST /launch`).

---

## 6. Einrichtung in Lela OS (Tab5)

Die Zugangsdaten von BabyCam-Starter sind in Lela OS an drei Stellen konfigurierbar (Priorität: Geräteeinstellung/Web-Setup vor `secrets.h`; leere Felder fallen auf `secrets.h` zurück):

1. **Direkt am Tab5:** *Einstellungen → Babyphone → BabyCam-Profil → „FERNSTART (BABYCAM-STARTER)“*
   - **Port:** Standard `8082`, `0` schaltet den Aufruf komplett ab.
   - **Token (`X-Token`):** Token aus der BabyCam-Starter-App eintragen.
2. **Im Web-Setup von Lela OS:** Abschnitt **Kamera-Profile** (Typ *BabyCam*) → *BabyCam-Starter Port* und *BabyCam-Starter Token*.
3. **Compile-Time-Vorgabe in `src/config/secrets.h`:**
   ```cpp
   #define SECRET_CAM_STARTER_PORT  8082
   #define SECRET_CAM_STARTER_TOKEN "<DEIN_TOKEN>"
   ```

---

## 7. Sicherheit & Schutzmechanismen

- **Nur lokales Netz:** Standardmäßig werden nur Quell-IPs aus privaten Netzen (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `169.254.0.0/16`, Loopback und IPv6 Link-Local/ULA) akzeptiert.
- **Optionale IP-Bindung:** In der App kann unter *Erlaubte Client-IP* fest die IP des Tab5 eingetragen werden – alle anderen Geräte im WLAN erhalten `403 Forbidden`.
- **Konstantzeit-Tokenprüfung:** Vergleich via `MessageDigest.isEqual(...)`.
- **Festes Zielpaket:** Nur `com.arjonasoftware.babycam` kann gestartet werden (kein Paketname als HTTP-Parameter, `<queries>` im Manifest für Android 11+ beschränkt).
- **`POST` für zustandsändernde Aktion:** `GET /launch` wird mit `405 Method Not Allowed` abgewiesen, sodass Browser-Prefetch o. Ä. keinen ungewollten Start auslöst.
- **Ressourcen- & Spam-Schutz:** 2 s Socket-Timeout, 4 KB Header-Limit, fester Thread-Pool (4 Threads), 3 s Start-Cooldown.

---

## 8. Aus dem Quellcode bauen

### Voraussetzungen
- JDK 17–25 (z. B. das mitgelieferte JBR von Android Studio: `C:\Program Files\Android\Android Studio\jbr`).
  - *Hinweis:* Mit JDK 26+ im Standard-`PATH` startet Gradle 9.5 nicht ohne explizites `JAVA_HOME` auf das Android-Studio-JBR.
- Android SDK mit Platform 37 (`android-37.0`) und Build-Tools `36.0.0` (Pfad in `local.properties`).

### Debug-APK bauen & installieren (PowerShell)

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
.\gradlew.bat assembleDebug
adb install -r app\build\outputs\apk\debug\app-debug.apk
```

Für ein Release-Build entsprechend `.\gradlew.bat assembleRelease` (mit eigener Signatur-Konfiguration in `app/build.gradle` oder über Android Studio → *Build → Generate Signed Bundle / APK*).

---

## 9. Projektstruktur

```text
BabyCamStarter/
├── build.gradle / settings.gradle / gradle.properties / local.properties
├── gradlew / gradlew.bat / gradle/wrapper/
└── app/
    ├── build.gradle
    └── src/main/
        ├── AndroidManifest.xml
        ├── java/de/lela/babycamstarter/
        │   ├── BabyCamLauncher.java   # Startlogik, Cooldown, WakeLock, Overlay-Prüfung
        │   ├── BootReceiver.java      # Autostart bei BOOT_COMPLETED / App-Update
        │   ├── LocalHttpServer.java   # HTTP/1.1-Server (/launch, /status, Token/IP-Filter)
        │   ├── MainActivity.java      # Einrichtungs-UI, Status & Berechtigungs-Checkliste
        │   ├── NetUtils.java          # WLAN-IPv4-Ermittlung & RFC-1918-Filter
        │   ├── Prefs.java             # SharedPreferences & Zufallstoken-Erzeugung
        │   └── StarterService.java    # Foreground Service (specialUse) + WifiLock
        └── res/
            ├── drawable/              # Benachrichtigungs- und adaptives App-Icon
            ├── layout/activity_main.xml
            ├── mipmap-anydpi-v26/ic_launcher.xml
            └── values/strings.xml
```

---

## 10. Fehlerbehebung

| Symptom | Ursache / Lösung |
| --- | --- |
| `POST /launch` liefert `401 UNAUTHORIZED` | Token in BabyCam-Starter und Tab5 (`secrets.h` / Einstellungen) abgleichen. |
| `POST /launch` liefert `403 FORBIDDEN` | *Erlaubte Client-IP* stimmt nicht mit der IP des Tab5 überein oder Zugriff erfolgt nicht aus dem privaten LAN. |
| `POST /launch` liefert `503 NO_OVERLAY_PERMISSION` | Ab Android 10 fehlt die Berechtigung *„Über anderen Apps einblenden“*. In BabyCam-Starter unter Berechtigungen freigeben. |
| BabyCam öffnet sich trotz `200 OK` nicht auf dem Bildschirm | Displaysperre ist noch aktiv (auf „Keine“ stellen) oder ein herstellerspezifisches Hintergrund-Limit blockiert die App (bei Xiaomi/MIUI zusätzlich „Im Hintergrund starten“ in den App-Berechtigungen erlauben). |
| Dienst ist nach einigen Stunden im Standby nicht mehr erreichbar | Akku-Optimierung für **BabyCam-Starter** auf *Uneingeschränkt* setzen und bei Samsung zur Liste *„Nie automatisch in Standby“* hinzufügen. |
| `GET :8082/status` hängt oder gibt Timeout | Prüfen, ob im Router *AP/Client-Isolation* aus ist und die WLAN-IP des Handys sich nicht per DHCP geändert hat (am besten im Router feste IP für das Kamera-Handy vergeben). |
