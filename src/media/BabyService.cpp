// ==============================================================================
// BabyService - Implementierung (siehe Header)
// ==============================================================================

#include "BabyService.h"
#include "I18n.h"
#include "SharedData.h"
#include "VideoLogic.h"
#include "AudioStreamLogic.h"
#include "BabyCamApi.h"
#include "CameraProfiles.h"
#include "HeapMonitor.h"
#include "secrets.h"          // Vorgabe fuer die Kamera-IP
#include <Preferences.h>
#include <esp_heap_caps.h>

// ------------------------------------------------------------------------------
// Abstimmung
// ------------------------------------------------------------------------------
// Weicht der Audiozustand vom Wunsch ab (Start fehlgeschlagen, Lautsprecher
// nicht verfuegbar), wird das Kommando in diesem Abstand wiederholt. Die
// Kommandos sind im Audio-Task idempotent; ein doppeltes schadet also nicht.
static const uint32_t AUDIO_RETRY_MS = 3000;

static const int PIP_FPS_DEFAULT = 5;
static const int PIP_FPS_MIN     = 1;
static const int PIP_FPS_MAX     = 15;

// Flash: eigener Namensraum fuer das Overlay, die Baby-Aufloesung liegt aus
// historischen Gruenden unter "catmat"/"camRes".
static const char* NVS_PIP       = "pip";
static const char* KEY_PIP_FPS   = "fps";
static const char* KEY_PIP_RES   = "res";
static const char* KEY_RES_LIST  = "resList";
static const char* KEY_RES_IP    = "resIp";
static const char* NVS_MAIN      = "catmat";
static const char* KEY_BABY_RES  = "camRes";

// ------------------------------------------------------------------------------
// Zustand - nur aus der Hauptschleife
// ------------------------------------------------------------------------------
static BabyMode s_mode            = BabyMode::Off;
static bool     s_babyViewVisible = false;
static bool     s_pipVisible      = false;
static bool     s_displayOn       = true;

static bool     s_audioWantSent   = false;   // zuletzt an AudioStreamLogic gemeldeter Wunsch
static uint32_t s_audioCmdMs      = 0;       // Zeitpunkt dieses Kommandos

static int      s_pipFps          = PIP_FPS_DEFAULT;
static String   s_pipRes;                    // Einstellung, "" = automatisch
static String   s_babyRes;                   // Einstellung der Baby-Ansicht
static String   s_appliedRes;                // zuletzt an die Kamera gesendet
static const uint8_t  RES_RETRY_MAX      = 3;
static const uint32_t RES_RETRY_MS       = 6000;
static uint8_t        s_resApplyAttempts = 0;
static uint32_t       s_resApplyMs       = 0;
static String   s_lastCamStatus;             // zuletzt gesehener camStatus (fuer PLAY-Uebergang)
static String   s_knownRes;                  // letzte bekannte Kameraliste ('\n')
static String   s_knownResIp;                // Kamera-IP, zu der s_knownRes gehoert
static bool     s_videoRestart = false;      // neue Kamera-IP: Empfang neu aufbauen

// Sicherheitsventil (siehe "Sicherheitsventil" weiter unten)
static const uint32_t MEM_CHECK_MS        = 250;
static const size_t   MEM_PAUSE_BELOW     = 12 * 1024;
static const size_t   MEM_RESUME_ABOVE    = 32 * 1024;
static const uint32_t MEM_HOLD_MIN_MS     = 10000;
static const uint32_t MEM_HOLD_MAX_MS     = 300000;
static const uint32_t MEM_CALM_MS         = 600000;
static bool     s_memPaused       = false;
static uint32_t s_memLastCheck    = 0;
static uint32_t s_memOkSince      = 0;
static uint32_t s_memHoldMs       = MEM_HOLD_MIN_MS;
static uint32_t s_memLastResume   = 0;

// Fernaktivierung / Remote-Pause (nur fuer BabyCam-Profile):
// Beim bewussten Videostart weckt Lela eine z.B. durch Inaktivitaet
// pausierte BabyCam einmalig per /api/v1/camera/on. Pausiert der Benutzer
// spaeter manuell am Handy oder ueber den Schalter, bleibt PAUSE respektiert.
static const uint32_t CAM_WAKE_GRACE_MS = 6000;
static bool     s_prevModeVideo   = false;
static bool     s_camWakePending  = false;
static uint32_t s_camWakeSentMs   = 0;
static bool     s_camRemotePaused = false;

// ------------------------------------------------------------------------------
// Hilfen
// ------------------------------------------------------------------------------
BabyMode BabyMode_From(bool video, bool audio) {
    if (video && audio) return BabyMode::VideoAudio;
    if (video)          return BabyMode::Video;
    if (audio)          return BabyMode::AudioOnly;
    return BabyMode::Off;
}

const char* BabyMode_Name(BabyMode m) {
    switch (m) {
        case BabyMode::Off:        return tr(StrId::ModeOff);
        case BabyMode::AudioOnly:  return tr(StrId::ModeAudio);
        case BabyMode::Video:      return tr(StrId::ModeVideo);
        case BabyMode::VideoAudio: return tr(StrId::ModeVideoAudio);
    }
    return "?";
}

// Waehrend des Web-Setups ruht der Dienst vollstaendig: das Setup-Portal baut
// einen eigenen Netzbetrieb auf (Access Point), in dem die Kamera ohnehin nicht
// erreichbar ist. Der gewaehlte Modus bleibt erhalten und gilt danach wieder.
static bool suspended() {
    return webSetupMode > 0 || pendingWebSetupMode > 0;
}

static BabyMode effectiveMode() {
    return suspended() ? BabyMode::Off : s_mode;
}

// Zerlegt "1280x720". false, wenn das Format nicht stimmt.
static bool parseRes(const String& res, int* w, int* h) {
    const int x = res.indexOf('x');
    if (x <= 0) return false;
    *w = res.substring(0, x).toInt();
    *h = res.substring(x + 1).toInt();
    return (*w > 0 && *h > 0);
}

// Naechster Eintrag einer '\n'-getrennten Liste ab *pos. false am Ende.
static bool nextEntry(const String& list, int* pos, String* entry) {
    while (*pos <= (int)list.length()) {
        int end = list.indexOf('\n', *pos);
        if (end < 0) end = list.length();
        *entry = list.substring(*pos, end);
        *pos = end + 1;
        if (entry->length() > 0) return true;
    }
    return false;
}

// Aktuelle Kameraliste, sonst die zuletzt gespeicherte ('\n'-getrennt). Die
// gespeicherte gilt nur fuer die Kamera, von der sie stammt: Eine andere
// Kamera (neue IP) kann andere Aufloesungen haben.
static String resolutionList() {
    if (camResCount <= 0) return (s_knownResIp == streamIp) ? s_knownRes : String();
    String list;
    for (int i = 0; i < camResCount; i++) {
        if (i > 0) list += '\n';
        list += camResolutions[i];
    }
    return list;
}

// Merkt sich die Liste der Kamera im Flash, sobald sie sich aendert. So kann
// die Einstellung auch angeboten werden, wenn die Kamera gerade aus ist.
static void rememberResolutionList() {
    if (camResCount <= 0) return;
    const String list = resolutionList();
    if (list == s_knownRes && s_knownResIp == streamIp) return;
    s_knownRes   = list;
    s_knownResIp = streamIp;
    s_appliedRes       = "";   // geaenderte Kameraliste (z.B. Linsenwechsel) -> neu abgleichen
    s_resApplyAttempts = 0;
    s_resApplyMs       = 0;
    Preferences p;
    p.begin(NVS_PIP, false);
    p.putString(KEY_RES_LIST, s_knownRes);
    p.putString(KEY_RES_IP, s_knownResIp);
    p.end();
}

// Waehlt eine Aufloesung, die die Kamera auch kann:
//   1. die gewuenschte, wenn sie in der Liste steht,
//   2. sonst die groesste kleinere (nach Flaeche) - lieber etwas weniger
//      Aufloesung als mehr Datenlast, als gewuenscht war,
//   3. sonst (alles groesser) die kleinste der Liste.
// Ein leerer oder unlesbarer Wunsch landet bei 3. Ohne Liste (Kamera noch nie
// erreicht) bleibt der Wunsch unveraendert - die Kamera entscheidet dann.
static String matchResolution(const String& wanted, const String& list) {
    if (list.length() == 0) return wanted;

    int ww = 0, wh = 0;
    const long wantedArea = parseRes(wanted, &ww, &wh) ? (long)ww * wh : 0;

    String below, smallest, entry;
    long belowArea = 0, smallestArea = 0;
    int pos = 0;
    while (nextEntry(list, &pos, &entry)) {
        if (entry == wanted) return entry;
        int w = 0, h = 0;
        if (!parseRes(entry, &w, &h)) continue;
        const long area = (long)w * h;
        if (area <= wantedArea && area > belowArea) { belowArea = area; below = entry; }
        if (smallestArea == 0 || area < smallestArea) { smallestArea = area; smallest = entry; }
    }
    return (below.length() > 0) ? below : smallest;
}

// Overlay: "" (automatisch) = kleinste; sonst wie oben. Nach einem
// Linsenwechsel kann die Liste eine andere sein.
static String effectivePipRes() {
    return matchResolution(s_pipRes, resolutionList());
}

// Baby-Ansicht: die eingestellte, abgeglichen mit der Liste der Kamera.
static String effectiveBabyRes() {
    return matchResolution(s_babyRes, resolutionList());
}

// Wer bekommt das Videobild? Die Baby-Ansicht hat Vorrang (dort gibt es kein
// Overlay); ohne sichtbaren Abnehmer wird nicht dekodiert.
static VideoOutput outputFor(bool wantVideo) {
    if (!wantVideo || !s_displayOn) return VideoOutput::None;
    if (s_babyViewVisible)          return VideoOutput::BabyView;
    if (s_pipVisible)               return VideoOutput::Pip;
    return VideoOutput::None;
}

static const char* outputName(VideoOutput out) {
    switch (out) {
        case VideoOutput::None:     return "kein Bild";
        case VideoOutput::BabyView: return "Baby-Ansicht";
        case VideoOutput::Pip:      return "Overlay";
    }
    return "?";
}

// Setzt das Ziel des Videos und meldet jeden Wechsel einmal im Log.
static void setOutput(VideoOutput out) {
    static VideoOutput last = VideoOutput::None;
    if (out != last) {
        Serial.printf("[Baby] Videoausgabe: %s -> %s\n", outputName(last), outputName(out));
        last = out;
    }
    VideoLogic_SetOutput(out);
}

static void applyOutput() {
    setOutput(outputFor(BabyMode_HasVideo(effectiveMode()) && !s_memPaused && !s_camRemotePaused));
}

// Fordert die Kameraaufloesung passend zum Abnehmer an - bei JEDEM
// Verbindungsaufbau (Videostart oder neue Kamerasitzung), nicht nur einmal je
// Boot. Startet die Kamera-App neu, hat sie wieder ihre Standardaufloesung.
//
// Ablauf je Verbindung:
//   - Ohne Video oder ohne Sitzung wird der gesendete Wert vergessen; der
//     naechste Aufbau entscheidet also neu.
//   - Entschieden wird erst mit einer Statusantwort aus DIESER Sitzung: Erst
//     dann sind Liste und Ist-Aufloesung der Kamera verlaesslich.
//   - Liefert die Kamera schon das Ziel, wird nichts gesendet. Jede Aenderung
//     startet ihren Stream neu (~3 s) - das soll nur bei echtem Bedarf passieren.
// Fremde Kameras (Expertenmodus) haben keine BabyCam-API; ihre Aufloesung
// steht in der URL.
static void reconcileResolution(bool wantVideo) {
    if (!wantVideo || !CameraProfiles_ActiveCaps().hasResolutionApi || !BabyCamApi_IsSessionReady()) {
        s_appliedRes       = "";
        s_resApplyAttempts = 0;
        s_resApplyMs       = 0;
        s_lastCamStatus    = "";
        return;
    }
    if (useCustomUrls) return;
    if (!BabyCamApi_HasSessionStatus()) return;

    // Kehrt die Kamera aus PAUSE nach PLAY zurueck (z.B. manueller Schalter),
    // darf die Zielaufloesung einmal neu abgeglichen werden. Waehrend PAUSE
    // keine Aufloesungsumschaltung anstossen.
    if (camStatus == "PLAY" && s_lastCamStatus != "PLAY") {
        s_appliedRes       = "";
        s_resApplyAttempts = 0;
        s_resApplyMs       = 0;
    }
    s_lastCamStatus = camStatus;
    if (camStatus == "PAUSE") return;

    // BabyCam lehnt change-resolution lautlos ab, solange die Kamera-Vorschau
    // nach initServer noch startet (resolution = "" oder "0x0").
    int curW = 0, curH = 0;
    if (!parseRes(currentCamRes, &curW, &curH)) return;

    String target;
    if (s_babyViewVisible)      target = effectiveBabyRes();
    else if (s_pipVisible)      target = effectivePipRes();
    else                        return;   // kein Abnehmer: nichts umstellen

    if (target.length() == 0) return;

    const char* forWhom = s_babyViewVisible ? "Baby-Ansicht" : "Overlay";
    if (target == currentCamRes) {
        if (s_appliedRes != target) {
            Serial.printf("[Baby] Kamera-Aufloesung %s passt bereits (fuer %s)\n", target.c_str(), forWhom);
        }
        s_appliedRes       = target;
        s_resApplyAttempts = 0;
        s_resApplyMs       = 0;
        return;
    }

    const uint32_t now = millis();
    if (target != s_appliedRes) {
        s_appliedRes       = target;
        s_resApplyAttempts = 0;
        s_resApplyMs       = 0;
    } else {
        if (s_resApplyAttempts >= RES_RETRY_MAX || (now - s_resApplyMs) < RES_RETRY_MS) {
            return;
        }
    }

    int w = 0, h = 0;
    if (!parseRes(target, &w, &h)) return;

    s_resApplyAttempts++;
    s_resApplyMs = now;
    const String& wanted = s_babyViewVisible ? s_babyRes : s_pipRes;
    Serial.printf("[Baby] Kamera-Aufloesung %s -> %s (eingestellt: %s, fuer %s, Versuch %u/%u)\n",
                  currentCamRes.c_str(), target.c_str(),
                  wanted.length() > 0 ? wanted.c_str() : "automatisch", forWhom,
                  (unsigned)s_resApplyAttempts, (unsigned)RES_RETRY_MAX);
    // Kurz vor der Umschaltung neue Einzelabrufe pausieren (im Strom-Modus
    // ohne Wirkung), damit die Kamera ungestoert durch stopPreview/startPreview geht.
    VideoLogic_HoldFetch(800);
    BabyCamApi_SetResolution(w, h);
}

// Prueft den Kamerastatus der BabyCam (nur hasBabyCamApi) auf "PAUSE":
// - Beim Starten der Videowiedergabe (oder Wechsel auf ein BabyCam-Profil)
//   wird eine pausierte BabyCam einmalig aktiviert.
// - Wird die Kamera waehrend der Sitzung am Handy oder ueber das Zahnrad
//   pausiert, pausiert Tab5 den Videoempfang und wartet auf Reaktivierung.
static void reconcileCameraState(bool modeWantsVideo, const CameraCapabilities& caps) {
    const bool risingVideo = modeWantsVideo && !s_prevModeVideo;
    s_prevModeVideo = modeWantsVideo;

    if (!caps.hasBabyCamApi || useCustomUrls || !modeWantsVideo) {
        s_camWakePending  = false;
        s_camWakeSentMs   = 0;
        s_camRemotePaused = false;
        return;
    }

    if (risingVideo) {
        s_camWakePending = true;
        s_camWakeSentMs  = 0;
    }

    if (!BabyCamApi_HasSessionStatus()) return;

    const uint32_t now = millis();
    if (camStatus == "PAUSE") {
        if (s_camWakePending) {
            s_camWakePending  = false;
            s_camWakeSentMs   = now ? now : 1;
            s_camRemotePaused = false;
            Serial.println("[Baby] BabyCam ist pausiert - aktiviere Kamera (/api/v1/camera/on).");
            VideoLogic_HoldFetch(1500);
            BabyCamApi_SetCameraActive(true);
            return;
        }
        if (s_camWakeSentMs != 0 && (now - s_camWakeSentMs) < CAM_WAKE_GRACE_MS) {
            return;
        }
        s_camWakeSentMs = 0;
        if (!s_camRemotePaused) {
            s_camRemotePaused = true;
            Serial.println("[Baby] BabyCam wurde pausiert - Videostream angehalten, warte auf Aktivierung.");
        }
        return;
    }

    s_camWakePending = false;
    s_camWakeSentMs  = 0;
    if (s_camRemotePaused) {
        s_camRemotePaused = false;
        Serial.println("[Baby] BabyCam wieder aktiv - Videostream wird fortgesetzt.");
    }
}

// Gleicht den Babyphone-Ton ab. Pegel- statt flankengesteuert: ein
// fehlgeschlagener Start wird nach AUDIO_RETRY_MS wiederholt, statt dass der
// Ton stumm bleibt, bis jemand den Modus erneut waehlt.
static void reconcileAudio(bool want) {
    // Waehrend Push-to-Talk gehoert die Audio-Hardware dem Gegensprechen. Der
    // Audio-Task setzt die Wiedergabe danach selbst fort; eine Aenderung des
    // Wunsches wird erst nach dem Loslassen weitergereicht.
    if (isPTTActive) return;

    const uint32_t now = millis();

    if (want != s_audioWantSent) {
        s_audioWantSent = want;
        s_audioCmdMs    = now;
        if (want) AudioStreamLogic_StartBaby();
        else      AudioStreamLogic_StopBaby();
        return;
    }

    if (want == (bool)isAudioStreaming) return;
    if (now - s_audioCmdMs < AUDIO_RETRY_MS) return;

    s_audioCmdMs = now;
    if (want) AudioStreamLogic_StartBaby();
    else      AudioStreamLogic_StopBaby();
}

// ------------------------------------------------------------------------------
// Sicherheitsventil: Video bei knappem DMA-Speicher pausieren
// ------------------------------------------------------------------------------
// Der WLAN-Treiber (ESP-Hosted ueber SDIO) holt sich fuer jeden Empfangsblock
// bis zu 7,5 KB zusammenhaengenden, DMA-faehigen internen Speicher. Bekommt er
// ihn nicht, bricht er ab ("assert failed: sdio_rx_get_buffer") - das ganze
// Geraet startet neu, Katzenalarm und Babyphone inklusive.
//
// Der Videostrom ist der groesste Netzverbraucher, auf den wir verzichten
// koennen. Wird der Speicher knapp, pausiert deshalb NUR das Video; Ton und
// Alarme laufen weiter. Ein beherrschter Verzicht statt eines Absturzes.
//
// Gegen Pendeln: Fortgesetzt wird erst, wenn der Speicher eine Weile deutlich
// ueber der Schwelle lag. Folgt kurz darauf die naechste Pause, verdoppelt
// sich diese Wartezeit (bis 5 min); nach 10 min Ruhe beginnt sie von vorn.


static void updateMemoryValve(bool videoWanted) {
    // Ohne Videowunsch gibt es nichts zu pausieren - und beim naechsten
    // Einschalten soll nicht eine alte Pause nachwirken.
    if (!videoWanted) { s_memPaused = false; return; }

    const uint32_t now = millis();
    if (now - s_memLastCheck < MEM_CHECK_MS) return;
    s_memLastCheck = now;

    const size_t dmaBlock = heap_caps_get_largest_free_block(MALLOC_CAP_DMA);

    if (!s_memPaused) {
        if (dmaBlock >= MEM_PAUSE_BELOW) return;
        s_memPaused  = true;
        s_memOkSince = 0;
        const bool soonAgain = (s_memLastResume != 0) && (now - s_memLastResume < MEM_CALM_MS);
        s_memHoldMs = soonAgain ? ((s_memHoldMs * 2 > MEM_HOLD_MAX_MS) ? MEM_HOLD_MAX_MS : s_memHoldMs * 2)
                                : MEM_HOLD_MIN_MS;
        Serial.printf("[Baby] Speicher knapp (DMA-Block %u KB) - Video pausiert, Ton laeuft weiter.\n",
                      (unsigned)(dmaBlock / 1024));
        HeapMonitor_Log("Video pausiert");
        return;
    }

    if (dmaBlock < MEM_RESUME_ABOVE) { s_memOkSince = 0; return; }
    if (s_memOkSince == 0) s_memOkSince = now ? now : 1;
    if (now - s_memOkSince < s_memHoldMs) return;

    s_memPaused     = false;
    s_memLastResume = now;
    Serial.printf("[Baby] Speicher wieder ausreichend (DMA-Block %u KB) - Video laeuft weiter.\n",
                  (unsigned)(dmaBlock / 1024));
}

// ------------------------------------------------------------------------------
// Oeffentliche Schnittstelle
// ------------------------------------------------------------------------------
void BabyService_Init() {
    s_mode            = BabyMode::Off;   // Entscheidung: nach Neustart immer "Aus"
    s_babyViewVisible = false;
    s_pipVisible      = false;
    s_displayOn       = true;
    s_audioWantSent   = false;
    s_audioCmdMs      = 0;
    s_appliedRes       = "";
    s_resApplyAttempts = 0;
    s_resApplyMs       = 0;
    s_lastCamStatus    = "";
    s_prevModeVideo   = false;
    s_camWakePending  = false;
    s_camWakeSentMs   = 0;
    s_camRemotePaused = false;

    // Schreibbar oeffnen: ein lesendes begin() auf einen noch nie benutzten
    // Namensraum schlaegt fehl und meldet "nvs_open failed: NOT_FOUND".
    Preferences p;
    p.begin(NVS_PIP, false);
    s_pipFps   = p.getInt(KEY_PIP_FPS, PIP_FPS_DEFAULT);
    // isKey() vorab: getString() auf einen fehlenden Schluessel meldet sonst
    // bei jedem Start "nvs_get_str len fail".
    s_pipRes   = p.isKey(KEY_PIP_RES)  ? p.getString(KEY_PIP_RES, "")  : String();
    s_knownRes = p.isKey(KEY_RES_LIST) ? p.getString(KEY_RES_LIST, "") : String();
    // Listen aus der Zeit vor der IP-Zuordnung gehoeren zur aktuellen Kamera.
    s_knownResIp = p.isKey(KEY_RES_IP) ? p.getString(KEY_RES_IP, "") : streamIp;
    p.end();
    if (s_pipFps < PIP_FPS_MIN || s_pipFps > PIP_FPS_MAX) s_pipFps = PIP_FPS_DEFAULT;

    p.begin(NVS_MAIN, true);
    s_babyRes = p.getString(KEY_BABY_RES, "1280x720");
    p.end();

    isStreamActive           = false;
    isBabyApiActive          = false;
    isBabyRemoteStartAllowed = false;
    VideoLogic_SetOutput(VideoOutput::None);
    VideoLogic_SetPipFps(s_pipFps);
}

void BabyService_Update() {
    const CameraCapabilities caps = CameraProfiles_ActiveCaps();
    if (caps.hasBabyCamApi && !useCustomUrls && !suspended() && s_mode != BabyMode::Off) {
        if (BabyCamApi_ConsumeRemoteStop()) {
            Serial.println("[Baby] BabyCam am Handy beendet - Stream wird pausiert.");
            BabyService_SetMode(BabyMode::Off);
        }
    } else {
        BabyCamApi_ConsumeRemoteStop();
    }

    const BabyMode eff = effectiveMode();
    const bool modeWantsVideo = BabyMode_HasVideo(eff);

    // 1. Kamerasitzung (Heartbeat und Statusabfrage in BabyCamApi). Nur fuer
    //    BabyCam-Profile noetig.
    isBabyApiActive          = caps.hasBabyCamApi && !suspended() && (eff != BabyMode::Off || s_babyViewVisible);
    isBabyRemoteStartAllowed = caps.hasBabyCamApi && !suspended() && (eff != BabyMode::Off);
    if (caps.hasResolutionApi) {
        rememberResolutionList();
    }

    reconcileCameraState(modeWantsVideo, caps);
    updateMemoryValve(modeWantsVideo);
    const bool wantVideo = modeWantsVideo && !s_memPaused && !s_camRemotePaused;
    const bool wantAudio = BabyMode_HasAudio(eff) && caps.hasAudio;

    // 2. Videoempfang. Start/Stop sind idempotent und billig, siehe V-03 in
    //    VideoLogic: der Start holt sich so automatisch nach, sobald ein
    //    auslaufender Vorgaenger-Task weg ist.
    //    Nach einem Wechsel der Kamera-IP einmal stoppen: Der Netz-Task hinge
    //    sonst an der alten Adresse, solange deren Verbindung noch steht. Der
    //    naechste Durchlauf startet ihn wieder.
    isStreamActive = wantVideo;
    if (s_videoRestart) {
        s_videoRestart = false;
        VideoLogic_Stop();
    } else if (wantVideo) {
        VideoLogic_Start();
    } else {
        VideoLogic_Stop();
    }

    // 3. Videoausgabe und passende Kameraaufloesung
    const VideoOutput out = outputFor(wantVideo);
    setOutput(out);
    reconcileResolution(wantVideo);

    // 4. Babyphone-Ton
    reconcileAudio(wantAudio);
}

void BabyService_SetMode(BabyMode m) {
    if (m == s_mode) return;
    Serial.printf("[Baby] Modus: %s -> %s\n", BabyMode_Name(s_mode), BabyMode_Name(m));
    s_mode = m;
}

BabyMode BabyService_GetMode() {
    return s_mode;
}

const char* BabyService_Describe() {
    static char buf[40];
    snprintf(buf, sizeof(buf), "%s | %s",
             BabyMode_Name(effectiveMode()), outputName(VideoLogic_GetOutput()));
    return buf;
}

bool BabyService_IsVideoMemoryPaused() {
    return s_memPaused;
}

bool BabyService_IsCameraRemotePaused() {
    return s_camRemotePaused;
}

bool BabyService_IsVideoActive() {
    return BabyMode_HasVideo(effectiveMode());
}

void BabyService_SetVideo(bool on) {
    BabyService_SetMode(BabyMode_From(on, BabyMode_HasAudio(s_mode)));
}

void BabyService_SetAudio(bool on) {
    BabyService_SetMode(BabyMode_From(BabyMode_HasVideo(s_mode), on));
}

void BabyService_SetBabyViewVisible(bool visible) {
    s_babyViewVisible = visible;
    applyOutput();
}

void BabyService_SetPipVisible(bool visible) {
    s_pipVisible = visible;
    applyOutput();
}

void BabyService_SetDisplayOn(bool on) {
    s_displayOn = on;
    applyOutput();
}

void BabyService_SetCameraIp(const String& ip) {
    String value = ip;
    value.trim();

    // Leer heisst "Vorgabe": Schluessel entfernen statt leer speichern (wie
    // beim Laden in SharedData, prefOrSecret).
    Preferences p;
    p.begin(NVS_MAIN, false);
    if (value.length() > 0)     p.putString("strIp", value);
    else if (p.isKey("strIp"))  p.remove("strIp");
    p.end();

    const String effective = value.length() > 0 ? value : String(SECRET_STREAM_IP);
    if (effective == streamIp) return;

    Serial.printf("[Baby] Kamera-IP %s -> %s\n", streamIp.c_str(), effective.c_str());
    streamIp = effective;
    s_appliedRes       = "";        // die neue Kamera hat ihre eigene Aufloesung
    s_resApplyAttempts = 0;
    s_resApplyMs       = 0;
    s_lastCamStatus    = "";
    BabyCamApi_ResetSession();
    s_camWakePending  = CameraProfiles_ActiveCaps().hasBabyCamApi && !useCustomUrls && BabyMode_HasVideo(effectiveMode());
    s_camWakeSentMs   = 0;
    s_camRemotePaused = false;
    s_videoRestart    = true;    // siehe BabyService_Update
}

void BabyService_SetBabyResolution(const String& res) {
    // currentCamRes bleibt unberuehrt: es ist der von der Kamera gemeldete
    // Ist-Wert. Frueher wurde hier die Einstellung hineingeschrieben - Anzeige
    // und Einstellung liefen dann ueber die Statusabfrage auseinander.
    s_babyRes = res;
    Preferences p;
    p.begin(NVS_MAIN, false);
    p.putString(KEY_BABY_RES, res);
    p.end();
}

void BabyService_SetPipResolution(const String& res) {
    s_pipRes = res;
    Preferences p;
    p.begin(NVS_PIP, false);
    p.putString(KEY_PIP_RES, res);
    p.end();
}

String BabyService_GetBabyResolutionSetting() {
    return s_babyRes;
}

String BabyService_GetBabyResolution() {
    return effectiveBabyRes();
}

String BabyService_GetPipResolutionSetting() {
    return s_pipRes;
}

String BabyService_GetPipResolution() {
    return effectivePipRes();
}

String BabyService_GetResolutionOptions() {
    return resolutionList();
}

void BabyService_SetPipFps(int fps) {
    if (fps < PIP_FPS_MIN) fps = PIP_FPS_MIN;
    if (fps > PIP_FPS_MAX) fps = PIP_FPS_MAX;
    s_pipFps = fps;
    VideoLogic_SetPipFps(fps);
    Preferences p;
    p.begin(NVS_PIP, false);
    p.putInt(KEY_PIP_FPS, fps);
    p.end();
}

int BabyService_GetPipFps() {
    return s_pipFps;
}

void BabyService_OnProfileChanged() {
    camBatteryPercent = -1;
    s_appliedRes       = "";
    s_resApplyAttempts = 0;
    s_resApplyMs       = 0;
    s_lastCamStatus    = "";
    BabyCamApi_ResetSession();
    s_camWakePending  = CameraProfiles_ActiveCaps().hasBabyCamApi && !useCustomUrls && BabyMode_HasVideo(effectiveMode());
    s_camWakeSentMs   = 0;
    s_camRemotePaused = false;
    VideoLogic_ResetLastFrameSize();
    VideoLogic_OnProfileChanged();
    s_videoRestart = true;
    AudioStreamLogic_ApplyConfig();
}
