#include "HaDialogEnergy.h"
#include "HAEnergyWidget.h"
#include "HAWidgetBase.h"
#include "ViewHomeAssistant.h"
#include "HaQueryService.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "UiSound.h"
#include "UIHelper.h"
#include "I18n.h"
#include <math.h>
#include <time.h>

namespace {

constexpr int PERIOD_BTN_COUNT = 4;
constexpr int CARD_COUNT       = 6; // Solar, Netzbezug, Einspeisung, Haus, Autarkie, Akku

struct SummaryCard {
    lv_obj_t* box = nullptr;
    lv_obj_t* titleLbl = nullptr;
    lv_obj_t* valLbl = nullptr;
    lv_obj_t* subLbl = nullptr;
};

lv_obj_t* s_overlay    = nullptr;
lv_obj_t* s_panel      = nullptr;
lv_obj_t* s_badge      = nullptr;
lv_obj_t* s_periodBtns[PERIOD_BTN_COUNT] = {nullptr, nullptr, nullptr, nullptr};
SummaryCard s_cards[CARD_COUNT];
lv_obj_t* s_chart      = nullptr;
lv_obj_t* s_statusLbl  = nullptr;

lv_chart_series_t* s_serSolar  = nullptr;
lv_chart_series_t* s_serHome   = nullptr;
lv_chart_series_t* s_serGridIn = nullptr;

std::vector<String> s_manualExtras;
HaEnergySources     s_sources;
HaEnergyStatsResult s_stats;
HaEnergyPeriod      s_period     = HaEnergyPeriod::Today;
float               s_chartScale = 100.0f;
int                 s_xMajorCnt  = 5;
uint32_t            s_reqId      = 0;
bool                s_prefsReady = false;

const char* periodLabel(HaEnergyPeriod p) {
    switch (p) {
        case HaEnergyPeriod::Today: return tr(StrId::HaEnergyToday);
        case HaEnergyPeriod::Week:  return tr(StrId::HaEnergyWeek);
        case HaEnergyPeriod::Month: return tr(StrId::HaEnergyMonth);
        case HaEnergyPeriod::Year:  return tr(StrId::HaEnergyYear);
    }
    return "";
}

void updateHeaderBadge() {
    if (!s_badge || !lv_obj_is_valid(s_badge)) return;
    lv_label_set_text(s_badge, periodLabel(s_period));
}

void updatePeriodButtons() {
    const uint32_t accent = HaTheme::roleColor(HaColorRole::Ok);
    for (int i = 0; i < PERIOD_BTN_COUNT; i++) {
        if (s_periodBtns[i] && lv_obj_is_valid(s_periodBtns[i])) {
            UIHelper::stylePillButton(s_periodBtns[i], accent, (int)s_period == i);
        }
    }
}

void layoutSummaryCards() {
    if (!s_panel || !lv_obj_is_valid(s_panel)) return;
    const bool showBat = s_sources.hasBattery() || s_stats.totalBatIn > 0.001f || s_stats.totalBatOut > 0.001f;
    const int visibleCnt = showBat ? 6 : 5;
    const int gap = 10;
    const int totalW = 920;
    const int cw = (totalW - (visibleCnt - 1) * gap) / visibleCnt;
    const int startX = 20;

    for (int i = 0; i < CARD_COUNT; i++) {
        SummaryCard& c = s_cards[i];
        if (!c.box || !lv_obj_is_valid(c.box)) continue;
        if (i >= visibleCnt) {
            lv_obj_add_flag(c.box, LV_OBJ_FLAG_HIDDEN);
            continue;
        }
        lv_obj_clear_flag(c.box, LV_OBJ_FLAG_HIDDEN);
        lv_obj_set_size(c.box, cw, 82);
        lv_obj_set_pos(c.box, startX + i * (cw + gap), 112);
        lv_obj_set_width(c.titleLbl, cw - 16);
        lv_obj_set_width(c.valLbl, cw - 16);
        lv_obj_set_width(c.subLbl, cw - 16);
    }
}

void updateSummaryCards() {
    layoutSummaryCards();

    const bool has = s_stats.hasData;
    auto setVal = [&](int idx, const String& txt, const String& sub = "") {
        if (!s_cards[idx].valLbl) return;
        lv_label_set_text(s_cards[idx].valLbl, txt.c_str());
        if (sub.length() > 0) {
            lv_label_set_text(s_cards[idx].subLbl, sub.c_str());
            lv_obj_clear_flag(s_cards[idx].subLbl, LV_OBJ_FLAG_HIDDEN);
        } else {
            lv_obj_add_flag(s_cards[idx].subLbl, LV_OBJ_FLAG_HIDDEN);
        }
    };

    setVal(0, has ? HAEnergyWidget::formatKwh(s_stats.totalSolar)   : "--");
    setVal(1, has ? HAEnergyWidget::formatKwh(s_stats.totalGridIn)  : "--");
    setVal(2, has ? HAEnergyWidget::formatKwh(s_stats.totalGridOut) : "--");
    setVal(3, has ? HAEnergyWidget::formatKwh(s_stats.totalHome)    : "--");

    if (s_stats.hasAutarky) {
        char buf[16];
        snprintf(buf, sizeof(buf), "%d%%", (int)lroundf(s_stats.autarkyPct));
        setVal(4, buf);
    } else {
        setVal(4, "--%");
    }

    if (has && (s_sources.hasBattery() || s_stats.totalBatIn > 0.001f || s_stats.totalBatOut > 0.001f)) {
        const String sub = String("+") + HAEnergyWidget::formatKwh(s_stats.totalBatIn);
        setVal(5, HAEnergyWidget::formatKwh(s_stats.totalBatOut), sub);
    } else {
        setVal(5, "--");
    }
}

void redrawChart() {
    if (!s_chart || !lv_obj_is_valid(s_chart) || !s_serSolar || !s_serHome || !s_serGridIn) return;

    const size_t n = (s_stats.slotCount > 0) ? s_stats.slotCount : 24;
    lv_chart_set_point_count(s_chart, (uint16_t)n);

    switch (s_period) {
        case HaEnergyPeriod::Today: s_xMajorCnt = 5; break;
        case HaEnergyPeriod::Week:  s_xMajorCnt = 7; break;
        case HaEnergyPeriod::Month: s_xMajorCnt = 5; break;
        case HaEnergyPeriod::Year:  s_xMajorCnt = 12; break;
    }
    lv_chart_set_axis_tick(s_chart, LV_CHART_AXIS_PRIMARY_X, 6, 0, s_xMajorCnt, 1, true, 26);

    float maxVal = 0.0f;
    for (size_t i = 0; i < n; i++) {
        if (i < s_stats.solarBars.size()  && s_stats.solarBars[i]  > maxVal) maxVal = s_stats.solarBars[i];
        if (i < s_stats.homeBars.size()   && s_stats.homeBars[i]   > maxVal) maxVal = s_stats.homeBars[i];
        if (i < s_stats.gridInBars.size() && s_stats.gridInBars[i] > maxVal) maxVal = s_stats.gridInBars[i];
    }
    if (maxVal < 0.1f) maxVal = 1.0f;
    maxVal *= 1.15f;

    s_chartScale = 100.0f;
    while (maxVal * s_chartScale > 30000.0f && s_chartScale > 0.01f) {
        s_chartScale /= 10.0f;
    }

    lv_chart_set_range(s_chart, LV_CHART_AXIS_PRIMARY_Y, 0, (lv_coord_t)lroundf(maxVal * s_chartScale));

    lv_coord_t* ysSol  = lv_chart_get_y_array(s_chart, s_serSolar);
    lv_coord_t* ysHome = lv_chart_get_y_array(s_chart, s_serHome);
    lv_coord_t* ysGrid = lv_chart_get_y_array(s_chart, s_serGridIn);

    for (size_t i = 0; i < n; i++) {
        ysSol[i]  = (i < s_stats.solarBars.size())  ? (lv_coord_t)lroundf(s_stats.solarBars[i]  * s_chartScale) : 0;
        ysHome[i] = (i < s_stats.homeBars.size())   ? (lv_coord_t)lroundf(s_stats.homeBars[i]   * s_chartScale) : 0;
        ysGrid[i] = (i < s_stats.gridInBars.size()) ? (lv_coord_t)lroundf(s_stats.gridInBars[i] * s_chartScale) : 0;
    }
    lv_chart_refresh(s_chart);
}

void fetchStatsForPeriod();

void fetchPrefsThenStats() {
    if (s_reqId != 0) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }

    if (!HaWebsocketLogic_IsConnected()) {
        if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Disconnected));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    if (s_statusLbl) {
        lv_label_set_text(s_statusLbl, tr(StrId::LoadingDots));
        lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
    }

    s_reqId = HaQueryService::FetchEnergyPrefs([](bool ok, const String& payload) {
        s_reqId = 0;
        if (!s_overlay || !lv_obj_is_valid(s_overlay)) return;

        s_sources = HaEnergySources{};
        if (ok) {
            HAEnergyWidget::parseEnergyPrefsPayload(payload, s_manualExtras, s_sources);
        } else {
            HAEnergyWidget::applyManualOverrides(s_manualExtras, s_sources);
        }

        if (!s_sources.empty()) {
            s_prefsReady = true;
            fetchStatsForPeriod();
        } else if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
    });

    if (s_reqId == 0 && s_statusLbl) {
        lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
        lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
    }
}

void fetchStatsForPeriod() {
    if (s_reqId != 0) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }
    if (!s_overlay || !lv_obj_is_valid(s_overlay)) return;

    if (!s_prefsReady) {
        fetchPrefsThenStats();
        return;
    }

    const std::vector<String> statIds = s_sources.allStatIds();
    if (statIds.empty()) {
        if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    time_t startTs = 0, endTs = 0;
    String startIso, endIso, haPeriod;
    size_t slotCount = 0;
    if (!HAEnergyWidget::buildTimeRange(s_period, startTs, endTs, startIso, endIso, haPeriod, slotCount)) {
        if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
        return;
    }

    if (s_statusLbl) {
        lv_label_set_text(s_statusLbl, tr(StrId::LoadingDots));
        lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
    }

    const HaEnergyPeriod reqPeriod = s_period;
    const HaEnergySources srcCopy  = s_sources;

    s_reqId = HaQueryService::FetchStatistics(statIds, startIso, endIso, haPeriod,
                                              [reqPeriod, srcCopy, startTs, slotCount](bool ok, const String& payload) {
        s_reqId = 0;
        if (!s_overlay || !lv_obj_is_valid(s_overlay)) return;

        if (!ok) {
            if (s_statusLbl) {
                lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
                lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
            }
            return;
        }

        HaEnergyStatsResult res;
        if (HAEnergyWidget::parseStatisticsPayload(payload, srcCopy, reqPeriod, startTs, slotCount, res)) {
            s_stats = std::move(res);
            if (s_statusLbl) {
                if (s_stats.hasData) {
                    lv_obj_add_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
                } else {
                    lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
                    lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
                }
            }
            updateSummaryCards();
            redrawChart();
        } else if (s_statusLbl) {
            lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
            lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
        }
    });

    if (s_reqId == 0 && s_statusLbl) {
        lv_label_set_text(s_statusLbl, tr(StrId::Unavailable));
        lv_obj_clear_flag(s_statusLbl, LV_OBJ_FLAG_HIDDEN);
    }
}

void chart_draw_cb(lv_event_t* e) {
    lv_obj_draw_part_dsc_t* dsc = lv_event_get_draw_part_dsc(e);
    if (!dsc) return;

    if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_X && dsc->text) {
        const size_t n = (s_stats.slotCount > 0) ? s_stats.slotCount : 24;
        const int idx = (s_xMajorCnt > 1) ? (int)((dsc->value * (int)(n - 1)) / (s_xMajorCnt - 1)) : 0;

        if (s_period == HaEnergyPeriod::Today) {
            snprintf(dsc->text, dsc->text_length, "%02d:00", idx);
        } else if (s_period == HaEnergyPeriod::Week) {
            const time_t t = (s_stats.startTs > 1700000000) ? (s_stats.startTs + (time_t)idx * 86400 + 3600) : 0;
            if (t > 0) {
                struct tm tmI;
                localtime_r(&t, &tmI);
                snprintf(dsc->text, dsc->text_length, "%02d.%02d.", tmI.tm_mday, tmI.tm_mon + 1);
            } else {
                snprintf(dsc->text, dsc->text_length, "D%d", idx + 1);
            }
        } else if (s_period == HaEnergyPeriod::Month) {
            snprintf(dsc->text, dsc->text_length, "%02d", idx + 1);
        } else {
            snprintf(dsc->text, dsc->text_length, "%02d", idx + 1);
        }
    } else if (dsc->part == LV_PART_TICKS && dsc->id == LV_CHART_AXIS_PRIMARY_Y && dsc->text) {
        const float v = (float)dsc->value / s_chartScale;
        if (v >= 10.0f) snprintf(dsc->text, dsc->text_length, "%.0f", v);
        else            snprintf(dsc->text, dsc->text_length, "%.1f", v);
    }
}

void period_btn_cb(lv_event_t* e) {
    const HaEnergyPeriod next = (HaEnergyPeriod)(int)(intptr_t)lv_event_get_user_data(e);
    if (next == s_period) return;
    s_period = next;
    updatePeriodButtons();
    updateHeaderBadge();
    fetchStatsForPeriod();
}

void close_btn_cb(lv_event_t*) {
    if (s_overlay && lv_obj_is_valid(s_overlay)) {
        lv_obj_del_async(s_overlay);
    }
}

void overlay_deleted_cb(lv_event_t*) {
    if (s_reqId != 0) {
        HaQueryService::Cancel(s_reqId);
        s_reqId = 0;
    }
    s_overlay   = nullptr;
    s_panel     = nullptr;
    s_badge     = nullptr;
    s_chart     = nullptr;
    s_statusLbl = nullptr;
    s_serSolar  = nullptr;
    s_serHome   = nullptr;
    s_serGridIn = nullptr;
    for (int i = 0; i < PERIOD_BTN_COUNT; i++) s_periodBtns[i] = nullptr;
    for (int i = 0; i < CARD_COUNT; i++)       s_cards[i] = SummaryCard{};
    s_manualExtras.clear();
    s_sources = HaEnergySources{};
    s_stats   = HaEnergyStatsResult{};
    s_prefsReady = false;
}

void addLegendItem(lv_obj_t* parent, int x, int y, uint32_t colRgb, const char* text) {
    lv_obj_t* dot = lv_obj_create(parent);
    lv_obj_set_size(dot, 10, 10);
    lv_obj_set_style_radius(dot, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(dot, 0, 0);
    lv_obj_set_style_bg_color(dot, lv_color_hex(colRgb), 0);
    lv_obj_align(dot, LV_ALIGN_TOP_LEFT, x, y + 4);
    lv_obj_clear_flag(dot, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t* lbl = lv_label_create(parent);
    lv_label_set_text(lbl, text);
    lv_obj_set_style_text_font(lbl, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lbl, UiTheme::c().muted, 0);
    lv_obj_align(lbl, LV_ALIGN_TOP_LEFT, x + 16, y);
}

} // namespace

void HaDialogEnergy::show(HAWidget* w) {
    if (!w || (s_overlay && lv_obj_is_valid(s_overlay))) return;

    s_period     = HaEnergyPeriod::Today;
    s_manualExtras = w->getExtraEntities();
    s_sources    = HaEnergySources{};
    s_stats      = HaEnergyStatsResult{};
    s_prefsReady = false;

    if (w->getKind() == HaWidgetKind::Energy) {
        const HaEnergySources& wSrc = static_cast<HAEnergyWidget*>(w)->resolvedSources();
        if (!wSrc.empty()) {
            s_sources = wSrc;
            s_prefsReady = true;
        }
    }

    s_overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 190, &s_overlay, true, true);
    lv_obj_add_event_cb(s_overlay, overlay_deleted_cb, LV_EVENT_DELETE, nullptr);

    s_panel = lv_obj_create(s_overlay);
    lv_obj_set_size(s_panel, 960, 580);
    lv_obj_center(s_panel);
    lv_obj_set_style_pad_all(s_panel, 0, 0);
    lv_obj_clear_flag(s_panel, LV_OBJ_FLAG_SCROLLABLE);
    UIHelper::themePanel(s_panel);

    String title = w->getName();
    if (title.length() == 0) title = "Energy";
    UIHelper::createDialogHeader(s_panel, title.c_str(), periodLabel(s_period), close_btn_cb, nullptr, &s_badge);

    const StrId pStrs[PERIOD_BTN_COUNT] = {
        StrId::HaEnergyToday,
        StrId::HaEnergyWeek,
        StrId::HaEnergyMonth,
        StrId::HaEnergyYear
    };
    for (int i = 0; i < PERIOD_BTN_COUNT; i++) {
        lv_obj_t* btn = lv_btn_create(s_panel);
        lv_obj_set_size(btn, 118, 36);
        lv_obj_align(btn, LV_ALIGN_TOP_LEFT, 20 + i * 128, 62);
        lv_obj_add_event_cb(btn, period_btn_cb, LV_EVENT_CLICKED, (void*)(intptr_t)i);
        UiSound_AttachClick(btn);

        lv_obj_t* lbl = lv_label_create(btn);
        lv_label_set_text(lbl, tr(pStrs[i]));
        lv_obj_set_style_text_font(lbl, &lv_font_montserrat_16, 0);
        lv_obj_center(lbl);
        s_periodBtns[i] = btn;
    }
    updatePeriodButtons();

    const uint32_t colOk     = HaTheme::roleColor(HaColorRole::Ok);
    const uint32_t colAlert  = HaTheme::roleColor(HaColorRole::Alert);
    const uint32_t colCool   = HaTheme::roleColor(HaColorRole::Cool);
    const uint32_t colSensor = HaTheme::roleColor(HaColorRole::Sensor);
    const uint32_t colAction = HaTheme::roleColor(HaColorRole::Action);
    const uint32_t colHeat   = HaTheme::roleColor(HaColorRole::Heat);

    const StrId cardTitles[CARD_COUNT] = {
        StrId::HaEnergySolar,
        StrId::HaEnergyGridIn,
        StrId::HaEnergyGridOut,
        StrId::HaEnergyHome,
        StrId::HaEnergyAutarky,
        StrId::HaEnergyBattery
    };
    const uint32_t cardColors[CARD_COUNT] = {
        colOk, colAlert, colCool, colSensor, colAction, colHeat
    };

    const UiColors& uc = UiTheme::c();
    for (int i = 0; i < CARD_COUNT; i++) {
        SummaryCard& c = s_cards[i];
        c.box = lv_obj_create(s_panel);
        lv_obj_set_style_radius(c.box, 12, 0);
        lv_obj_set_style_bg_color(c.box, uc.surface2, 0);
        lv_obj_set_style_bg_opa(c.box, LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(c.box, 1, 0);
        lv_obj_set_style_border_color(c.box, HaTheme::cardBorder(), 0);
        lv_obj_set_style_pad_all(c.box, 8, 0);
        lv_obj_clear_flag(c.box, LV_OBJ_FLAG_SCROLLABLE);

        c.titleLbl = lv_label_create(c.box);
        lv_label_set_text(c.titleLbl, tr(cardTitles[i]));
        lv_label_set_long_mode(c.titleLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(c.titleLbl, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(c.titleLbl, uc.muted, 0);
        lv_obj_align(c.titleLbl, LV_ALIGN_TOP_LEFT, 0, 0);

        c.valLbl = lv_label_create(c.box);
        lv_label_set_text(c.valLbl, "--");
        lv_label_set_long_mode(c.valLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(c.valLbl, &lv_font_montserrat_20, 0);
        lv_obj_set_style_text_color(c.valLbl, lv_color_hex(cardColors[i]), 0);
        lv_obj_align(c.valLbl, LV_ALIGN_LEFT_MID, 0, 4);

        c.subLbl = lv_label_create(c.box);
        lv_label_set_text(c.subLbl, "");
        lv_label_set_long_mode(c.subLbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(c.subLbl, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(c.subLbl, uc.muted, 0);
        lv_obj_align(c.subLbl, LV_ALIGN_BOTTOM_LEFT, 0, 0);
        lv_obj_add_flag(c.subLbl, LV_OBJ_FLAG_HIDDEN);
    }

    // Legende ueber dem Balkendiagramm
    addLegendItem(s_panel, 24,  204, colOk,     tr(StrId::HaEnergySolar));
    addLegendItem(s_panel, 160, 204, colSensor, tr(StrId::HaEnergyHome));
    addLegendItem(s_panel, 300, 204, colAlert,  tr(StrId::HaEnergyGridIn));

    s_chart = lv_chart_create(s_panel);
    lv_obj_set_size(s_chart, 920, 326);
    lv_obj_align(s_chart, LV_ALIGN_TOP_MID, 0, 232);
    lv_chart_set_type(s_chart, LV_CHART_TYPE_BAR);
    lv_chart_set_point_count(s_chart, 24);
    lv_chart_set_div_line_count(s_chart, 4, 0);
    lv_chart_set_axis_tick(s_chart, LV_CHART_AXIS_PRIMARY_X, 6, 0, 5, 1, true, 26);
    lv_chart_set_axis_tick(s_chart, LV_CHART_AXIS_PRIMARY_Y, 6, 0, 5, 1, true, 48);

    lv_obj_set_style_pad_left(s_chart, 56, 0);
    lv_obj_set_style_pad_bottom(s_chart, 28, 0);
    lv_obj_set_style_pad_right(s_chart, 14, 0);
    lv_obj_set_style_pad_top(s_chart, 10, 0);
    lv_obj_set_style_pad_column(s_chart, 2, LV_PART_ITEMS);
    lv_obj_set_style_bg_color(s_chart, HaTheme::card(), LV_PART_MAIN);
    lv_obj_set_style_bg_opa(s_chart, LV_OPA_COVER, LV_PART_MAIN);
    lv_obj_set_style_border_width(s_chart, 1, LV_PART_MAIN);
    lv_obj_set_style_border_color(s_chart, HaTheme::cardBorder(), LV_PART_MAIN);
    lv_obj_set_style_radius(s_chart, 10, LV_PART_MAIN);
    lv_obj_set_style_line_color(s_chart, HaTheme::track(), LV_PART_MAIN);
    lv_obj_set_style_line_width(s_chart, 1, LV_PART_TICKS);
    lv_obj_set_style_line_color(s_chart, HaTheme::track(), LV_PART_TICKS);
    lv_obj_set_style_text_color(s_chart, uc.muted, LV_PART_TICKS);
    lv_obj_set_style_text_font(s_chart, &lv_font_montserrat_12, LV_PART_TICKS);
    lv_obj_add_event_cb(s_chart, chart_draw_cb, LV_EVENT_DRAW_PART_BEGIN, nullptr);

    s_serSolar  = lv_chart_add_series(s_chart, lv_color_hex(colOk),     LV_CHART_AXIS_PRIMARY_Y);
    s_serHome   = lv_chart_add_series(s_chart, lv_color_hex(colSensor), LV_CHART_AXIS_PRIMARY_Y);
    s_serGridIn = lv_chart_add_series(s_chart, lv_color_hex(colAlert),  LV_CHART_AXIS_PRIMARY_Y);

    s_statusLbl = lv_label_create(s_panel);
    lv_obj_set_style_text_font(s_statusLbl, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_statusLbl, uc.muted, 0);
    lv_label_set_text(s_statusLbl, tr(StrId::LoadingDots));
    lv_obj_align(s_statusLbl, LV_ALIGN_TOP_MID, 0, 380);

    updateSummaryCards();
    fetchStatsForPeriod();
}

bool HaDialogEnergy::isOpen() {
    return s_overlay != nullptr && lv_obj_is_valid(s_overlay);
}
