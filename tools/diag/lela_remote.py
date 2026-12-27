#!/usr/bin/env python3
"""PC-Seite der USB-Fernsteuerung von Lela OS (Gegenstueck zu src/system/DiagRemote).

Braucht pyserial; das Python von PlatformIO bringt es mit:
    %USERPROFILE%\\.platformio\\penv\\Scripts\\python.exe tools\\diag\\lela_remote.py --port COM13 ping

Befehle:
    ping                      Antwortet das Geraet?
    status                    Laufzeit, WLAN, Speicher, Ansicht
    screen <name>             Ansicht wechseln: dashboard, catmat, baby, ha, settings
    shot <datei.png>          Bildschirmfoto ueber USB holen
    tap <x> <y>               tippen (Bildschirm 1280x720, Ursprung oben links)
    swipe <x1> <y1> <x2> <y2> wischen
    pattern on|off            Testbild statt Kamerabild - nur damit gibt das Geraet
                              Fotos mit sichtbarem Video heraus; "on" nur, solange
                              kein Video zu sehen ist
    do <schritt> ...          mehrere Schritte mit EINEM Oeffnen des Anschlusses:
                              ping, status, screen=<name>, shot=<datei.png>,
                              tap=<x>,<y>, swipe=<x1>,<y1>,<x2>,<y2>, pattern=on|off,
                              wait=<sekunden>, log=<sekunden>
    log <sekunden> [datei]    Log mitschneiden; ueberlebt Neustarts des Geraets
                              (--send <befehl>: vorher einen Befehl schicken,
                              z. B. um einen Absturz samt Neustart festzuhalten)

Tippen und Wischen: Push-to-Talk loest das Geraet dabei nie aus, und auf der
Home-Assistant-Ansicht lehnt es beides ab (dort haengen echte Geraete dran).

Der Anschluss kann nur von einem Programm geoeffnet werden: der Monitor in
VS Code muss dafuer geschlossen sein. Das Geraet braucht eine Firmware mit
DIAG_TEST_TOOLS (DebugFlags.h).

Datenformat des Bildschirmfotos: siehe src/system/DiagRemoteCodec.h.
"""
import argparse
import base64
import struct
import sys
import time
import zlib

REPLY_PREFIX = "@lela "


def open_port(name):
    import serial  # erst hier: --help soll auch ohne pyserial gehen

    port = serial.Serial()
    port.port = name
    port.baudrate = 115200
    port.timeout = 0.2
    # Wie monitor_dtr/monitor_rts in platformio.ini: beide Leitungen unten
    # lassen, sonst startet der USB-Baustein des ESP32-P4 das Geraet neu.
    port.dtr = False
    port.rts = False
    port.open()
    return port


class Link:
    """Zeilenweises Lesen vom Anschluss. Haelt angefangene und schon gelesene,
    aber noch nicht abgeholte Zeilen ueber mehrere Aufrufe hinweg fest - sonst
    ginge verloren, was direkt hinter einer Antwort kommt."""

    def __init__(self, port):
        self.port = port
        self.pending = b""

    def lines(self, seconds, reconnect=False):
        """Liefert Textzeilen, bis `seconds` verstrichen sind.

        Mit reconnect=True wird ein verschwundener Anschluss (Neustart des
        Geraets) neu geoeffnet, statt abzubrechen; die Luecke erscheint als
        eigene Zeile im Ergebnis."""
        import serial

        deadline = time.time() + seconds
        while True:
            while b"\n" in self.pending:
                raw, self.pending = self.pending.split(b"\n", 1)
                yield raw.decode("utf-8", errors="replace").rstrip("\r")
            if time.time() >= deadline:
                return
            try:
                self.pending += self.port.read(4096)
            except serial.SerialException:
                if not reconnect:
                    raise
                yield "--- Anschluss weg (%s) ---" % time.strftime("%H:%M:%S")
                self._reopen(deadline)
                yield "--- Anschluss wieder da (%s) ---" % time.strftime("%H:%M:%S")

    def _reopen(self, deadline):
        """Oeffnet den Anschluss neu, sobald er wieder da ist (bis zur Frist)."""
        import serial

        name = self.port.port
        try:
            self.port.close()
        except serial.SerialException:
            pass
        while time.time() < deadline:
            try:
                self.port = open_port(name)
                return
            except serial.SerialException:
                time.sleep(0.3)
        raise SystemExit("Anschluss %s kam bis zum Ende des Mitschnitts nicht zurueck." % name)

    def send(self, command):
        self.port.write(("lela " + command + "\n").encode("ascii"))
        self.port.flush()

    def wait_reply(self, starts_with, seconds):
        """Erste Antwortzeile, die mit `starts_with` beginnt (ohne Praefix), sonst None."""
        for line in self.lines(seconds):
            if line.startswith(REPLY_PREFIX) and line[len(REPLY_PREFIX):].startswith(starts_with):
                return line[len(REPLY_PREFIX):]
        return None


def rle565_decode(data):
    """Kodierte Bytes -> Liste von RGB565-Werten (Format: DiagRemoteCodec.h)."""
    pixels = []
    i = 0
    while i < len(data):
        control = data[i]
        i += 1
        if control < 128:
            count = control + 1
            if i + count * 2 > len(data):
                raise ValueError("Bilddaten enden mitten in einem Abschnitt")
            pixels.extend(struct.unpack_from("<%dH" % count, data, i))
            i += count * 2
        else:
            if i + 2 > len(data):
                raise ValueError("Bilddaten enden mitten in einem Abschnitt")
            pixels.extend(struct.unpack_from("<H", data, i) * (control - 126))
            i += 2
    return pixels


def write_png(path, width, height, pixels565):
    """Schreibt RGB565-Pixel als PNG (8 Bit je Farbe), ohne weitere Bibliotheken."""
    rows = bytearray()
    for y in range(height):
        rows.append(0)  # Filtertyp "keiner"
        for value in pixels565[y * width:(y + 1) * width]:
            r, g, b = (value >> 11) & 0x1F, (value >> 5) & 0x3F, value & 0x1F
            rows += bytes(((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)))

    def chunk(kind, payload):
        body = kind + payload
        return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n")
        out.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
        out.write(chunk(b"IDAT", zlib.compress(bytes(rows), 6)))
        out.write(chunk(b"IEND", b""))


def fields(body):
    """'shot begin w=1280 h=720' -> {'w': '1280', 'h': '720'}"""
    return dict(part.split("=", 1) for part in body.split() if "=" in part)


# Solange das Testbild erst anlaeuft, lehnt das Geraet Fotos mit sichtbarem
# Video noch ab ("pattern-starting"). So lange wird es erneut versucht.
PATTERN_START_WAIT_S = 8


def cmd_shot(link, path):
    deadline = time.time() + PATTERN_START_WAIT_S
    while True:
        link.send("shot")
        begin = link.wait_reply("shot ", 5)
        if begin is None:
            print("Keine Antwort auf 'shot'.")
            return 1
        if begin.startswith("shot begin"):
            break
        if begin == "shot refused pattern-starting" and time.time() < deadline:
            time.sleep(0.3)
            continue
        print("Abgelehnt:", begin)
        return 1
    info = fields(begin)
    width, height = int(info["w"]), int(info["h"])

    data = bytearray()
    rows = 0
    end = None
    started = time.time()
    for line in link.lines(120):
        if not line.startswith(REPLY_PREFIX):
            continue
        body = line[len(REPLY_PREFIX):]
        if body.startswith("d "):
            data += base64.b64decode(body[2:])
            rows += 1
        elif body.startswith("shot end"):
            end = fields(body)
            break
    if end is None:
        print("Bildschirmfoto unvollstaendig: %d von %d Zeilen." % (rows, height))
        return 1

    crc = zlib.crc32(bytes(data)) & 0xFFFFFFFF
    if rows != height or len(data) != int(end["bytes"]) or crc != int(end["crc"], 16):
        print("Uebertragung fehlerhaft: %d/%d Zeilen, %d/%s Bytes, CRC %08x/%s."
              % (rows, height, len(data), end["bytes"], crc, end["crc"]))
        return 1

    pixels = rle565_decode(bytes(data))
    if len(pixels) != width * height:
        print("Bildgroesse passt nicht: %d Pixel statt %d." % (len(pixels), width * height))
        return 1
    write_png(path, width, height, pixels)
    print("%s: %dx%d, %d KB uebertragen in %.1f s (Aufnahme %s ms)."
          % (path, width, height, len(data) // 1024, time.time() - started, info.get("capture_ms", "?")))
    return 0


def cmd_log(link, seconds, path, command=None):
    out = open(path, "w", encoding="utf-8", newline="\n") if path else None
    count = 0
    if command:
        link.send(command)
    try:
        for line in link.lines(seconds, reconnect=True):
            count += 1
            if out:
                out.write(line + "\n")
            else:
                print(line)
    finally:
        if out:
            out.close()
    if path:
        print("%d Zeilen in %s." % (count, path))
    return 0


# Befehl -> (Anfang der Antwort, Anfaenge der Antworten, die ein Fehlschlag sind)
REPLIES = {
    "ping":    ("pong", ()),
    "status":  ("status ", ()),
    "screen":  ("screen ", ("screen unknown", "screen failed")),
    "tap":     ("touch ", ("touch refused", "touch timeout", "touch aborted")),
    "swipe":   ("touch ", ("touch refused", "touch timeout", "touch aborted")),
    "turn":    ("turn ", ("turn refused",)),
    "key":     ("key ", ("key refused",)),
    "pattern": ("pattern ", ("pattern refused", "pattern failed", "pattern unknown")),
}

# Unter Last (Video im Fenster) braucht das Geraet fuer eine Geste viele
# Sekunden; es bricht selbst nach 30 s ab.
REPLY_WAIT_S = {"tap": 35, "swipe": 35}


def simple_command(link, text):
    """Befehl mit einer Antwortzeile: schicken, Antwort ausgeben. 0 bei Erfolg."""
    expect, failures = REPLIES[text.split()[0]]
    link.send(text)
    answer = link.wait_reply(expect, REPLY_WAIT_S.get(text.split()[0], 6))
    if answer is None:
        print("Keine Antwort auf '%s' (Firmware mit DIAG_TEST_TOOLS? Monitor geschlossen?)" % text)
        return 1
    print(answer)
    return 1 if answer.startswith(failures) else 0


def cmd_do(link, steps):
    """Fuehrt Schritte nacheinander aus; bricht beim ersten Fehler ab."""
    for step in steps:
        name, _, value = step.partition("=")
        if name in ("ping", "status") and not value:
            result = simple_command(link, name)
        elif name in ("screen", "pattern", "turn") and value:
            result = simple_command(link, name + " " + value)
        elif name in ("tap", "swipe", "key") and value:
            result = simple_command(link, name + " " + value.replace(",", " "))
        elif name == "shot" and value:
            result = cmd_shot(link, value)
        elif name == "wait" and value:
            time.sleep(float(value))
            result = 0
        elif name == "log" and value:
            result = cmd_log(link, float(value), None)
        else:
            print("Unbekannter Schritt: %s" % step)
            return 2
        if result != 0:
            return result
    return 0


def main():
    parser = argparse.ArgumentParser(description="USB-Fernsteuerung fuer Lela OS")
    parser.add_argument("--port", default="COM13", help="serieller Anschluss (Vorgabe COM13)")
    parser.add_argument("command", choices=["ping", "status", "screen", "shot", "tap", "swipe", "pattern", "turn", "key", "log", "do"])
    parser.add_argument("args", nargs="*")
    parser.add_argument("--send", metavar="BEFEHL", help="nur bei log: diesen Befehl vor dem Mitschnitt schicken")
    options = parser.parse_args()

    port = open_port(options.port)
    link = Link(port)
    try:
        if options.command == "shot":
            if len(options.args) != 1:
                parser.error("shot braucht den Namen der PNG-Datei")
            return cmd_shot(link, options.args[0])
        if options.command == "log":
            if not options.args:
                parser.error("log braucht die Dauer in Sekunden")
            return cmd_log(link, float(options.args[0]), options.args[1] if len(options.args) > 1 else None,
                           options.send)

        if options.command == "do":
            if not options.args:
                parser.error("do braucht mindestens einen Schritt")
            return cmd_do(link, options.args)

        return simple_command(link, " ".join([options.command] + options.args))
    finally:
        link.port.close()   # nach einem Neustart des Geraets ist es ein neu geoeffneter Anschluss


if __name__ == "__main__":
    sys.exit(main())
