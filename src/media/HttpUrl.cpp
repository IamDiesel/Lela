// ==============================================================================
// HttpUrl - Implementierung (siehe HttpUrl.h)
// ==============================================================================
#include "HttpUrl.h"

#include <string.h>

namespace {

// Vergleicht den Anfang ohne Ruecksicht auf Gross-/Kleinschreibung.
bool startsWithNoCase(const char* text, const char* prefix) {
    for (; *prefix; text++, prefix++) {
        char c = *text;
        if (c >= 'A' && c <= 'Z') c = (char)(c - 'A' + 'a');
        if (c != *prefix) return false;
    }
    return true;
}

} // namespace

bool HttpUrl_Split(const char* url, HttpUrlParts* out) {
    static const char SCHEME[] = "http://";
    if (!url || !out || !startsWithNoCase(url, SCHEME)) return false;

    const char* host = url + (sizeof(SCHEME) - 1);

    // Der Rechner endet am Port, am Pfad, an den Parametern oder am Ende.
    const char* hostEnd = host;
    while (*hostEnd && *hostEnd != ':' && *hostEnd != '/' && *hostEnd != '?') {
        if (*hostEnd == '@' || *hostEnd == '[') return false;   // Benutzerteil, IPv6
        hostEnd++;
    }
    const size_t hostLen = (size_t)(hostEnd - host);
    if (hostLen == 0 || hostLen >= sizeof(out->host)) return false;
    memcpy(out->host, host, hostLen);
    out->host[hostLen] = '\0';

    // Port: nur Ziffern, 1..65535.
    const char* rest = hostEnd;
    out->port = 80;
    if (*rest == ':') {
        rest++;
        uint32_t port   = 0;
        int      digits = 0;
        while (*rest >= '0' && *rest <= '9') {
            port = port * 10 + (uint32_t)(*rest - '0');
            if (++digits > 5) return false;
            rest++;
        }
        if (digits == 0 || port == 0 || port > 65535) return false;
        if (*rest && *rest != '/' && *rest != '?') return false;
        out->port = (uint16_t)port;
    }

    // Pfad: fehlt er, gilt "/"; Parameter ohne Pfad bekommen ihn vorangestellt.
    const size_t restLen = strlen(rest);
    const bool   addRoot = (*rest != '/');
    if (restLen + (addRoot ? 1 : 0) >= sizeof(out->path)) return false;
    size_t at = 0;
    if (addRoot) out->path[at++] = '/';
    memcpy(out->path + at, rest, restLen);
    out->path[at + restLen] = '\0';
    return true;
}
