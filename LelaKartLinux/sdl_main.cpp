// RG353V Stock-Linux / Desktop Linux SDL2 Frontend (dynamic libSDL2-2.0.so.0 + --headless)
#include "LelaHostAudio.h"
#include "LelaHostEngine.h"
#include "LelaHostNet.h"

#include <chrono>
#include <dlfcn.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <thread>
#include <unistd.h>

// Minimal SDL2 ABI definitions (zero compile-time libsdl2-dev dependency!)
typedef uint32_t SDL_AudioDeviceID;
typedef struct SDL_Window SDL_Window;
typedef struct SDL_Renderer SDL_Renderer;
typedef struct SDL_Texture SDL_Texture;
typedef struct SDL_Joystick SDL_Joystick;
typedef struct SDL_GameController SDL_GameController;

struct SDL_Rect { int x, y, w, h; };
struct SDL_AudioSpec {
    int freq;
    uint16_t format;
    uint8_t channels;
    uint8_t silence;
    uint16_t samples;
    uint16_t padding;
    uint32_t size;
    void (*callback)(void* userdata, uint8_t* stream, int len);
    void* userdata;
};

struct SDL_EventCompat {
    uint32_t type;
    uint8_t  pad[60];
};

static constexpr uint32_t SDL_INIT_VIDEO          = 0x00000020u;
static constexpr uint32_t SDL_INIT_AUDIO          = 0x00000010u;
static constexpr uint32_t SDL_INIT_JOYSTICK       = 0x00000200u;
static constexpr uint32_t SDL_INIT_GAMECONTROLLER = 0x00002000u;
static constexpr uint32_t SDL_QUIT                    = 0x100u;
static constexpr uint32_t SDL_KEYDOWN                 = 0x300u;
static constexpr uint32_t SDL_KEYUP                   = 0x301u;
static constexpr uint32_t SDL_CONTROLLERDEVICEADDED   = 0x653u;
static constexpr uint32_t SDL_CONTROLLERDEVICEREMOVED = 0x654u;
static constexpr uint32_t SDL_PIXELFORMAT_RGB565  = (1u << 28) | (6u << 24) | (3u << 20) | (1u << 16) | (16u << 8) | 2u;
static constexpr uint16_t AUDIO_S16LSB            = 0x8010u;
static constexpr int      SDL_TEXTUREACCESS_STREAMING = 1;
static constexpr int      SDL_WINDOWPOS_CENTERED  = 0x2FFF0000;
static constexpr uint32_t SDL_WINDOW_FULLSCREEN_DESKTOP = 0x00001001u;
static constexpr uint32_t SDL_RENDERER_ACCELERATED = 0x00000002u;
static constexpr uint32_t SDL_RENDERER_PRESENTVSYNC = 0x00000004u;

static volatile sig_atomic_t s_sigStop = 0;
static void onSig(int) { s_sigStop = 1; }

static void sdlAudioCb(void*, uint8_t* stream, int len) {
    if (stream && len > 0) {
        LelaHostAudio::mix((int16_t*)stream, (size_t)len / sizeof(int16_t));
    }
}

int main(int argc, char** argv) {
    signal(SIGINT, onSig);
    signal(SIGTERM, onSig);

    bool headless = false;
    int maxFrames = -1;
    uint16_t webPort = 8080;
    std::string gamesRoot = "./games";
    std::string gameId = "lola_kart";
    std::string devName = "RG353V-Linux";

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--headless") == 0) headless = true;
        else if (strcmp(argv[i], "--frames") == 0 && i + 1 < argc) maxFrames = atoi(argv[++i]);
        else if (strcmp(argv[i], "--port") == 0 && i + 1 < argc) webPort = (uint16_t)atoi(argv[++i]);
        else if (strcmp(argv[i], "--games") == 0 && i + 1 < argc) gamesRoot = argv[++i];
        else if (strcmp(argv[i], "--game") == 0 && i + 1 < argc) gameId = argv[++i];
        else if (strcmp(argv[i], "--name") == 0 && i + 1 < argc) devName = argv[++i];
    }

    if (!LelaHostEngine::init(gamesRoot, gameId, devName, webPort)) {
        fprintf(stderr, "Failed to init game '%s' in '%s'\n", gameId.c_str(), gamesRoot.c_str());
    }
    printf("LelaKart Linux started (IP=%s port=%u headless=%d)\n",
           LelaHostNet::getLocalIp().c_str(), (unsigned)webPort, headless ? 1 : 0);
    fflush(stdout);

    if (headless) {
        int f = 0;
        while (!s_sigStop && (maxFrames < 0 || f < maxFrames)) {
            LelaHostEngine::FrameOutput fr = LelaHostEngine::tickAndRender();
            if (fr.exitRequested) break;
            f++;
            std::this_thread::sleep_for(std::chrono::milliseconds(16));
        }
        printf("Headless finished frames=%d fps=%.1f err='%s'\n",
               f, LelaHostEngine::getFps(), LelaHostEngine::getLastError().c_str());
        LelaHostEngine::shutdown();
        return 0;
    }

    void* sdl = dlopen("libSDL2-2.0.so.0", RTLD_LAZY);
    if (!sdl) sdl = dlopen("libSDL2.so", RTLD_LAZY);
    if (!sdl) {
        fprintf(stderr, "SDL2 not found: %s\n", dlerror());
        LelaHostEngine::shutdown();
        return 1;
    }

    auto pSDL_Init             = (int(*)(uint32_t))dlsym(sdl, "SDL_Init");
    auto pSDL_Quit             = (void(*)(void))dlsym(sdl, "SDL_Quit");
    auto pSDL_CreateWindow     = (SDL_Window*(*)(const char*, int, int, int, int, uint32_t))dlsym(sdl, "SDL_CreateWindow");
    auto pSDL_CreateRenderer   = (SDL_Renderer*(*)(SDL_Window*, int, uint32_t))dlsym(sdl, "SDL_CreateRenderer");
    auto pSDL_CreateTexture    = (SDL_Texture*(*)(SDL_Renderer*, uint32_t, int, int, int))dlsym(sdl, "SDL_CreateTexture");
    auto pSDL_UpdateTexture    = (int(*)(SDL_Texture*, const SDL_Rect*, const void*, int))dlsym(sdl, "SDL_UpdateTexture");
    auto pSDL_RenderClear      = (int(*)(SDL_Renderer*))dlsym(sdl, "SDL_RenderClear");
    auto pSDL_RenderCopy       = (int(*)(SDL_Renderer*, SDL_Texture*, const SDL_Rect*, const SDL_Rect*))dlsym(sdl, "SDL_RenderCopy");
    auto pSDL_RenderPresent    = (void(*)(SDL_Renderer*))dlsym(sdl, "SDL_RenderPresent");
    auto pSDL_DestroyTexture   = (void(*)(SDL_Texture*))dlsym(sdl, "SDL_DestroyTexture");
    auto pSDL_DestroyRenderer  = (void(*)(SDL_Renderer*))dlsym(sdl, "SDL_DestroyRenderer");
    auto pSDL_DestroyWindow    = (void(*)(SDL_Window*))dlsym(sdl, "SDL_DestroyWindow");
    auto pSDL_PollEvent        = (int(*)(SDL_EventCompat*))dlsym(sdl, "SDL_PollEvent");
    auto pSDL_GetKeyboardState = (const uint8_t*(*)(int*))dlsym(sdl, "SDL_GetKeyboardState");
    auto pSDL_NumJoysticks     = (int(*)(void))dlsym(sdl, "SDL_NumJoysticks");
    auto pSDL_IsGameController = (int(*)(int))dlsym(sdl, "SDL_IsGameController");
    auto pSDL_GameControllerOpen = (SDL_GameController*(*)(int))dlsym(sdl, "SDL_GameControllerOpen");
    auto pSDL_GameControllerClose = (void(*)(SDL_GameController*))dlsym(sdl, "SDL_GameControllerClose");
    auto pSDL_GameControllerGetButton = (uint8_t(*)(SDL_GameController*, int))dlsym(sdl, "SDL_GameControllerGetButton");
    auto pSDL_GameControllerGetAxis   = (int16_t(*)(SDL_GameController*, int))dlsym(sdl, "SDL_GameControllerGetAxis");
    auto pSDL_JoystickOpen     = (SDL_Joystick*(*)(int))dlsym(sdl, "SDL_JoystickOpen");
    auto pSDL_JoystickClose    = (void(*)(SDL_Joystick*))dlsym(sdl, "SDL_JoystickClose");
    auto pSDL_JoystickGetButton = (uint8_t(*)(SDL_Joystick*, int))dlsym(sdl, "SDL_JoystickGetButton");
    auto pSDL_JoystickGetHat   = (uint8_t(*)(SDL_Joystick*, int))dlsym(sdl, "SDL_JoystickGetHat");
    auto pSDL_JoystickGetAxis  = (int16_t(*)(SDL_Joystick*, int))dlsym(sdl, "SDL_JoystickGetAxis");
    auto pSDL_OpenAudioDevice  = (SDL_AudioDeviceID(*)(const char*, int, const SDL_AudioSpec*, SDL_AudioSpec*, int))dlsym(sdl, "SDL_OpenAudioDevice");
    auto pSDL_PauseAudioDevice = (void(*)(SDL_AudioDeviceID, int))dlsym(sdl, "SDL_PauseAudioDevice");
    auto pSDL_CloseAudioDevice = (void(*)(SDL_AudioDeviceID))dlsym(sdl, "SDL_CloseAudioDevice");

    pSDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_JOYSTICK | SDL_INIT_GAMECONTROLLER);
    SDL_Window* win = pSDL_CreateWindow("Lola-Kart 3D", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                        640, 480, SDL_WINDOW_FULLSCREEN_DESKTOP);
    SDL_Renderer* ren = pSDL_CreateRenderer(win, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);

    int texW = 640, texH = 332;
    SDL_Texture* tex = pSDL_CreateTexture(ren, SDL_PIXELFORMAT_RGB565, SDL_TEXTUREACCESS_STREAMING, texW, texH);

    SDL_AudioSpec want{}, have{};
    want.freq = 22050; want.format = AUDIO_S16LSB; want.channels = 1; want.samples = 512;
    want.callback = sdlAudioCb;
    SDL_AudioDeviceID adev = pSDL_OpenAudioDevice(nullptr, 0, &want, &have, 0);
    if (adev > 0) pSDL_PauseAudioDevice(adev, 0);

    SDL_GameController* gc = nullptr;
    SDL_Joystick* joy = nullptr;
    if (pSDL_NumJoysticks && pSDL_NumJoysticks() > 0) {
        if (pSDL_IsGameController && pSDL_IsGameController(0) && pSDL_GameControllerOpen) {
            gc = pSDL_GameControllerOpen(0);
        } else if (pSDL_JoystickOpen) {
            joy = pSDL_JoystickOpen(0);
        }
    }

    while (!s_sigStop) {
        auto t0 = std::chrono::steady_clock::now();
        SDL_EventCompat ev{};
        while (pSDL_PollEvent(&ev)) {
            if (ev.type == SDL_QUIT) {
                s_sigStop = 1;
            } else if (ev.type == SDL_CONTROLLERDEVICEADDED && !gc && pSDL_NumJoysticks && pSDL_GameControllerOpen) {
                int nj = pSDL_NumJoysticks();
                for (int j = 0; j < nj; j++) {
                    if (pSDL_IsGameController && pSDL_IsGameController(j)) {
                        gc = pSDL_GameControllerOpen(j);
                        if (gc) break;
                    }
                }
            } else if (ev.type == SDL_CONTROLLERDEVICEREMOVED && gc && pSDL_GameControllerClose) {
                pSDL_GameControllerClose(gc);
                gc = nullptr;
            }
        }

        LelaHostEngine::InputState in{};
        const uint8_t* keys = pSDL_GetKeyboardState(nullptr);
        bool kbAny = false;
        if (keys) {
            // Standard SDL2 scancodes: Left=80, Right=79, Down=81, Up=82, Space=44, LShift=225, Return=40, Esc=41
            if (keys[80]) { in.left = true; kbAny = true; }
            if (keys[79]) { in.right = true; kbAny = true; }
            if (keys[82]) { in.up = true; kbAny = true; }
            if (keys[81]) { in.down = true; in.brake = true; kbAny = true; }
            if (keys[44]) { in.jump = true; in.drift = true; kbAny = true; }
            if (keys[225] || keys[224]) { in.action = true; in.item = true; kbAny = true; }
            if (keys[40]) { in.confirm = true; kbAny = true; }
            if (keys[41] || keys[19]) { in.start = true; kbAny = true; }
        }
        bool padAny = false;
        if (gc && pSDL_GameControllerGetButton && pSDL_GameControllerGetAxis) {
            in.hasGamepad = true;
            // SDL_CONTROLLER_BUTTON_: A=0, B=1, X=2, Y=3, BACK=4, START=6, LEFTSHOULDER=9, RIGHTSHOULDER=10, DPAD_UP=11, DOWN=12, LEFT=13, RIGHT=14
            if (pSDL_GameControllerGetButton(gc, 13)) { in.left = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 14)) { in.right = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 11)) { in.up = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 12)) { in.down = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 0) || pSDL_GameControllerGetButton(gc, 10)) { in.jump = true; in.drift = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 2) || pSDL_GameControllerGetButton(gc, 3) || pSDL_GameControllerGetButton(gc, 9)) { in.action = true; in.item = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 1)) { in.brake = true; in.back = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 0)) { in.confirm = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 6)) { in.start = true; padAny = true; }
            if (pSDL_GameControllerGetButton(gc, 4)) { in.back = true; padAny = true; }
            // Einzeltasten fuer input.pad(): SDL-Button-Index -> PadBit
            static const struct { int btn; uint32_t bit; } kPad[] = {
                { 0, LelaHostEngine::PAD_A }, { 1, LelaHostEngine::PAD_B }, { 2, LelaHostEngine::PAD_X },
                { 3, LelaHostEngine::PAD_Y }, { 9, LelaHostEngine::PAD_L1 }, { 10, LelaHostEngine::PAD_R1 } };
            for (const auto& p : kPad) if (pSDL_GameControllerGetButton(gc, p.btn)) in.pad |= p.bit;
            float ax = (float)pSDL_GameControllerGetAxis(gc, 0) / 32767.0f;
            if (ax < -0.12f || ax > 0.12f) { in.steerAxis = ax; padAny = true; }
            float ay = (float)pSDL_GameControllerGetAxis(gc, 1) / 32767.0f;
            if (ay < -0.5f) { in.up = true; padAny = true; } else if (ay > 0.5f) { in.down = true; padAny = true; }
            float rt = (float)pSDL_GameControllerGetAxis(gc, 5) / 32767.0f;
            float lt = (float)pSDL_GameControllerGetAxis(gc, 4) / 32767.0f;
            if (rt > 0.35f) in.pad |= LelaHostEngine::PAD_R2;
            if (lt > 0.35f) in.pad |= LelaHostEngine::PAD_L2;
            if (rt > 0.35f) { in.jump = true; in.drift = true; padAny = true; }
            if (lt > 0.35f) { in.action = true; in.item = true; padAny = true; }
        } else if (joy && pSDL_JoystickGetButton && pSDL_JoystickGetAxis) {
            in.hasGamepad = true;
            uint8_t hat = pSDL_JoystickGetHat ? pSDL_JoystickGetHat(joy, 0) : 0;
            if (hat & 8) { in.left = true; padAny = true; } if (hat & 2) { in.right = true; padAny = true; }
            if (hat & 1) { in.up = true; padAny = true; }   if (hat & 4) { in.down = true; padAny = true; }
            if (pSDL_JoystickGetButton(joy, 0) || pSDL_JoystickGetButton(joy, 5)) { in.jump = true; in.drift = true; padAny = true; }
            if (pSDL_JoystickGetButton(joy, 2) || pSDL_JoystickGetButton(joy, 3) || pSDL_JoystickGetButton(joy, 4)) { in.action = true; in.item = true; padAny = true; }
            if (pSDL_JoystickGetButton(joy, 1)) { in.brake = true; in.back = true; padAny = true; }
            if (pSDL_JoystickGetButton(joy, 0)) { in.confirm = true; padAny = true; }
            static const uint32_t kJoyPad[] = { LelaHostEngine::PAD_A, LelaHostEngine::PAD_B, LelaHostEngine::PAD_X,
                                                LelaHostEngine::PAD_Y, LelaHostEngine::PAD_L1, LelaHostEngine::PAD_R1 };
            for (int i = 0; i < 6; i++) if (pSDL_JoystickGetButton(joy, i)) in.pad |= kJoyPad[i];
            if (pSDL_JoystickGetButton(joy, 7)) { in.start = true; padAny = true; }
            if (pSDL_JoystickGetButton(joy, 6)) { in.back = true; padAny = true; }
            float ax = (float)pSDL_JoystickGetAxis(joy, 0) / 32767.0f;
            if (ax < -0.12f || ax > 0.12f) { in.steerAxis = ax; padAny = true; }
        }
        in.source = padAny ? 2 : (kbAny ? 3 : (in.hasGamepad ? 2 : 3));

        LelaHostEngine::setInputState(in);
        LelaHostEngine::FrameOutput fr = LelaHostEngine::tickAndRender();
        if (fr.exitRequested) break;

        if (fr.rgb565 && fr.width > 0 && fr.height > 0) {
            if (fr.width != texW || fr.height != texH) {
                pSDL_DestroyTexture(tex);
                texW = fr.width; texH = fr.height;
                tex = pSDL_CreateTexture(ren, SDL_PIXELFORMAT_RGB565, SDL_TEXTUREACCESS_STREAMING, texW, texH);
            }
            pSDL_UpdateTexture(tex, nullptr, fr.rgb565, texW * (int)sizeof(uint16_t));
            pSDL_RenderClear(ren);
            pSDL_RenderCopy(ren, tex, nullptr, nullptr);
            pSDL_RenderPresent(ren);
        }

        auto dtMs = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - t0).count();
        if (dtMs < 16) std::this_thread::sleep_for(std::chrono::milliseconds(16 - dtMs));
    }

    if (adev > 0) pSDL_CloseAudioDevice(adev);
    pSDL_DestroyTexture(tex);
    pSDL_DestroyRenderer(ren);
    pSDL_DestroyWindow(win);
    pSDL_Quit();
    LelaHostEngine::shutdown();
    return 0;
}
