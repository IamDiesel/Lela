// ==============================================================================
// PC-Test fuer media/HttpUrl
// ==============================================================================
// Bauen und starten (im Projektordner, Linux/WSL), Befehl in einer Zeile:
//   g++ -std=gnu++17 -O1 -g -fsanitize=address,undefined -I src/media
//       src/media/HttpUrl.cpp tools/tests/http_url/test_http_url.cpp -o /tmp/httpurltest
//   /tmp/httpurltest
//
// Prueft das Zerlegen gueltiger Adressen (mit/ohne Port, Pfad, Parameter) und
// das Ablehnen aller anderen (Schema, Port, Feldgrenzen).
// ==============================================================================
#include "HttpUrl.h"

#include <cstdio>
#include <cstring>
#include <string>

static int g_errors = 0;

#define CHECK(cond, ...) \
    do { if (!(cond)) { g_errors++; printf("FEHLER: " __VA_ARGS__); printf("\n"); } } while (0)

static void expectOk(const char* url, const char* host, uint16_t port, const char* path) {
    HttpUrlParts p;
    memset(&p, 0xAA, sizeof(p));
    const bool ok = HttpUrl_Split(url, &p);
    CHECK(ok, "abgelehnt: %s", url);
    if (!ok) return;
    CHECK(strcmp(p.host, host) == 0, "%s: Rechner '%s' statt '%s'", url, p.host, host);
    CHECK(p.port == port, "%s: Port %u statt %u", url, (unsigned)p.port, (unsigned)port);
    CHECK(strcmp(p.path, path) == 0, "%s: Pfad '%s' statt '%s'", url, p.path, path);
}

static void expectAuth(const char* url, const char* user, const char* pass,
                       const char* host, uint16_t port, const char* path) {
    HttpUrlParts p;
    memset(&p, 0xAA, sizeof(p));
    const bool ok = HttpUrl_Split(url, &p);
    CHECK(ok, "abgelehnt: %s", url);
    if (!ok) return;
    CHECK(strcmp(p.user, user) == 0, "%s: User '%s' statt '%s'", url, p.user, user);
    CHECK(strcmp(p.pass, pass) == 0, "%s: Pass '%s' statt '%s'", url, p.pass, pass);
    CHECK(strcmp(p.host, host) == 0, "%s: Rechner '%s' statt '%s'", url, p.host, host);
    CHECK(p.port == port, "%s: Port %u statt %u", url, (unsigned)p.port, (unsigned)port);
    CHECK(strcmp(p.path, path) == 0, "%s: Pfad '%s' statt '%s'", url, p.path, path);
}

static void expectFail(const char* url) {
    HttpUrlParts p;
    CHECK(!HttpUrl_Split(url, &p), "nicht abgelehnt: %s", url ? url : "(null)");
}

int main() {
    // --- Gueltig ----------------------------------------------------------------
    expectOk("http://192.168.2.86:8080/api-stream/v1/video?id=lela-os-stream&uuid=ab-cd&quality=50",
             "192.168.2.86", 8080, "/api-stream/v1/video?id=lela-os-stream&uuid=ab-cd&quality=50");
    expectOk("http://kamera.local/bild", "kamera.local", 80, "/bild");
    expectOk("http://192.168.49.1:8080", "192.168.49.1", 8080, "/");
    expectOk("http://192.168.49.1", "192.168.49.1", 80, "/");
    expectOk("HTTP://Host:1/", "Host", 1, "/");
    expectOk("http://host:65535/x", "host", 65535, "/x");
    expectOk("http://host?a=1", "host", 80, "/?a=1");
    expectOk("http://host:81?a=1", "host", 81, "/?a=1");
    expectAuth("http://user@host/", "user", "", "host", 80, "/");
    expectAuth("http://demo:secret@192.168.10.5:8899/mjpeg?q=1", "demo", "secret", "192.168.10.5", 8899, "/mjpeg?q=1");

    CHECK(HttpUrl_IsHttps("https://cam.local/"), "https lowercase");
    CHECK(HttpUrl_IsHttps("HTTPS://cam.local/"), "https uppercase");
    CHECK(!HttpUrl_IsHttps("http://cam.local/"), "http not https");

    char authHdr[64];
    CHECK(HttpUrl_BuildBasicAuth("demo", "secret", authHdr, sizeof(authHdr)), "BuildBasicAuth");
    CHECK(strcmp(authHdr, "Basic ZGVtbzpzZWNyZXQ=") == 0, "BasicAuth '%s'", authHdr);
    CHECK(!HttpUrl_BuildBasicAuth("", "secret", authHdr, sizeof(authHdr)), "empty user rejected");

    // --- Ungueltig --------------------------------------------------------------
    expectFail(nullptr);
    expectFail("");
    expectFail("https://host/");
    expectFail("host/pfad");
    expectFail("http://");
    expectFail("http:///pfad");
    expectFail("http://:8080/");
    expectFail("http://host:/");
    expectFail("http://host:0/");
    expectFail("http://host:65536/");
    expectFail("http://host:123456/");
    expectFail("http://host:80a/");
    expectFail("http://[::1]/");

    // --- Feldgrenzen ------------------------------------------------------------
    {
        HttpUrlParts p;
        const std::string hostFits(sizeof(p.host) - 1, 'h');
        const std::string hostLong(sizeof(p.host), 'h');
        expectOk(("http://" + hostFits + "/").c_str(), hostFits.c_str(), 80, "/");
        expectFail(("http://" + hostLong + "/").c_str());

        const std::string pathFits = "/" + std::string(sizeof(p.path) - 2, 'p');
        const std::string pathLong = "/" + std::string(sizeof(p.path) - 1, 'p');
        expectOk(("http://h" + pathFits).c_str(), "h", 80, pathFits.c_str());
        expectFail(("http://h" + pathLong).c_str());

        // Parameter ohne Pfad: der vorangestellte '/' zaehlt mit.
        const std::string queryFits = "?" + std::string(sizeof(p.path) - 3, 'q');
        const std::string queryLong = "?" + std::string(sizeof(p.path) - 2, 'q');
        expectOk(("http://h" + queryFits).c_str(), "h", 80, ("/" + queryFits).c_str());
        expectFail(("http://h" + queryLong).c_str());
    }

    printf("%d Fehler\n", g_errors);
    return g_errors ? 1 : 0;
}
