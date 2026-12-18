#pragma once
// Built-in WLAN Loader & Remote Test HTTP Server (Port 8080) + UDP Discovery Beacon (Port 42111)
#include <functional>
#include <stdint.h>
#include <string>
#include <vector>

namespace LelaHostWebServer {

struct StatusSnapshot {
    std::string deviceName;
    std::string ip;
    std::string gameId;
    std::string hud;
    float       fps = 0.0f;
    uint32_t    uptimeSec = 0;
};

struct Callbacks {
    std::function<StatusSnapshot()>              getStatus;
    std::function<bool(std::vector<uint8_t>& outBmp)> getScreenshotBmp;
    std::function<void()>                        requestReload;
    std::function<void(int x, int y, const std::string& btn, int ms)> injectInput;
};

bool start(const std::string& gamesRoot, const std::string& deviceName,
           uint16_t httpPort, const Callbacks& cb);
void stop();
bool isRunning();

} // namespace LelaHostWebServer
