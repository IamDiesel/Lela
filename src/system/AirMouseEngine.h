#pragma once
#include <Arduino.h>

// ==============================================================================
// AirMouseEngine - Kalibrierte 3D-Lagesensor-Steuerung (BMI270 auf Tab5)
// ==============================================================================
// Umfasst:
//   1) 3-Schritt-Kalibrierungsassistent (Nullpunkt/Rauschboden, Yaw-Vorzeichen,
//      3D-Pitch-Vektor) mit Motion-Variance-Gate und NVS-Speicherung
//   2) Kontinuierliche Online-ZUPT-Driftkompensation (Zero-Velocity Update)
//   3) Schwerkraft-ausgerichtete 3D-Weltprojektion (lageunabhaengiges Schwenken)
//   4) Adaptiver 1-Euro-Filter + Klick-Blanking + Praezisions-/Flick-Kurve
// ==============================================================================

enum class AirCalibStage : uint8_t {
    Idle = 0,
    StillBias,      // Schritt 1/3: ~1,2s ruhig halten -> 3-Achs-Gyro-Bias + Rauschboden
    PanRight,       // Schritt 2/3: ~15 Grad nach rechts schwenken -> exaktes Yaw-Vorzeichen
    TiltUp,         // Schritt 3/3: ~12 Grad nach oben kippen -> exakter 3D-Pitch-Vektor
    Done,
};

enum class AirTapMode : uint8_t {
    Off = 0,
    DoubleTap = 1,
    SingleTap = 2,
};

enum class AirTapEvent : uint8_t {
    None = 0,
    LeftClick = 1,
};

enum class AirHorizMode : uint8_t {
    Yaw = 0,
    Roll = 1,
};

enum class AirTapStrength : uint8_t {
    Light = 0,
    Medium = 1,
    Strong = 2,
};

struct AirTapDiag {
    float    peakSh     = 0.0f;
    float    preWMed    = 0.0f;
    float    postWMax   = 0.0f;
    float    minPreA    = 1.0f;
    float    gdCross    = 1.0f;
    float    axisDot    = 1.0f;
    float    hpN[3]     = { 1.0f, 0.0f, 0.0f };
    bool     passed     = false;
    char     reason[16] = "none";
    uint32_t tsMs       = 0;
    uint32_t seq        = 0;
};

struct AirMouseOut {
    int         dx;        // ganzzahliges Maus-Delta X zum Senden
    int         dy;        // ganzzahliges Maus-Delta Y zum Senden
    float       normX;     // [-1..1] gefilterte Live-Anzeige X fuer Fadenkreuz
    float       normY;     // [-1..1] gefilterte Live-Anzeige Y fuer Fadenkreuz
    AirTapEvent tapEvent;  // Back-Tap Klick-Ereignis (falls aktiviert)
};

class AirMouseEngine {
public:
    void loadFromNvs();
    void saveToNvs();

    // Einstellungen
    uint8_t        getSensLevel() const { return m_sensLevel; }
    void           setSensLevel(uint8_t lvl);
    bool           getInvertY() const { return m_invertY; }
    void           setInvertY(bool inv);
    bool           getFreeMode() const { return m_freeMode; }
    void           setFreeMode(bool free);
    AirTapMode     getTapMode() const { return m_tapMode; }
    void           setTapMode(AirTapMode mode);
    AirHorizMode   getHorizMode() const { return m_horizMode; }
    void           setHorizMode(AirHorizMode mode);
    AirTapStrength getTapStrength() const { return m_tapStrength; }
    void           setTapStrength(AirTapStrength s);
    bool           isCalibrated() const { return m_calibrated; }
    float          getNoiseFloor() const { return m_noiseFloor; }

    // Gefuehrter Kalibrierungs-Assistent
    void          startCalibration();
    void          cancelCalibration();
    void          finishBiasOnly();
    AirCalibStage calibStage() const { return m_calStage; }
    uint8_t       calibProgressPct() const { return m_calProgress; }
    bool          calibWasDisturbed() const { return m_disturbed; }

    // 3-Klopf-Kalibrierung ("Klopfen einlernen") & USB-Diagnose
    void          startTapCalibration();
    void          cancelTapCalibration();
    void          resetTapCalibration();
    bool          isTapCalibrating() const { return m_tapCalActive; }
    uint8_t       tapCalibCount() const { return m_tapCalCount; }
    bool          consumeTapCalibDone();
    bool          isTapCalibrated() const { return m_tapCalibrated; }
    float         getTapCalMedian() const { return m_tapCalMed; }
    float         getTapCalThresh() const { return m_tapCalThresh; }
    float         getTapEffectiveThresh() const;
    void          getTapAxis(float out[3]) const;
    void          applyTapCalibration(float med, float thresh, float ax, float ay, float az);
    AirTapDiag    getLastTapDiag() const { return m_lastTapDiag; }

    // Lebenszyklus waehrend Steuerung / Klick-Daempfung
    void beginHold();
    void endHold();
    void freezeCursorMs(uint32_t ms);
    bool isFrozen(uint32_t nowUs);

    // Alle ~10 ms aufrufen, solange die Air-Mouse-Ansicht geoeffnet ist
    AirMouseOut update(float gx, float gy, float gz,
                       float ax, float ay, float az,
                       bool holding, uint32_t nowUs);

private:
    struct OneEuro1D {
        bool  init = false;
        float xPrev = 0.0f;
        float dxPrev = 0.0f;

        void  reset() { init = false; xPrev = 0.0f; dxPrev = 0.0f; }
        float filter(float x, float dt, float minCutoff, float beta, float dCutoff);
    };

    // Persistierte Parameter
    uint8_t        m_sensLevel      = 1;       // 0=Langsam, 1=Mittel, 2=Schnell
    bool           m_invertY        = false;
    bool           m_freeMode       = true;    // true=Freihand, false=Nur bei Halten
    AirTapMode     m_tapMode        = AirTapMode::Off;
    AirHorizMode   m_horizMode      = AirHorizMode::Yaw;
    AirTapStrength m_tapStrength    = AirTapStrength::Medium;
    bool           m_calibrated     = false;
    bool           m_rollCalibrated = false;
    float          m_bias[3]        = { 0.0f, 0.0f, 0.0f };
    float          m_noiseFloor     = 0.6f;    // deg/s RMS
    float          m_yawSign        = -1.0f;
    float          m_pitchAxis[3]   = { 1.0f, 0.0f, 0.0f };
    float          m_rollAxis[3]    = { 0.0f, 1.0f, 0.0f };
    bool           m_tapCalibrated  = false;
    float          m_tapCalMed      = 0.0f;
    float          m_tapCalThresh   = 0.48f;
    float          m_tapAxis[3]     = { 1.0f, 0.0f, 0.0f };

    // Laufzeit-Zustand
    struct TapSample {
        float am;
        float wm;
        float sh;
        float hp[3];
        float grav[3];
    };
    static constexpr uint8_t TAP_RING_LEN = 36;

    bool           m_gravInit       = false;
    float          m_grav[3]        = { 0.0f, 0.0f, 1.0f };
    TapSample      m_tapRing[TAP_RING_LEN] = {};
    uint8_t        m_tapRingHead    = 0;
    uint8_t        m_tapRingCount   = 0;
    bool           m_tapCandActive  = false;
    uint8_t        m_tapCandAge     = 0;
    float          m_tapCandSh      = 0.0f;
    float          m_tapCandHp[3]   = { 0.0f, 0.0f, 0.0f };
    bool           m_tapLpInit      = false;
    float          m_tapLp[3]       = { 0.0f, 0.0f, 1.0f };
    bool           m_hasLastTap     = false;
    uint32_t       m_lastTapUs      = 0;
    bool           m_hasPendingTap  = false;
    uint32_t       m_pendingTapUs   = 0;
    bool           m_tapCalActive   = false;
    bool           m_tapCalDone     = false;
    uint8_t        m_tapCalCount    = 0;
    float          m_tapCalPeaks[3] = { 0.0f, 0.0f, 0.0f };
    float          m_tapCalAxes[3][3] = {{0}};
    AirTapDiag     m_lastTapDiag    = {};
    struct SentDelta { int16_t dx; int16_t dy; };
    static constexpr uint8_t SENT_HIST_LEN = 8;
    SentDelta      m_sentHist[SENT_HIST_LEN] = {};
    uint8_t        m_sentHistHead   = 0;
    int            m_tapPreDx       = 0;
    int            m_tapPreDy       = 0;
    bool           m_tapPreFreeze   = false;
    bool           m_zuptAccInit    = false;
    float          m_zuptPrevAcc[3] = { 0.0f, 0.0f, 1.0f };
    uint32_t       m_lastUs         = 0;
    bool           m_holdBlankActive= false;
    uint32_t       m_holdStartUs    = 0;
    bool           m_freezeActive   = false;
    uint32_t       m_freezeUntilUs  = 0;
    float          m_remX           = 0.0f;
    float          m_remY           = 0.0f;
    float          m_zuptStillMs    = 0.0f;
    OneEuro1D      m_euroX;
    OneEuro1D      m_euroY;

    // Kalibrierungs-Zustand
    AirCalibStage m_calStage   = AirCalibStage::Idle;
    uint8_t  m_calProgress     = 0;
    bool     m_disturbed       = false;
    uint16_t m_stillN          = 0;
    float    m_stillMs         = 0.0f;
    float    m_sumG[3]         = {0};
    float    m_sumSqG[3]       = {0};
    float    m_minG[3]         = {0};
    float    m_maxG[3]         = {0};
    float    m_minA[3]         = {0};
    float    m_maxA[3]         = {0};
    float    m_yawAccum        = 0.0f;
    float    m_rollAccum[3]    = {0};
    float    m_pitchAccum[3]   = {0};

    void resetStillGate();
};
