#pragma once

class HAWidget;

class HaDialogFan {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();
};
