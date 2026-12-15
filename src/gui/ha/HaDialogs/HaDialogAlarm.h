#pragma once
#include "HAWidgetBase.h"

namespace HaDialogAlarm {
    void show(HAWidget* w);
    void hide();
    bool isActive();
    void refreshIfOpen(const String& entityId);
}
