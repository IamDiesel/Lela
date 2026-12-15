#pragma once
#include "HAWidgetBase.h"

class HAMarkdownWidget : public HAWidget {
public:
    HAMarkdownWidget(lv_obj_t* parent, int tab_idx, String type, String entity,
                     int x, int y, int w, int h,
                     const char* name, const char* mdi_icon,
                     const char* c_on, const char* c_off);
    ~HAMarkdownWidget() override;

    void updateState(String state) override;
    void onClick() override;
    void tick() override;
    void setSize(int w, int h) override;
    void setAlignments(int i_align, int t_align, int s_align,
                       int i_margin, int t_margin, int s_margin) override;
    void setMarkdownText(const String& txt) override;

private:
    static constexpr uint32_t SUB_RETRY_MS  = 5000UL;
    static constexpr size_t   MAX_MD_BYTES  = 4096;
    static constexpr size_t   MAX_MD_BLOCKS = 64;

    lv_obj_t* scroll_body = nullptr;

    uint32_t template_sub_id      = 0;
    uint32_t sub_generation       = 0;
    uint32_t last_sub_attempt_ms  = 0;
    bool     was_connected        = false;
    bool     last_edit_mode       = false;
    String   rendered_text;
    uint32_t rendered_accent      = 0;
    bool     has_rendered         = false;

    static bool isTemplateText(const String& txt);
    static String formatInlineBold(const String& line, uint32_t boldRgb);
    static bool isHorizontalRule(const String& trimmed);

    uint32_t accentColorRgb() const;
    void unsubscribeTemplate();
    void subscribeTemplateIfNeeded();
    void renderMarkdown(const String& text);
    void applySourceText();
};
