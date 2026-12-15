# LelaRemote – Fernbedienung, Touchmaus & Air-Mouse für Tab5

Dieses Verzeichnis enthält die Begleit-Apps (Companions) für **Windows** und **Android TV**, damit das M5Stack Tab5 (Lela OS) als Touchpad, LG-Magic-Remote-ähnliche Air-Mouse (über den BMI270-Lagesensor), Medien-Fernbedienung und externe Tastatur genutzt werden kann.

## Enthaltene Dateien

* `windows\LelaRemote.exe` — Fertig kompilierter Windows-Tray-Dienst (C# / .NET Framework 4.x, `SendInput`).
* `windows\LelaRemoteWin.cs` & `windows\build.bat` — Quelltext und Build-Skript.
* `LelaRemote-AndroidTV.apk` — Fertig gebaute Android-TV-Begleit-APK.
* `android\` — Kompletter Android-Gradle-Quelltext.
* `LelaRemote-WearOS.apk` — Fertig gebaute Wear-OS-Controller-APK (z. B. Pixel Watch 4: Air-Mouse, Wrist-Pinch-Klick, Kronen-Scroll & Zielscheiben-Kalibrierung).
* `wear\` — Kompletter Wear-OS-Gradle-Quelltext.

## Einrichtung Windows Laptop

1. `windows\LelaRemote.exe` starten (erscheint als kleines blaues Maus-Symbol unten rechts in der Taskleiste / Infobereich).
2. Rechtsklick auf das Symbol → **Einstellungen...**:
   * **UDP-Port** (Standard: `8765`) prüfen und ggf. ein **Token** vergeben.
   * Optional **„Mit Windows starten (Autostart)“** aktivieren.
3. Falls das Tab5 den PC nicht erreicht, Windows Defender Firewall für UDP-Port `8765` im privaten Netz freigeben:
   ```cmd
   netsh advfirewall firewall add rule name="LelaRemote" dir=in action=allow protocol=UDP localport=8765
   ```

## Einrichtung Android TV

1. `LelaRemote-AndroidTV.apk` auf dem Android TV installieren (z. B. per USB-Stick / Dateimanager oder `adb install -r LelaRemote-AndroidTV.apk`).
2. Die App **LelaRemote TV** auf dem Fernseher einmal öffnen:
   * Angezeigte **Geräte-IP** notieren.
   * Auf **„Bedienungshilfe öffnen“** klicken und **„LelaRemote Maus & Steuerung“** einschalten (dadurch erhält die App Rechte für Mauszeiger, Klicks, Scrollen und Tasten ohne zusätzliche Overlay-Berechtigung).
3. Ab dem nächsten Start startet der Dienst automatisch beim Hochfahren (`BOOT_COMPLETED`).

## Einrichtung Pixel Watch / Wear OS

1. Auf der Uhr unter *Einstellungen → Entwickleroptionen → Kabelloses Debugging* aktivieren und im selben WLAN per ADB verbinden:
   ```cmd
   adb pair <Uhr-IP>:<Pair-Port>
   adb connect <Uhr-IP>:<Port>
   adb install -r LelaRemote-WearOS.apk
   ```
2. App **LelaRemote** auf der Uhr öffnen (fordert WLAN an, sucht PC/Android TV per Discovery und steuert über Handgelenk-Zeiger + Pinch-Klick + Drehkrone).

## Einrichtung auf dem Tab5 (Lela OS)

* **Schnelleinstieg:** Von oben nach unten wischen (Schnelleinstellungen) → **`Fernbedienung`**.
* **HA-Dashboard:** Im HA-Bearbeitungsmodus (oder im Web-Konfigurator unter `http://<tab5-ip>/ha_editor`) ein Widget vom Typ **`remote_pad`** hinzufügen.
* Über das Zahnrad-Symbol (`⚙`) oben in der Fernbedienungs-Ansicht werden Zielgeräte (Name, IP, Port `8765`, optional Token, Typ Windows/Android TV, optional HA-`remote.*`-Entität als Fallback) gespeichert (`/remote_targets.json`).
* Mit dem Modus-Schalter **`Trackpad | Air-Mouse`** wechselst du zwischen Touchpad und Lagesensor-Zeiger (`Halten & Tab5 bewegen`).
* Ist die externe **M5Stack Tab5 70-Tasten-Tastatur (A164)** angeschlossen, werden Tastendrücke im Fernbedienungs-Popup automatisch an den PC bzw. Android TV weitergeleitet.

## Netzwerkprotokoll (UDP, Standardport 8765)

Alle Befehle sind kompakte UTF-8-JSON-Pakete (optional mit `"t":"<token>"`):
* `{"c":"ping"}` → Antwort `{"c":"pong","os":"win"|"atv","name":"..."}`
* `{"c":"move","dx":12,"dy":-6}`
* `{"c":"click","b":0,"a":0}` (`b`: 0=links, 1=rechts, 2=mitte; `a`: 0=klick, 1=down, 2=up)
* `{"c":"scroll","dx":0,"dy":-1}`
* `{"c":"text","s":"Hallo Welt"}`
* `{"c":"hid","m":0,"k":4}` (USB-HID Modifier + Keycode)
* `{"c":"key","n":"up|down|left|right|ok|enter|back|home|menu|esc|bs|tab|del|vol_up|vol_down|mute|play_pause|next|prev"}`
