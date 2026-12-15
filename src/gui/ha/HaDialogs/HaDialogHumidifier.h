#pragma once

class HAWidget;

class HaDialogHumidifier {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();
};
