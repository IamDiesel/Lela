# LeLa OS

A smart-home operating environment for the M5Stack Tab5 (ESP32-P4), built on FreeRTOS
and LVGL. One touch panel combines a native Home Assistant dashboard, a baby monitor
with video and two-way audio, and BLE sensor monitoring for a cat's pressure mat and
tracker.

| | |
| --- | --- |
| <img alt="Home screen with the three apps Baby Monitor, HA and CatMat" src="https://github.com/user-attachments/assets/01794d18-cf56-4e82-b485-18b429af5852" /> | <img alt="Home Assistant dashboard with room tabs and the on-device editor" src="https://github.com/user-attachments/assets/0744ee97-ae6c-481b-a7cc-810118674257" /> |
| Home screen | Home Assistant dashboard with on-device editor |
| <img alt="Baby monitor view with live video, push-to-talk and frame rate" src="https://github.com/user-attachments/assets/76344272-6600-479e-a90e-29b8496e24bb" /> | <img alt="CatMat view with the pressure graph and alarm button" src="https://github.com/user-attachments/assets/1e9dc37d-7b92-448b-aa02-4b974506b825" /> |
| Baby monitor with push-to-talk | Pressure mat graph and alarm |

## Features

- **Home Assistant:** persistent WebSocket connection without REST polling, entity state cached in PSRAM, import of existing Lovelace dashboards into native LVGL widgets.
- **On-device dashboard editor:** drag-and-drop layout with snap-to-grid, folders and visibility conditions, atomic saves, JSON backup and restore through the local web portal.
- **Baby monitor:** MJPEG video with hardware scaling (PPA), PCM or AAC audio, push-to-talk with a voice processing chain (high-pass, low-pass, automatic gain).
- **BLE sensors:** pressure mat with moving average and tare, tracker scanning, local visual and audible alarms. An optional [USB BLE coprocessor](https://github.com/IamDiesel/T-Dongle-S3-bt-coprocessor) keeps BLE off the Wi-Fi radio.
- **Map widget:** trackers, zones and track history on OpenStreetMap tiles, cached in flash.
- **Setup:** captive portal, several stored Wi-Fi networks with priority and per-network static IP, Wi-Fi QR codes read with the built-in camera.

Full details (German): [docs/FEATURES.de.md](docs/FEATURES.de.md)

## Engineering highlights

Most of the hard work went into making the device survive real hardware and driver faults.
Each item has a write-up with the findings, what is proven and what is still open:

- **HangGuard:** the system task watchdog only covers core 0, while GUI and video decoder run on core 1. A guard task detects stalls, stores a short report in NVS and forces a coredump and restart.
- **PPA scaler hang:** a scaling job stalled at 800x450 but never at 1280x720. The geometry is now computed so that the last tile never falls below the DMA buffer size. This matches a hardware erratum described by Espressif; that it is the same fault is plausible but not proven.
- **JPEG header validation:** the IDF JPEG driver trusts length fields in the image. A bounded pre-check rejects corrupt frames; a host test with 400,000 randomly damaged headers shows about a third would otherwise run the parser out of bounds.
- **I2S start guard:** the driver waits for a hardware acknowledge without a timeout, which froze the device on roughly every third push-to-talk. A linker wrap (`--wrap=i2s_channel_enable`) adds a time-limited check.
- **Silent speaker after warm restart:** register dumps are identical in the good and the silent state. The workaround is a self-triggered power cycle of about 3 s, woken by the RTC minute alarm.
- **Display flicker and version pinning:** on newer Arduino cores the Tab5 panel flickers even with M5Stack's own examples ([M5GFX #185](https://github.com/m5stack/M5GFX/issues/185)). The second commit of this project already moves the platform from 55.03.35 to 54.03.21 to get around display flicker and Wi-Fi bugs. Platform, LVGL, M5GFX and M5Unified are pinned to exact versions since then. The price: later ESP-IDF fixes, such as the one for the PPA erratum, are out of reach and had to be worked around inside the project.
- **Session resume:** after an unplanned restart the baby monitor mode and view are restored, with protection against crash loops.

Write-ups (German): [docs/ENGINEERING_NOTES.de.md](docs/ENGINEERING_NOTES.de.md).
Performance and video pipeline notes: [`src/doc/performance.md`](src/doc/performance.md), [`src/doc/video_refactoring.md`](src/doc/video_refactoring.md).

## Tests

Logic that does not need the hardware is separated from drivers and tested on the PC
with AddressSanitizer and UBSan: Wi-Fi boot sequence, PPA geometry, JPEG header check,
I2S start guard (against stubbed registers), PCM resampler, voice processor, camera
exposure, display brightness and panel blit. The tests live in [`tools/tests/`](tools/tests);
the build command is in the header of each test file, for example:

```bash
g++ -std=gnu++17 -O1 -g -fsanitize=address,undefined -I src/media \
    tools/tests/ppa_geometry/test_ppa_geometry.cpp src/media/PpaGeometry.cpp -o /tmp/ppatest
/tmp/ppatest
```

## Hardware

- M5Stack Tab5 (ESP32-P4)
- Optional: IP camera or an old smartphone running the BabyCam app as video and audio source
- Optional: BLE pressure mat, see [catmat_gateway](https://github.com/IamDiesel/catmat_gateway)
- Optional: BLE tracker
- Optional: LilyGO T-Dongle S3 as BLE coprocessor, firmware in [T-Dongle-S3-bt-coprocessor](https://github.com/IamDiesel/T-Dongle-S3-bt-coprocessor)

## Build

The project builds with PlatformIO (Arduino framework on `pioarduino/platform-espressif32`).
All libraries are pinned to exact versions in `platformio.ini`.

1. Clone the repository: `git clone https://github.com/IamDiesel/Lela.git`
2. Open it in VS Code with the PlatformIO extension.
3. Copy `src/config/secrets_dummy.h` to `src/config/secrets.h` and enter your Home Assistant long-lived access token. `secrets.h` is git-ignored.
4. Once per machine, pin `click` for PlatformIO's esptool:
   `pip install "click==8.1.8"` in the PlatformIO Python environment.
5. Build and upload with PlatformIO.

On first start the device opens the Wi-Fi network `Lela-Setup` and a setup page at
`http://192.168.4.1`.

Details, workarounds and the web setup (German): [docs/BUILD_AND_SETUP.de.md](docs/BUILD_AND_SETUP.de.md)

## Naming

The project is called LeLa OS. Identifiers in code, the setup network (`Lela-Setup`) and
MQTT topics (`lela/…`) keep the spelling `Lela`.

## Licence

My own code in this repository is released under the [MIT Licence](LICENSE).
The following parts are **not** covered by it and keep their own licences:

| Part | Origin | Licence |
| --- | --- | --- |
| `lib/libhelix-aac` | Helix AAC decoder by RealNetworks, taken unchanged from ESP8266Audio | RPSL / RCSL, see the header of each file and `lib/libhelix-aac/README.md` |
| `lib/quirc` | QR code recognition by Daniel Beer | ISC, see `lib/quirc/README.md` |
| Sensor start sequence in `CameraTab5Sc202cs.h` | Espressif `esp_cam_sensor` | Apache-2.0 |
| Icon font `lela_icons.c` | Generated from Material Design Icons | Apache-2.0 (Pictogrammers Free License), see [MaterialDesign-Webfont](https://github.com/Templarian/MaterialDesign-Webfont) |

Libraries fetched by PlatformIO (LVGL, M5GFX, M5Unified, ArduinoJson and others) are not
part of this repository and come under their own licences. Map tiles are loaded from
OpenStreetMap; map data © OpenStreetMap contributors.
