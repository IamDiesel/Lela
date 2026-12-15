#pragma once

class HAWidget;

class HaDialogRemote {
public:
    static void show(HAWidget* w);
    static void hide();
    static bool isActive();
};
