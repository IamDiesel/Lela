#pragma once
// ==============================================================================
// HttpUrl - zerlegt eine http-Adresse in Rechner, Port und Pfad
// ==============================================================================
// Fuer Stellen, die eine Verbindung selbst aufbauen statt ueber HTTPClient
// (derzeit VideoFrameFetch). Bewusst schmal: nur "http://", Rechnername oder
// IPv4-Adresse, kein Benutzerteil, keine IPv6-Schreibweise in Klammern.
//
// Reines C++ ohne Abhaengigkeiten: auf dem PC testbar (siehe
// tools/tests/http_url).
// ==============================================================================

#include <stddef.h>
#include <stdint.h>

struct HttpUrlParts {
    char     host[64];    // Rechnername oder IPv4-Adresse
    uint16_t port;        // 80, wenn die Adresse keinen nennt
    char     path[192];   // Pfad samt Parametern, beginnt immer mit '/'
};

// Zerlegt "http://rechner[:port][/pfad][?parameter]".
// false bei anderem Schema, leerem Rechner, ungueltigem Port oder wenn ein
// Teil nicht in sein Feld passt; out ist dann unbestimmt.
bool HttpUrl_Split(const char* url, HttpUrlParts* out);
