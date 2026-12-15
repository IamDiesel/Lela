#pragma once

class HAWidget;

class HaDialogSiren {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();
};
