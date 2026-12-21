#pragma once
// ==============================================================================
// GameMem - Arbeitsspeicher der Spiele erst bei Bedarf belegen
// ==============================================================================
// Regel: Ein Spiel holt sich seinen Speicher, wenn es laeuft - nicht beim
// Uebersetzen. Ein fest einkompiliertes Feld (static T feld[N]) liegt im
// internen SRAM und fehlt dort dauerhaft, auch wenn nie gespielt wird.
//
// Das interne SRAM ist der Engpass des Geraets: Der WLAN-Treiber braucht daraus
// zusammenhaengende DMA-Bloecke, sonst pausiert das Sicherheitsventil des
// Babyphones das Video. Am 20.12.2026 belegten die Spiele fest 65,7 KB davon;
// am Start waren nur noch 161 KB frei (14.12.: 266 KB), der Videostrom fiel aus.
//
// GameMem_NewPsram<T>(n) legt ein Feld im PSRAM an (dort sind ueber 20 MB frei)
// und initialisiert jedes Element wie ein statisches Feld (T()). Die Felder
// bleiben bis zum Neustart belegt und werden beim naechsten Spielstart
// wiederverwendet - so gibt es keine Fragen zur Lebensdauer, etwa wenn der
// Lautsprecher-Task noch aus einem Puffer spielt.
//
// Nicht fuer die innersten Schleifen des 3D-Renderers gedacht: der legt seine
// Bandpuffer selbst im internen SRAM an und gibt sie in release() zurueck.
// ==============================================================================

#include <esp_heap_caps.h>
#include <new>
#include <stddef.h>

// Feld mit `count` Elementen. PSRAM zuerst; reicht das wider Erwarten nicht,
// internes RAM (dann verhaelt sich das Spiel wie mit festen Feldern).
// nullptr nur, wenn beides scheitert - der Aufrufer startet das Spiel dann nicht.
template <typename T>
inline T* GameMem_NewPsram(size_t count) {
    const size_t bytes = count * sizeof(T);
    void* raw = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!raw) raw = heap_caps_malloc(bytes, MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
    if (!raw) return nullptr;

    T* items = static_cast<T*>(raw);
    for (size_t i = 0; i < count; i++) new (&items[i]) T();
    return items;
}

// Wie oben, aber nur beim ersten Aufruf: laesst ein schon angelegtes Feld stehen.
// Rueckgabe: true, wenn das Feld (jetzt) vorhanden ist.
template <typename T>
inline bool GameMem_Ensure(T*& field, size_t count) {
    if (!field) field = GameMem_NewPsram<T>(count);
    return field != nullptr;
}
