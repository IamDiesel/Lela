#include "HAMarkdownWidget.h"
#include "HaQueryService.h"
#include "HaPsramAllocator.h"
#include "HaWebsocketLogic.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "I18n.h"
#include <ArduinoJson.h>

bool HAMarkdownWidget::isTemplateText(const String& txt) {
    return txt.indexOf("{{") != -1 || txt.indexOf("{%") != -1;
}

bool HAMarkdownWidget::isHorizontalRule(const String& trimmed) {
    if (trimmed.length() < 3) return false;
    const char ch = trimmed[0];
    if (ch != '-' && ch != '*' && ch != '_') return false;
    for (size_t i = 1; i < trimmed.length(); ++i) {
        if (trimmed[i] != ch) return false;
    }
    return true;
}

String HAMarkdownWidget::formatInlineBold(const String& line, uint32_t boldRgb) {
    char hexPrefix[10];
    snprintf(hexPrefix, sizeof(hexPrefix), "#%06X ", (unsigned)(boldRgb & 0xFFFFFFu));

    String out;
    out.reserve(line.length() + 24);

    const size_t len = line.length();
    size_t i = 0;
    while (i < len) {
        if (i + 1 < len && line[i] == '*' && line[i + 1] == '*') {
            const int closeIdx = line.indexOf("**", (unsigned int)(i + 2));
            if (closeIdx > (int)(i + 2)) {
                out += hexPrefix;
                for (size_t k = i + 2; k < (size_t)closeIdx; ++k) {
                    if (line[k] == '#') out += "##";
                    else out += line[k];
                }
                out += '#';
                i = (size_t)closeIdx + 2;
                continue;
            }
        }
        if (line[i] == '#') {
            out += "##";
        } else {
            out += line[i];
        }
        ++i;
    }
    return out;
}

HAMarkdownWidget::HAMarkdownWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                                   int x, int y, int w, int h,
                                   const char* name, const char* mdi,
                                   const char* c_on, const char* c_off)
    : HAWidget(parent, tab_idx, type, entity, x, y, w, h, name, mdi, c_on, c_off) {

    setIconVisible(false);
    if (name_label) lv_obj_add_flag(name_label, LV_OBJ_FLAG_HIDDEN);
    if (sub_label)  lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);

    scroll_body = lv_obj_create(container);
    lv_obj_set_size(scroll_body, w, h);
    lv_obj_set_pos(scroll_body, 0, 0);
    lv_obj_set_style_bg_opa(scroll_body, 0, 0);
    lv_obj_set_style_border_width(scroll_body, 0, 0);
    lv_obj_set_style_pad_all(scroll_body, 12, 0);
    lv_obj_set_style_pad_row(scroll_body, 4, 0);
    lv_obj_set_flex_flow(scroll_body, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_scroll_dir(scroll_body, LV_DIR_VER);
    lv_obj_set_scrollbar_mode(scroll_body, LV_SCROLLBAR_MODE_AUTO);
    lv_obj_add_flag(scroll_body, LV_OBJ_FLAG_EVENT_BUBBLE);
    lv_obj_clear_flag(scroll_body, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);

    last_edit_mode = HAWidget::editModeActive;
    if (last_edit_mode) {
        lv_obj_clear_flag(scroll_body, LV_OBJ_FLAG_SCROLLABLE);
    }

    applyCardStyle(false, roleColorOffOr(HaColorRole::Neutral), false);
    applySourceText();
}

HAMarkdownWidget::~HAMarkdownWidget() {
    unsubscribeTemplate();
}

uint32_t HAMarkdownWidget::accentColorRgb() const {
    return hasCustomColorOn() ? roleColorOnOr(HaColorRole::Sensor)
                              : HaTheme::roleColor(HaColorRole::Sensor);
}

void HAMarkdownWidget::unsubscribeTemplate() {
    if (template_sub_id != 0) {
        HaQueryService::Unsubscribe(template_sub_id);
        template_sub_id = 0;
    }
    sub_generation++;
}

void HAMarkdownWidget::setSize(int w, int h) {
    HAWidget::setSize(w, h);
    if (scroll_body && lv_obj_is_valid(scroll_body)) {
        lv_obj_set_size(scroll_body, w, h);
        lv_obj_set_pos(scroll_body, 0, 0);
    }
}

void HAMarkdownWidget::setAlignments(int i_align, int t_align, int s_align,
                                     int i_margin, int t_margin, int s_margin) {
    HAWidget::setAlignments(i_align, t_align, s_align, i_margin, t_margin, s_margin);
    setIconVisible(false);
    if (name_label) lv_obj_add_flag(name_label, LV_OBJ_FLAG_HIDDEN);
    if (sub_label)  lv_obj_add_flag(sub_label, LV_OBJ_FLAG_HIDDEN);
}

void HAMarkdownWidget::setMarkdownText(const String& txt) {
    if (txt == markdown_text && has_rendered) return;
    unsubscribeTemplate();
    HAWidget::setMarkdownText(txt);
    last_sub_attempt_ms = 0;
    has_rendered = false;
    applySourceText();
}

void HAMarkdownWidget::applySourceText() {
    if (isTemplateText(markdown_text)) {
        if (!has_rendered) {
            renderMarkdown(HaWebsocketLogic_IsConnected() ? String(tr(StrId::LoadingDots))
                                                          : (widget_name.length() > 0 ? widget_name : String("...")));
        }
        subscribeTemplateIfNeeded();
    } else {
        const String src = (markdown_text.length() > 0) ? markdown_text : widget_name;
        renderMarkdown(src);
    }
}

void HAMarkdownWidget::subscribeTemplateIfNeeded() {
    if (!isTemplateText(markdown_text)) return;
    if (template_sub_id != 0 || !HaWebsocketLogic_IsConnected()) return;

    last_sub_attempt_ms = millis();
    const uint32_t gen = ++sub_generation;

    template_sub_id = HaQueryService::SubscribeTemplate(
        markdown_text,
        [this, gen](bool ok, const String& payload) {
            if (marked_deleted || !container || !lv_obj_is_valid(container)) return;
            if (gen != sub_generation) return;

            if (!ok) {
                template_sub_id = 0;
                return;
            }
            if (payload.length() == 0) return;

            JsonDocument doc(HaPsramAlloc());
            if (deserializeJson(doc, payload) != DeserializationError::Ok) return;

            JsonVariantConst res = doc["event"]["result"];
            if (res.isNull()) return;

            String rendered;
            if (res.is<const char*>()) {
                rendered = String(res.as<const char*>());
            } else {
                rendered = res.as<String>();
            }
            renderMarkdown(rendered);
        }
    );
}

void HAMarkdownWidget::renderMarkdown(const String& text) {
    if (!scroll_body || !lv_obj_is_valid(scroll_body)) return;
    const uint32_t accent = accentColorRgb();
    if (has_rendered && text == rendered_text && accent == rendered_accent) return;

    rendered_text   = text;
    rendered_accent = accent;
    has_rendered    = true;

    lv_obj_clean(scroll_body);
    const lv_color_t textCol = UiTheme::c().text;
    const lv_color_t mutedCol = UiTheme::c().muted;

    String clipped = (text.length() > MAX_MD_BYTES) ? text.substring(0, MAX_MD_BYTES) : text;
    const bool wasClipped = (text.length() > MAX_MD_BYTES);

    size_t pos = 0;
    size_t blockCount = 0;
    bool prevEmpty = false;

    while (pos <= clipped.length() && blockCount < MAX_MD_BLOCKS) {
        int nl = clipped.indexOf('\n', (unsigned int)pos);
        String rawLine;
        bool atEnd = false;
        if (nl < 0) {
            rawLine = clipped.substring(pos);
            atEnd = true;
        } else {
            rawLine = clipped.substring(pos, nl);
            pos = (size_t)nl + 1;
        }

        if (rawLine.endsWith("\r")) {
            rawLine.remove(rawLine.length() - 1);
        }

        String trimmed = rawLine;
        trimmed.trim();

        if (trimmed.length() == 0) {
            if (!prevEmpty && blockCount > 0) {
                lv_obj_t* sp = lv_obj_create(scroll_body);
                lv_obj_set_size(sp, 1, 4);
                lv_obj_set_style_bg_opa(sp, 0, 0);
                lv_obj_set_style_border_width(sp, 0, 0);
                lv_obj_clear_flag(sp, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
                blockCount++;
            }
            prevEmpty = true;
            if (atEnd) break;
            continue;
        }
        prevEmpty = false;

        // Trennlinie: --- / *** / ___
        if (isHorizontalRule(trimmed)) {
            lv_obj_t* hr = lv_obj_create(scroll_body);
            lv_obj_set_size(hr, LV_PCT(100), 1);
            lv_obj_set_style_bg_color(hr, UiTheme::c().divider, 0);
            lv_obj_set_style_bg_opa(hr, LV_OPA_COVER, 0);
            lv_obj_set_style_border_width(hr, 0, 0);
            lv_obj_clear_flag(hr, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
            blockCount++;
            if (atEnd) break;
            continue;
        }

        const lv_font_t* font = &lv_font_montserrat_14;
        lv_color_t col = textCol;
        lv_coord_t leftPad = 0;
        String content = rawLine;

        if (trimmed.startsWith("### ")) {
            font = &lv_font_montserrat_16;
            col = lv_color_hex(accent);
            content = trimmed.substring(4);
        } else if (trimmed.startsWith("## ")) {
            font = &lv_font_montserrat_20;
            col = lv_color_hex(accent);
            content = trimmed.substring(3);
        } else if (trimmed.startsWith("# ")) {
            font = &lv_font_montserrat_24;
            col = textCol;
            content = trimmed.substring(2);
        } else if (trimmed.startsWith("- ") || trimmed.startsWith("* ")) {
            // Einrueckung bei verschachtelten Listenpunkten beruecksichtigen
            int leadingSpaces = 0;
            while (leadingSpaces < (int)rawLine.length() && rawLine[leadingSpaces] == ' ') {
                leadingSpaces++;
            }
            leftPad = (leadingSpaces >= 2) ? 14 : 4;
            content = String(LV_SYMBOL_BULLET " ") + trimmed.substring(2);
        } else {
            content = trimmed;
        }

        lv_obj_t* lbl = lv_label_create(scroll_body);
        lv_obj_set_width(lbl, LV_PCT(100));
        lv_label_set_long_mode(lbl, LV_LABEL_LONG_WRAP);
        lv_label_set_recolor(lbl, true);
        lv_obj_set_style_text_font(lbl, font, 0);
        lv_obj_set_style_text_color(lbl, col, 0);
        if (leftPad > 0) {
            lv_obj_set_style_pad_left(lbl, leftPad, 0);
        }
        lv_obj_clear_flag(lbl, LV_OBJ_FLAG_CLICKABLE);
        lv_obj_add_flag(lbl, LV_OBJ_FLAG_EVENT_BUBBLE);

        const String formatted = formatInlineBold(content, accent);
        lv_label_set_text(lbl, formatted.c_str());
        blockCount++;

        if (atEnd) break;
    }

    if (wasClipped || (blockCount >= MAX_MD_BLOCKS && pos < clipped.length())) {
        lv_obj_t* more = lv_label_create(scroll_body);
        lv_obj_set_style_text_font(more, &lv_font_montserrat_12, 0);
        lv_obj_set_style_text_color(more, mutedCol, 0);
        lv_label_set_text(more, "...");
    }
}

void HAMarkdownWidget::updateState(String state) {
    HAWidget::updateState(state);
    applyCardStyle(false, roleColorOffOr(HaColorRole::Neutral), false);
    if (!isTemplateText(markdown_text) && markdown_text.length() == 0 && widget_name != rendered_text) {
        renderMarkdown(widget_name);
    }
}

void HAMarkdownWidget::tick() {
    if (scroll_body && lv_obj_is_valid(scroll_body) && last_edit_mode != HAWidget::editModeActive) {
        last_edit_mode = HAWidget::editModeActive;
        if (last_edit_mode) lv_obj_clear_flag(scroll_body, LV_OBJ_FLAG_SCROLLABLE);
        else                lv_obj_add_flag(scroll_body, LV_OBJ_FLAG_SCROLLABLE);
    }

    if (!isTemplateText(markdown_text)) {
        if (markdown_text.length() == 0 && widget_name != rendered_text) {
            renderMarkdown(widget_name);
        }
        return;
    }

    const bool connected = HaWebsocketLogic_IsConnected();
    if (!connected) {
        was_connected = false;
        template_sub_id = 0; // HaQueryService::OnDisconnected() hat Slots geleert
        return;
    }

    if (!was_connected) {
        was_connected = true;
        subscribeTemplateIfNeeded();
        return;
    }

    if (template_sub_id == 0 && (millis() - last_sub_attempt_ms) >= SUB_RETRY_MS) {
        subscribeTemplateIfNeeded();
    }
}

void HAMarkdownWidget::onClick() {
    if (HAWidget::editModeActive) return;
    runTapAction();
}
