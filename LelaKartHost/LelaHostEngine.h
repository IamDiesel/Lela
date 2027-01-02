#pragma once
// Portable Lela Lua Game Engine (gfx.*, r3d.*, input.*, sfx.*, game.*, imu.*, net.*)
#include <stdint.h>
#include <string>
#include <vector>

namespace LelaHostEngine {

struct InputState {
    bool    left    = false;
    bool    right   = false;
    bool    up      = false;
    bool    down    = false;
    bool    jump    = false;   // Hop / Jump / Confirm alias
    bool    action  = false;   // Item / Action alias
    bool    drift   = false;   // Dedicated Drift hold (R1/R2/A)
    bool    brake   = false;   // Dedicated Brake (B/Down)
    bool    item    = false;   // Dedicated Item (L1/L2/X/Y)
    bool    confirm = false;
    bool    back    = false;
    bool    start   = false;
    float   steerAxis  = 0.0f; // -1.0 .. +1.0 analog stick
    bool    hasGamepad = false;
    uint32_t pad       = 0;    // Einzelne Controller-Tasten, siehe PadBit (fuer eigene Belegung im Spiel)
    static constexpr int MORE_PADS = 5;
    uint32_t morePads[MORE_PADS] = {};   // weitere Controller am selben Geraet, siehe input.pad2(n)
    static constexpr int RAW_PADS = 6;
    uint32_t rawPads[RAW_PADS] = {};     // jeder Controller einzeln, Bits wie morePads, siehe input.pad_raw(n)
    uint8_t source     = 0;    // LelaInputSource (0=Touch,1=Imu,2=Gamepad,3=Keyboard)
    struct TouchPt { int x, y; };
    TouchPt touches[4] = {};
    int     touchCount = 0;
};

// Bits fuer InputState::pad bzw. input.pad() in Lua. Gleiche Werte in MainActivity.java.
enum PadBit : uint32_t {
    PAD_A = 1, PAD_B = 2, PAD_X = 4, PAD_Y = 8, PAD_L1 = 16, PAD_R1 = 32, PAD_L2 = 64, PAD_R2 = 128
};

struct GameInfo {
    std::string id;
    std::string title;
};

struct FrameOutput {
    const uint16_t* rgb565 = nullptr;
    int             width  = 640;
    int             height = 332;
    float           fps    = 0.0f;
    bool            exitRequested = false;
    bool            smoothFilter  = false;
    bool            onGpu         = false;      // liegt auf der Grafikeinheit; rgb565 stimmt dann nur mit setNeedPicture(true)
};

bool init(const std::string& gamesRoot, const std::string& gameId,
          const std::string& deviceName, uint16_t webPort = 8080);
void shutdown();

bool reloadGame();
bool switchGame(const std::string& gameId);
std::vector<GameInfo> listGames();

void setInputState(const InputState& in);
// Kennung (bleibt ueber Neustarts gleich) und Name des Controllers auf Platz n (0..RAW_PADS-1)
void setPadInfo(int n, const char* id, const char* name);
//! Seitenverhaeltnis der Anzeigeflaeche; das Rennbild wird dann so breit gezeichnet.
void setScreenAspect(float aspect);
//! Vor init(): Die App hat ein eigenes Menue, das Spiel darf es per game.app_menu() oeffnen.
void enableHostMenu();
bool takeHostMenu();
//! Vor init(): Die App kann waehlen, wo der Ton herauskommt. Das Spiel bekommt dann game.audio_out().
void enableAudioOut();
//! Vor init(): Die App richtet ihren Bildtakt nach frameCap(). Das Spiel bekommt dann game.frame_cap().
void enableFrameCap();
int  frameCap();                    // Bilder je Sekunde, hoechstens; 0 = keine Grenze
//! Je Bild: available = Bits (1 << Ziel) der angeschlossenen Ziele, actual = Ziel, das gerade spielt. Zurueck: der Wunsch
//! des Spiels. Ziele: 0 automatisch, 1 Fernseher, 2 Kopfhoerer, 3 Geraet (AudioOut.java).
int syncAudioOut(int available, int actual);
void setImuState(bool available, float steer, float pitchBack, bool tapEdge);
void recenterImu();
void injectRemoteInput(int x, int y, const std::string& btn, int durationMs);

//! Zeitschritt des naechsten Bildes in Sekunden, wenn die App den Bildtakt vorgibt; 0 = seit dem letzten Bild messen.
void setFrameStep(double sec);
//! Braucht die App das Bild im Speicher (rgb565), auch wenn die Grafikeinheit es gezeichnet hat? Kostet Wartezeit, ab Werk ja.
void setNeedPicture(bool on);
FrameOutput tickAndRender();
int takePacketCount();              // Netzpakete seit der letzten Abfrage
//! Die App liegt im Hintergrund: Darf sie das Spiel anhalten? Das entscheidet on_background() im Spiel (true = ja).
//! Spiele ohne diese Funktion laufen weiter. Nur vom Zeichenthread rufen.
bool mayRest();

std::string getHudText();
std::string getLastError();
float       getFps();
bool        getScreenshotBmp(std::vector<uint8_t>& outBmp);

} // namespace LelaHostEngine
