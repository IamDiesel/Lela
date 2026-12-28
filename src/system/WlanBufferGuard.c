// ==============================================================================
// WlanBufferGuard - WLAN-Puffer nehmen dem Rest nicht mehr das interne SRAM weg
// ==============================================================================
// Problem (gefunden am 28.12.2026 im WLAN-Rennen von Lola Kart):
//
// Das WLAN laeuft ueber den ESP32-C6 (ESP-Hosted, SDIO). Der Treiber holt sich
// fuer jedes Paket, das gerade unterwegs ist, einen Puffer von 1,6 KB aus dem
// DMA-faehigen SRAM und gibt ihn danach nur in seinen eigenen Vorrat zurueck,
// nie an den Heap. Nach einem Schwall von Paketen bleiben so ueber 40 KB
// dauerhaft weg. Im Spiel war danach nichts mehr frei, und der Treiber brach ab:
//
//     assert failed: sdio_rx_get_buffer sdio_drv.c:674 (*buf)
//
// Das ist die Stelle, an der er seinen Empfangspuffer vergroessert (bis dahin
// genuegte ihm ein kleinerer). Neuere ESP-Hosted-Fassungen verwerfen dort nur
// das Paket, die mitgelieferte Bibliothek startet das Geraet neu.
//
// Loesung:
//   1. Paketpuffer: nur die ersten WLAN_POOL_INTERNAL kommen aus dem SRAM, alle
//      weiteren aus dem PSRAM. Beim Empfang kopiert die CPU dort hinein.
//   2. Empfangspuffer (zwei Stueck): klein im SRAM, solange danach genug frei
//      bleibt, sonst PSRAM. Sie wachsen, wenn sich Pakete stauen, etwa waehrend
//      eine Strecke laedt, und schrumpfen nie wieder: gemessen 11 und 22 KB.
//      Die SDIO-Einheit des ESP32-P4 kann per DMA ins PSRAM schreiben
//      (SOC_SDMMC_PSRAM_DMA_CAPABLE), der Treiber gleicht den Cache ab. Die
//      Laenge ist immer ein Vielfaches von 512, passt also zu den Cache-Zeilen.
//
// Umleitung wie im Dma2dGuard ueber `-Wl,--wrap` (Schalter in platformio.ini).
// Der Empfangspuffer wird direkt mit heap_caps_aligned_alloc() geholt. Dessen
// Umleitung gilt fuer das ganze Programm, greift aber nur bei genau dieser
// Anfrage ein (Ausrichtung, Speicherart, Laenge und Task) und reicht alles
// andere unveraendert durch.
//
// Diese Datei ist bewusst C und nicht C++: `__wrap_...` muss C-Bindung haben.
// ==============================================================================

#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_heap_caps.h"

// Vorrat des Treibers, Aufbau wie in drivers/mempool/mempool.h. Die Datei selbst laesst sich nicht einbinden,
// weil ihr os_wrapper.h im Arduino-Paket fehlt. Gelesen werden nur `first` und `block_size`.
struct mempool {
    void*    first;        // erster freier Block, NULL = Vorrat leer
    void*    spinlock;
    uint32_t block_size;
};

// So viele Paketpuffer duerfen im SRAM liegen (je 1,6 KB). Im Ruhezustand
// braucht der Treiber zwei, im normalen Betrieb eine Handvoll.
#define WLAN_POOL_INTERNAL  6u

// Groessere Empfangspuffer kommen immer ins PSRAM
#define WLAN_RX_INTERNAL    (8u * 1024u)

// So viel DMA-faehiges SRAM muss nach dem Anlegen eines Empfangspuffers noch
// frei sein (Bildkopie und Ton brauchen zwischendurch kleine Stuecke).
#define WLAN_KEEP_FREE      (24u * 1024u)

#define WLAN_CAPS_SRAM      (MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA | MALLOC_CAP_8BIT)
#define WLAN_CAPS_PSRAM     (MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT)

// Task des Treibers, der den Empfangspuffer anlegt
#define WLAN_READ_TASK      "sdio_read"
#define SDIO_BLOCK          512u

#define CACHE_LINE          64u
#define ROUND_UP_LINE(n)    (((n) + CACHE_LINE - 1u) & ~(size_t)(CACHE_LINE - 1u))

static uint32_t s_poolInternal = 0;

void* __real_heap_caps_aligned_alloc(size_t alignment, size_t size, uint32_t caps);
void* __real_mempool_alloc(struct mempool* mp, int nbytes, int need_memset);

void* __wrap_mempool_alloc(struct mempool* mp, int nbytes, int need_memset) {
    if (!mp || nbytes < 0 || (uint32_t)nbytes > mp->block_size) return NULL;
    // Vorrat vorhanden: unveraendert dem Treiber ueberlassen. Holt ein anderer Task den letzten Block im selben
    // Augenblick weg, legt der Treiber einen im SRAM an; das ist selten und schadet nicht.
    if (mp->first) return __real_mempool_alloc(mp, nbytes, need_memset);
    if (__atomic_fetch_add(&s_poolInternal, 1, __ATOMIC_RELAXED) < WLAN_POOL_INTERNAL) {
        void* fast = __real_mempool_alloc(mp, nbytes, need_memset);
        if (fast) return fast;
    }
    // mempool_free() haengt den Block spaeter wie jeden anderen in den Vorrat ein
    void* block = __real_heap_caps_aligned_alloc(CACHE_LINE, ROUND_UP_LINE(mp->block_size), WLAN_CAPS_PSRAM);
    if (block && need_memset) memset(block, 0, (size_t)nbytes);
    return block;
}

// Fragt gerade der WLAN-Treiber nach seinem Empfangspuffer?
static bool isReceiveBuffer(size_t alignment, size_t size, uint32_t caps) {
    return caps == WLAN_CAPS_SRAM && alignment == CACHE_LINE && size >= SDIO_BLOCK && size % SDIO_BLOCK == 0 &&
           xTaskGetSchedulerState() == taskSCHEDULER_RUNNING && strcmp(pcTaskGetName(NULL), WLAN_READ_TASK) == 0;
}

void* __wrap_heap_caps_aligned_alloc(size_t alignment, size_t size, uint32_t caps) {
    if (!isReceiveBuffer(alignment, size, caps)) return __real_heap_caps_aligned_alloc(alignment, size, caps);
    void* buffer = NULL;
    if (size <= WLAN_RX_INTERNAL &&
        heap_caps_get_free_size(MALLOC_CAP_INTERNAL | MALLOC_CAP_DMA) >= size + WLAN_KEEP_FREE) {
        buffer = __real_heap_caps_aligned_alloc(alignment, size, caps);
    }
    return buffer ? buffer : __real_heap_caps_aligned_alloc(alignment, size, WLAN_CAPS_PSRAM);
}
