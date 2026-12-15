#pragma once
#include <Arduino.h>

class HaDialogRemotePad {
public:
    static void show(int initialTargetIdx = 0);
    static void close();
    static bool isOpen();
};
