#pragma once
#include "HAWidgetBase.h"

class HAPowerFlowWidget : public HAWidget {
public:
    enum Slot : uint8_t {
        SlotSolar = 0,
        SlotGrid,
        SlotBattery,
        SlotHome,
        SlotConsumer1,
        SlotConsumer2,
        SlotCount
    };

    HAPowerFlowWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                      int x, int y, int w, int h,
                      const char* name, const char* mdi_icon,
                      const char* c_on, const char* c_off);
    ~HAPowerFlowWidget() override = default;

    void updateState(String state) override;
    void refreshFromCache() override;
    void onClick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;
    void setExtraEntities(const std::vector<String>& ents) override;

protected:
    uint32_t sourceVersion() override;

private:
    struct NodeUI {
        lv_obj_t* box = nullptr;
        lv_obj_t* titleLbl = nullptr;
        lv_obj_t* valLbl = nullptr;
    };

    struct LinkUI {
        lv_obj_t* line = nullptr;
        lv_obj_t* arrow = nullptr;
        lv_point_t pts[2] = {{0, 0}, {0, 0}};
        lv_point_t arrowPts[3] = {{0, 0}, {0, 0}, {0, 0}};
    };

    enum LinkIndex : uint8_t {
        LinkSolarHome = 0,
        LinkGridHome,
        LinkBatteryHome,
        LinkHomeC1,
        LinkHomeC2,
        LinkCount
    };

    NodeUI nodes[SlotCount];
    LinkUI links[LinkCount];

    String slotEntity(Slot s) const;
    bool hasConsumers() const;
    static float readPowerWatts(const String& eid, bool& valid);
    static String formatWatts(float watts);

    void destroyVisuals();
    void buildUI();
    void layoutVisuals();
    void updateValues();
    void setLinkGeometry(LinkIndex idx, int x1, int y1, int x2, int y2);
    void updateLinkStyle(LinkIndex idx, bool active, bool forward, uint32_t colorRgb, float watts);
};
