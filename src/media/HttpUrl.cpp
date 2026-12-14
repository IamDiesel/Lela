// ==============================================================================
// HttpUrl - Implementierung (siehe HttpUrl.h)
// ==============================================================================
#include "HttpUrl.h"

#include <string.h>

namespace {

bool startsWithNoCase(const char* text, const char* prefix) {
    for (; *prefix; text++, prefix++) {
        char c = *text;
        if (c >= 'A' && c <= 'Z') c = (char)(c - 'A' + 'a');
        if (c != *prefix) return false;
    }
    return true;
}

} // namespace

bool HttpUrl_IsHttps(const char* url) {
    return url && startsWithNoCase(url, "https://");
}

bool HttpUrl_BuildBasicAuth(const char* user, const char* pass, char* outHeader, size_t outLen) {
    static const char B64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    if (!user || !user[0] || !outHeader || outLen < 12) return false;
    if (!pass) pass = "";

    const size_t uLen = strlen(user);
    const size_t pLen = strlen(pass);
    const size_t rawLen = uLen + 1 + pLen;
    const size_t b64Len = ((rawLen + 2) / 3) * 4;
    if (6 + b64Len + 1 > outLen) return false;

    memcpy(outHeader, "Basic ", 6);
    size_t outIdx = 6;

    auto byteAt = [&](size_t idx) -> uint8_t {
        if (idx < uLen) return (uint8_t)user[idx];
        if (idx == uLen) return (uint8_t)':';
        return (uint8_t)pass[idx - uLen - 1];
    };

    for (size_t i = 0; i < rawLen; i += 3) {
        const uint32_t b0 = byteAt(i);
        const bool has1 = (i + 1) < rawLen;
        const bool has2 = (i + 2) < rawLen;
        const uint32_t b1 = has1 ? byteAt(i + 1) : 0;
        const uint32_t b2 = has2 ? byteAt(i + 2) : 0;
        const uint32_t triple = (b0 << 16) | (b1 << 8) | b2;

        outHeader[outIdx++] = B64[(triple >> 18) & 0x3F];
        outHeader[outIdx++] = B64[(triple >> 12) & 0x3F];
        outHeader[outIdx++] = has1 ? B64[(triple >> 6) & 0x3F] : '=';
        outHeader[outIdx++] = has2 ? B64[triple & 0x3F] : '=';
    }
    outHeader[outIdx] = '\0';
    return true;
}

bool HttpUrl_Split(const char* url, HttpUrlParts* out) {
    static const char SCHEME[] = "http://";
    if (!url || !out || !startsWithNoCase(url, SCHEME)) return false;

    out->user[0] = '\0';
    out->pass[0] = '\0';

    const char* auth = url + (sizeof(SCHEME) - 1);
    // Ende des Authority-Abschnitts suchen (vor '/' oder '?' oder String-Ende).
    const char* authEnd = auth;
    const char* atSign  = nullptr;
    while (*authEnd && *authEnd != '/' && *authEnd != '?') {
        if (*authEnd == '@') atSign = authEnd;
        authEnd++;
    }

    const char* host = auth;
    if (atSign) {
        // user[:pass]@ vor dem Hostnamen zerlegen.
        const char* colon = nullptr;
        for (const char* q = auth; q < atSign; q++) {
            if (*q == ':') { colon = q; break; }
        }
        const size_t uLen = colon ? (size_t)(colon - auth) : (size_t)(atSign - auth);
        if (uLen >= sizeof(out->user)) return false;
        memcpy(out->user, auth, uLen);
        out->user[uLen] = '\0';

        if (colon) {
            const size_t pLen = (size_t)(atSign - (colon + 1));
            if (pLen >= sizeof(out->pass)) return false;
            memcpy(out->pass, colon + 1, pLen);
            out->pass[pLen] = '\0';
        }
        host = atSign + 1;
    }

    // Der Rechner endet am Port, am Pfad, an den Parametern oder am Ende.
    const char* hostEnd = host;
    while (*hostEnd && *hostEnd != ':' && *hostEnd != '/' && *hostEnd != '?') {
        if (*hostEnd == '@' || *hostEnd == '[') return false;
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
