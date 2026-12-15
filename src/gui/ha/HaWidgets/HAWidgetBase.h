#pragma once
#include <Arduino.h>
#include <time.h>
#include <vector>
#include "LVGL_Driver.h"
#include "HaConfigLogic.h" // HACondition, HAWidgetDef
#include "HaWidgetKind.h"
#include "HaTheme.h"

String formatEntityName(String entity_id, String name);
String getSafeIcon(String mdi);
String getIconForEntity(String entity_id, String mdi_icon);

enum class WidgetSizeClass : uint8_t {
    Compact = 0, // ~ 160x105
    Wide,        // >= 260 px breit, niedrige Hoehe
    Large        // >= 260 px breit UND >= 170 px hoch
};

class HAWidget {
protected:
    int tab_index;
    String type;
    HaWidgetKind kind;
    String entity_id;
    String widget_name;
    String mdi_icon;
    String color_on;
    String color_off;

    int icon_align;
    int text_align;
    int state_align;

    int icon_margin;
    int text_margin;
    int state_margin;

    bool snap_to_grid;
    bool color_adapt = true;

    bool show_chart = false;
    int chart_w_pct = 60;
    int chart_h_pct = 40;
    int chart_x_ofs = 10;
    int chart_y_ofs = 10;
    String chart_min = "";
    String chart_max = "";

    String tap_domain = "";
    String tap_service = "";
    String tap_target = "";

    String baked_options = "";
    float baked_min = 0.0f;
    float baked_max = 100.0f;
    float baked_step = 1.0f;

    // Neue Widget-Optionen
    uint8_t sensor_look = 0;
    String  pin_code = "";
    String  markdown_text = "";
    std::vector<String> extra_entities;
    int     history_hours = 24;

    // Sichtbarkeitsbedingungen
    String conditions_type = "AND";
    std::vector<HACondition> conditions;

    bool in_folder = false;
    bool marked_deleted = false;

    lv_obj_t* icon_disc = nullptr;
    lv_obj_t* icon_label = nullptr;
    lv_obj_t* name_label = nullptr;
    lv_obj_t* sub_label = nullptr;
    lv_obj_t* left_stripe = nullptr;
    String current_state;

    bool icon_disc_toggle = false;

    static void widget_event_cb(lv_event_t * e);
    static void icon_disc_event_cb(lv_event_t * e);

    bool applyOwnVisibility();

    // --- Gemeinsame Helfer fuer alle Widget-Typen ---
    static uint32_t parseColor(const String& hex, uint32_t fallback);
    uint32_t colorOnOr(uint32_t fallback) const  { return effectiveColor(color_on, fallback); }
    uint32_t colorOffOr(uint32_t fallback) const { return effectiveColor(color_off, fallback); }
    uint32_t effectiveColor(const String& hex, uint32_t fallback) const;

    // 3-Ebenen-Farbhelfer: individuelle Nutzerfarbe > aktive Standardpalette
    uint32_t roleColorOnOr(HaColorRole role) const;
    uint32_t roleColorOffOr(HaColorRole role = HaColorRole::Neutral) const;
    bool hasCustomColorOn() const { return parseColor(color_on, 0xFFFFFFFFu) != 0xFFFFFFFFu; }
    bool hasCustomColorOff() const { return parseColor(color_off, 0xFFFFFFFFu) != 0xFFFFFFFFu; }

    // Modernes Karten-Styling (Card-Bg, Border, Streifen, Icon-Disc, Unavailable)
    void applyCardStyle(bool active, uint32_t accentRgb, bool unavailable = false);
    void setIconVisible(bool visible);
    void setSubText(const String& txt, uint32_t colHex = 0xFFFFFFFFu);
    void enableIconDiscToggle(bool enable);
    WidgetSizeClass sizeClass() const;
    static bool isStateUnavailable(const String& s);

    bool runTapAction();
    std::vector<String> optionsOrBaked();

    uint32_t hold_remote_until = 0;
    bool     refresh_after_hold = false;
    void holdRemoteUpdates(uint32_t ms = 2500);
    bool remoteUpdatesHeld() const;

    bool   pending_feedback = false;
    String pending_from_state;
    void beginPendingFeedback(uint32_t timeoutMs);
    bool pendingFeedbackBlocks(const String& state);

public:
    lv_obj_t* container;
    static bool editModeActive;

    static void (*onEditRequested)(HAWidget*);
    static void (*onDeleteRequested)(HAWidget*);
    static void (*onLightControlRequested)(HAWidget* w);
    static void (*onMediaControlRequested)(HAWidget* w);
    static void (*onVacuumControlRequested)(HAWidget* w);

    static std::vector<HAWidget*> all_active_widgets;
    static void checkAllConditions();
    virtual void checkConditions();

    static bool evaluateConditions(const String& type, const std::vector<HACondition>& conds);
    static bool parseNumber(const String& s, float& out);

    bool refreshAfterHoldDue();

    void setInFolder(bool v) { in_folder = v; }
    bool isInFolder() const { return in_folder; }
    virtual void setEntityId(const String& id) { entity_id = id; refreshFromCache(); }

    void markDeleted();
    bool isMarkedDeleted() const { return marked_deleted; }

    virtual void onEditModeChanged(bool editMode) { (void)editMode; }
    static void applyEditModeScrollChain();

    static void* operator new(size_t size);
    static void  operator delete(void* p);

    HAWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi, const char* c_on, const char* c_off);
    virtual ~HAWidget();

    virtual void setAlignments(int i_align, int t_align, int s_align, int i_margin, int t_margin, int s_margin);
    void setName(String n);
    void setMdiIcon(String mdi);
    void setColors(String on, String off);
    void setColorAdapt(bool adapt);
    bool getColorAdapt() const { return color_adapt; }
    virtual void setSize(int w, int h);
    void setPosition(int x, int y, bool snap);
    void setSnapToGrid(bool snap);

    void setTapAction(String domain, String service, String target);
    String getTapDomain();
    String getTapService();
    String getTapTarget();

    void setBakedOptions(String opts) { baked_options = opts; }
    String getBakedOptions() { return baked_options; }
    void setBakedLimits(float mn, float mx, float stp) { baked_min = mn; baked_max = mx; baked_step = stp; }
    float getBakedMin() { return baked_min; }
    float getBakedMax() { return baked_max; }
    float getBakedStep() { return baked_step; }

    virtual void setSensorLook(uint8_t look) { sensor_look = look; }
    uint8_t getSensorLook() const { return sensor_look; }
    void setPinCode(const String& pin) { pin_code = pin; }
    String getPinCode() const { return pin_code; }
    virtual void setMarkdownText(const String& txt) { markdown_text = txt; }
    String getMarkdownText() const { return markdown_text; }
    virtual void setExtraEntities(const std::vector<String>& ents) { extra_entities = ents; }
    const std::vector<String>& getExtraEntities() const { return extra_entities; }
    virtual void setHistoryHours(int h) { history_hours = h; }
    int getHistoryHours() const { return history_hours; }

    void setConditions(String type, std::vector<HACondition> conds) { conditions_type = type; conditions = conds; }
    String getConditionsType() { return conditions_type; }
    const std::vector<HACondition>& getConditions() const { return conditions; }

    virtual void setChartConfig(bool show, int w_p, int h_p, int x_ofs, int y_ofs, String c_min, String c_max);

    String getEntityId();
    String getType();
    HaWidgetKind getKind() const { return kind; }
    String getName();
    String getMdiIcon();
    String getColorOn();
    String getColorOff();
    int getX();
    int getY();
    int getW();
    int getH();
    int getTabIndex();

    int getIconAlign();
    int getTextAlign();
    int getStateAlign();
    int getIconMargin();
    int getTextMargin();
    int getStateMargin();
    bool getSnapToGrid();

    virtual bool getShowChart();
    virtual int getChartWPct();
    virtual int getChartHPct();
    virtual int getChartXOfs();
    virtual int getChartYOfs();
    virtual String getChartMin();
    virtual String getChartMax();
    virtual String getMediaContentType();
    virtual String getMediaContentId();

    lv_obj_t* getContainer() { return container; }

    virtual void updateState(String state);
    virtual void onClick() = 0;
    virtual void onIconClick() { onClick(); }

    virtual void refreshFromCache();
    virtual void tick() {}
    virtual bool needsRefresh();

protected:
    virtual uint32_t sourceVersion();

private:
    uint32_t seen_source_version = 0;
};

class HALightWidget : public HAWidget {
private:
    lv_obj_t* bri_bar = nullptr;
    lv_obj_t* bri_badge = nullptr;
    void relayoutLight();
public:
    HALightWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off);
    void updateState(String state) override;
    void onClick() override;
    void onIconClick() override;
    void setSize(int w, int h) override;
};

class HAActionWidget : public HAWidget {
public:
    HAActionWidget(lv_obj_t* parent, int tab_idx, String type, String entity, int x, int y, int w, int h, const char* name, const char* mdi_icon, const char* c_on, const char* c_off);
    void updateState(String state) override;
    void onClick() override;
};
