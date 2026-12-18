#pragma once
#include <stdint.h>

enum class LelaInputSource : uint8_t {
    Touch    = 0,
    Imu      = 1,
    Gamepad  = 2,
    Keyboard = 3,
};

inline const char* lelaInputSourceName(uint8_t src) {
    switch ((LelaInputSource)src) {
        case LelaInputSource::Imu:      return "imu";
        case LelaInputSource::Gamepad:  return "gamepad";
        case LelaInputSource::Keyboard: return "keyboard";
        case LelaInputSource::Touch:
        default:                        return "touch";
    }
}
