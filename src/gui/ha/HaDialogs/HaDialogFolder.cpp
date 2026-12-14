#include "HaDialogFolder.h"
#include "I18n.h"
#include "HaTheme.h"
#include "UiTheme.h"
#include "HaDialogAdd.h"
#include "HaDialogEdit.h"
#include "ViewHomeAssistant.h"
#include "HaConfigLogic.h"
#include "UIHelper.h"
#include "SharedData.h"
#include "HaWidgetFactory.h" 

lv_obj_t* HaDialogFolder::overlay = nullptr;
HAFolderWidget* HaDialogFolder::current_folder = nullptr;

void HaDialogFolder::show(HAFolderWidget* folder) {
    if (overlay != nullptr) return;
    current_folder = folder;

    playToneI2S(800, 100, true);

    overlay = UIHelper::createModalOverlay(ViewHomeAssistant::screen, 200);
    lv_obj_add_event_cb(overlay, overlay_delete_cb, LV_EVENT_DELETE, NULL);

    lv_obj_t* panel = lv_obj_create(overlay);
    lv_obj_set_size(panel, 860, 520);
    lv_obj_center(panel);
    UIHelper::themePanel(panel);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_GESTURE_BUBBLE);

    UIHelper::createLabel(panel, tr(StrId::HaManageFolderTitle), &lv_font_montserrat_24, LV_ALIGN_TOP_MID, 0, 10);

    lv_obj_t* list = lv_obj_create(panel);
    lv_obj_set_size(list, 820, 340);
    lv_obj_align(list, LV_ALIGN_TOP_MID, 0, 60);
    lv_obj_set_style_bg_color(list, UiTheme::c().bg, 0);
    lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);

    auto& children = folder->getFolderChildren();
    for (size_t i = 0; i < children.size(); i++) {
        auto& child = children[i];
        
        lv_obj_t* row = lv_obj_create(list);
        lv_obj_set_width(row, LV_PCT(100));
        lv_obj_set_height(row, 60);
        lv_obj_set_style_bg_color(row, HaTheme::control(), 0); lv_obj_set_style_text_color(row, UiTheme::c().text, 0);
        lv_obj_set_style_border_width(row, 0, 0);
        lv_obj_clear_flag(row, LV_OBJ_FLAG_SCROLLABLE);

        String title = child.def.name + " (" + child.def.type + ")";
        // Bedingungen vom Widget lesen, nicht aus der Lade-Kopie: sonst zeigt
        // die Liste nach dem Bearbeiten einen veralteten Stand.
        const size_t n_cond = child.widget->getConditions().size();
        if (n_cond > 0) {
             title += " [" + String(n_cond) + " Bed.]";
        }
        UIHelper::createLabel(row, title.c_str(), &lv_font_montserrat_20, LV_ALIGN_LEFT_MID, 10, 0);

        UIHelper::createButton(row, 100, 40, LV_ALIGN_RIGHT_MID, -230, 0, 0x2980B9, tr(StrId::Edit), [](lv_event_t* e){
            HAWidget* w = (HAWidget*)lv_event_get_user_data(e);
            HaDialogFolder::resetState();
            HaDialogEdit::showWidgetEditDialog(w); 
        }, child.widget);

        UIHelper::createButton(row, 100, 40, LV_ALIGN_RIGHT_MID, -120, 0, 0x27AE60, tr(StrId::Copy), [](lv_event_t* e){
            HAWidget* w = (HAWidget*)lv_event_get_user_data(e);
            if (current_folder) {
                HAWidgetDef def = HaWidgetFactory::createDefFromWidget(w);
                def.name += String(" (") + tr(StrId::Copy) + ")";
                
                HAWidget* new_child = HaWidgetFactory::createWidget(current_folder->getContainer(), current_folder->getTabIndex(), def);
                if (new_child) {
                    lv_obj_set_pos(new_child->getContainer(), 0, 0);
                    lv_obj_set_size(new_child->getContainer(), LV_PCT(100), LV_PCT(100));
                    current_folder->addChild(new_child, def);
                    
                    ViewHomeAssistant::helper_saveWidgets();
                    ViewHomeAssistant::pendingHaReload = false;
                    
                    HAFolderWidget* tf = current_folder;
                    HaDialogFolder::resetState();
                    HaDialogFolder::show(tf);
                }
            }
        }, child.widget);

        UIHelper::createButton(row, 100, 40, LV_ALIGN_RIGHT_MID, -10, 0, 0xAA0000, tr(StrId::Delete), [](lv_event_t* e){
            HAWidget* w = (HAWidget*)lv_event_get_user_data(e);
            if (current_folder) {
                current_folder->removeChild(w);
                
                ViewHomeAssistant::helper_saveWidgets();
                ViewHomeAssistant::pendingHaReload = false;
                
                HAFolderWidget* tf = current_folder;
                HaDialogFolder::resetState();
                HaDialogFolder::show(tf);
            } else {
                HaDialogFolder::resetState();
            }
        }, child.widget);
    }

    UIHelper::createButton(panel, 260, 50, LV_ALIGN_BOTTOM_LEFT, 20, -20, 0x27AE60,
        (String(LV_SYMBOL_PLUS " ") + tr(StrId::Add)).c_str(), [](lv_event_t* e){
        HaDialogAdd::showAddWidgetDialog(current_folder); 
        HaDialogFolder::resetState();
    });

    UIHelper::createButton(panel, 260, 50, LV_ALIGN_BOTTOM_LEFT, 300, -20, 0x8E44AD,
        (String(LV_SYMBOL_SETTINGS " ") + tr(StrId::HaFolderLayoutBtn)).c_str(), [](lv_event_t* e){
        HAWidget* w = current_folder;
        HaDialogFolder::resetState();
        if (w) HaDialogEdit::showWidgetEditDialog(w);
    });

    UIHelper::createButton(panel, 260, 50, LV_ALIGN_BOTTOM_LEFT, 580, -20, 0x555555, tr(StrId::Close), [](lv_event_t* e){
        HaDialogFolder::resetState();
    });
}

void HaDialogFolder::overlay_delete_cb(lv_event_t* e) {
    // resetState() + show() legen ein neues Overlay an, waehrend das alte noch
    // asynchron geloescht wird. Dessen DELETE darf das neue nicht zuruecksetzen.
    if (overlay == lv_event_get_target(e)) {
        overlay = nullptr;
        current_folder = nullptr;
    }
}

void HaDialogFolder::resetState() {
    if (overlay) {
        lv_obj_del_async(overlay);
        overlay = nullptr;
    }
    current_folder = nullptr;
}