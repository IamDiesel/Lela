#include "SdReadCache.h"

#include <diskio_impl.h>
#include <diskio_sdmmc.h>
#include <esp_heap_caps.h>
#include <freertos/FreeRTOS.h>
#include <freertos/semphr.h>
#include <string.h>

namespace SdReadCache {

static constexpr uint32_t SECTOR       = 512;
static constexpr uint32_t LINE_SECTORS = 16;                      // 8 KB je Zeile
static constexpr int      LINES        = 32;                      // 256 KB: Verzeichnis plus FAT
static constexpr uint32_t NO_LINE      = UINT32_MAX;

static sdmmc_card_t*     s_card = nullptr;
static SemaphoreHandle_t s_lock = nullptr;
static uint8_t*          s_data = nullptr;                        // nullptr = abgeschaltet
static uint32_t          s_line[LINES];                           // welche Zeile der Karte hier liegt
static uint32_t          s_used[LINES];                           // Zeitpunkt der letzten Nutzung
static uint32_t          s_clock = 0;

static void forgetAll() {
    for (int i = 0; i < LINES; i++) { s_line[i] = NO_LINE; s_used[i] = 0; }
}

//! Zeile suchen, sonst die am laengsten unbenutzte ersetzen. nullptr = nicht zwischenspeicherbar.
static const uint8_t* fetchLine(uint32_t line) {
    int victim = 0;
    for (int i = 0; i < LINES; i++) {
        if (s_line[i] == line) {
            s_used[i] = ++s_clock;
            return s_data + i * LINE_SECTORS * SECTOR;
        }
        if (s_used[i] < s_used[victim]) victim = i;
    }
    if ((uint64_t)(line + 1) * LINE_SECTORS > (uint64_t)s_card->csd.capacity) return nullptr;
    uint8_t* dst = s_data + victim * LINE_SECTORS * SECTOR;
    s_line[victim] = NO_LINE;
    if (sdmmc_read_sectors(s_card, dst, line * LINE_SECTORS, LINE_SECTORS) != ESP_OK) return nullptr;
    s_line[victim] = line;
    s_used[victim] = ++s_clock;
    return dst;
}

static DSTATUS diskInit(unsigned char)   { return 0; }
static DSTATUS diskStatus(unsigned char) { return 0; }

static DRESULT diskRead(unsigned char, unsigned char* buff, uint32_t sector, unsigned count) {
    if (count == 1) {
        xSemaphoreTake(s_lock, portMAX_DELAY);
        const uint8_t* line = s_data ? fetchLine(sector / LINE_SECTORS) : nullptr;
        if (line) memcpy(buff, line + (sector % LINE_SECTORS) * SECTOR, SECTOR);
        xSemaphoreGive(s_lock);
        if (line) return RES_OK;
    }
    return sdmmc_read_sectors(s_card, buff, sector, count) == ESP_OK ? RES_OK : RES_ERROR;
}

static DRESULT diskWrite(unsigned char, const unsigned char* buff, uint32_t sector, unsigned count) {
    // Erst schreiben, dann vergessen, beides unter der Sperre: sonst koennte dazwischen Altes geladen werden
    xSemaphoreTake(s_lock, portMAX_DELAY);
    const esp_err_t err = sdmmc_write_sectors(s_card, buff, sector, count);
    if (s_data) {
        const uint32_t first = sector / LINE_SECTORS, last = (sector + count - 1) / LINE_SECTORS;
        for (int i = 0; i < LINES; i++) {
            if (s_line[i] != NO_LINE && s_line[i] >= first && s_line[i] <= last) {
                s_line[i] = NO_LINE;
                s_used[i] = 0;
            }
        }
    }
    xSemaphoreGive(s_lock);
    return err == ESP_OK ? RES_OK : RES_ERROR;
}

static DRESULT diskIoctl(unsigned char, unsigned char cmd, void* buff) {
    switch (cmd) {
        case CTRL_SYNC:        return RES_OK;
        case GET_SECTOR_COUNT: *(DWORD*)buff = s_card->csd.capacity;    return RES_OK;
        case GET_SECTOR_SIZE:  *(WORD*)buff  = s_card->csd.sector_size; return RES_OK;
        default:               return RES_ERROR;
    }
}

void install(sdmmc_card_t* card) {
    if (!card || card->csd.sector_size != SECTOR) return;
    if (!s_lock) s_lock = xSemaphoreCreateMutex();
    const BYTE pdrv = ff_diskio_get_pdrv_card(card);
    if (!s_lock || pdrv == 0xFF) return;
    forgetAll();
    s_card = card;
    static const ff_diskio_impl_t impl = { diskInit, diskStatus, diskRead, diskWrite, diskIoctl };
    ff_diskio_register(pdrv, &impl);
}

void begin() {
    if (!s_lock || s_data) return;
    uint8_t* mem = (uint8_t*)heap_caps_aligned_alloc(128, LINES * LINE_SECTORS * SECTOR,
                                                     MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    xSemaphoreTake(s_lock, portMAX_DELAY);
    forgetAll();
    s_data = mem;
    xSemaphoreGive(s_lock);
}

void end() {
    if (!s_lock) return;
    xSemaphoreTake(s_lock, portMAX_DELAY);
    uint8_t* mem = s_data;
    s_data = nullptr;
    xSemaphoreGive(s_lock);
    heap_caps_free(mem);
}

}  // namespace SdReadCache
