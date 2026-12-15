#pragma once

class HAWidget;

class HaDialogUpdate {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();
};
