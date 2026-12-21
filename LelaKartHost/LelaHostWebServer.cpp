#include "LelaHostWebServer.h"
#include "LelaHostNet.h"

#include <algorithm>
#include <arpa/inet.h>
#include <atomic>
#include <chrono>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>

namespace LelaHostWebServer {

static constexpr uint16_t DISCOVERY_PORT = 42111;

static std::atomic<bool> s_running{false};
static std::thread       s_httpThread;
static std::thread       s_udpThread;
static int               s_listenFd = -1;
static int               s_udpFd    = -1;
static std::string       s_gamesRoot;
static std::string       s_deviceName;
static uint16_t          s_httpPort = 8080;
static Callbacks         s_cb;

static void mkdirs(const std::string& path) {
    std::string cur;
    for (size_t i = 0; i < path.size(); i++) {
        cur += path[i];
        if (path[i] == '/' || i + 1 == path.size()) {
            if (!cur.empty() && cur != "/") {
                mkdir(cur.c_str(), 0755);
            }
        }
    }
}

static std::string urlDecode(const std::string& s) {
    std::string out;
    out.reserve(s.size());
    for (size_t i = 0; i < s.size(); i++) {
        if (s[i] == '%' && i + 2 < s.size()) {
            char hex[3] = { s[i + 1], s[i + 2], 0 };
            char* endp = nullptr;
            long v = strtol(hex, &endp, 16);
            if (endp == hex + 2) {
                out += (char)v;
                i += 2;
                continue;
            }
        } else if (s[i] == '+') {
            out += ' ';
            continue;
        }
        out += s[i];
    }
    return out;
}

static std::string queryParam(const std::string& query, const std::string& key) {
    size_t pos = 0;
    while (pos < query.size()) {
        size_t amp = query.find('&', pos);
        if (amp == std::string::npos) amp = query.size();
        size_t eq = query.find('=', pos);
        if (eq != std::string::npos && eq < amp) {
            if (query.substr(pos, eq - pos) == key) {
                return urlDecode(query.substr(eq + 1, amp - eq - 1));
            }
        }
        pos = amp + 1;
    }
    return "";
}

static bool isSafeRelPath(const std::string& rel) {
    if (rel.empty() || rel[0] == '/' || rel[0] == '\\') return false;
    if (rel.find("..") != std::string::npos) return false;
    if (rel.find('\\') != std::string::npos) return false;
    return true;
}

static bool sendAll(int fd, const void* data, size_t len) {
    const uint8_t* p = (const uint8_t*)data;
    size_t sent = 0;
    while (sent < len) {
        ssize_t n = ::send(fd, p + sent, len - sent, 0);
        if (n <= 0) {
            if (errno == EINTR) continue;
            return false;
        }
        sent += (size_t)n;
    }
    return true;
}

static void sendHttp(int fd, int code, const char* status, const char* ctype,
                     const void* body, size_t bodyLen) {
    char hdr[512];
    int hlen = snprintf(hdr, sizeof(hdr),
        "HTTP/1.1 %d %s\r\n"
        "Content-Type: %s\r\n"
        "Content-Length: %zu\r\n"
        "Connection: close\r\n"
        "Access-Control-Allow-Origin: *\r\n\r\n",
        code, status, ctype, bodyLen);
    if (hlen > 0) sendAll(fd, hdr, (size_t)hlen);
    if (body && bodyLen > 0) sendAll(fd, body, bodyLen);
}

static void sendJson(int fd, int code, const std::string& json) {
    sendHttp(fd, code, (code == 200) ? "OK" : "Bad Request", "application/json", json.data(), json.size());
}

static std::string jsonEscape(const std::string& s) {
    std::string out;
    for (char c : s) {
        if (c == '"' || c == '\\') { out += '\\'; out += c; }
        else if (c == '\n') out += "\\n";
        else if ((unsigned char)c >= 0x20) out += c;
    }
    return out;
}

static bool extractMultipartFile(const std::string& hdrBlock, const std::string& body,
                                 std::string& outFileData, std::string& outFileName) {
    size_t bpos = hdrBlock.find("boundary=");
    if (bpos == std::string::npos) {
        size_t bpos2 = hdrBlock.find("Boundary=");
        bpos = bpos2;
    }
    if (bpos == std::string::npos) return false;
    bpos += 9;
    size_t bend = hdrBlock.find_first_of("\r\n;", bpos);
    std::string boundary = hdrBlock.substr(bpos, (bend == std::string::npos) ? std::string::npos : (bend - bpos));
    if (!boundary.empty() && boundary.front() == '"' && boundary.back() == '"') {
        boundary = boundary.substr(1, boundary.size() - 2);
    }
    std::string marker = "--" + boundary;
    size_t p0 = body.find(marker);
    if (p0 == std::string::npos) return false;
    size_t hdrStart = body.find("\r\n", p0);
    if (hdrStart == std::string::npos) return false;
    hdrStart += 2;
    size_t hdrEnd = body.find("\r\n\r\n", hdrStart);
    if (hdrEnd == std::string::npos) return false;
    std::string partHdr = body.substr(hdrStart, hdrEnd - hdrStart);
    size_t fnPos = partHdr.find("filename=\"");
    if (fnPos != std::string::npos) {
        fnPos += 10;
        size_t fnEnd = partHdr.find('"', fnPos);
        if (fnEnd != std::string::npos) outFileName = partHdr.substr(fnPos, fnEnd - fnPos);
    }
    size_t dataStart = hdrEnd + 4;
    size_t dataEnd = body.find("\r\n" + marker, dataStart);
    if (dataEnd == std::string::npos) dataEnd = body.find(marker, dataStart);
    if (dataEnd == std::string::npos || dataEnd < dataStart) return false;
    outFileData.assign(body.data() + dataStart, dataEnd - dataStart);
    return true;
}

static void handleClient(int cfd) {
    struct timeval tv{ 10, 0 };
    setsockopt(cfd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));

    std::string req;
    req.reserve(4096);
    char tmp[4096];
    size_t hdrEnd = std::string::npos;
    while (req.size() < 65536) {
        ssize_t n = ::recv(cfd, tmp, sizeof(tmp), 0);
        if (n <= 0) break;
        req.append(tmp, (size_t)n);
        hdrEnd = req.find("\r\n\r\n");
        if (hdrEnd != std::string::npos) break;
    }
    if (hdrEnd == std::string::npos) { ::close(cfd); return; }

    std::string hdrBlock = req.substr(0, hdrEnd);
    std::string body = req.substr(hdrEnd + 4);

    size_t clPos = hdrBlock.find("Content-Length:");
    if (clPos == std::string::npos) clPos = hdrBlock.find("content-length:");
    size_t contentLen = 0;
    if (clPos != std::string::npos) {
        contentLen = (size_t)strtoull(hdrBlock.c_str() + clPos + 15, nullptr, 10);
    }
    if (contentLen > 16u * 1024u * 1024u) {
        sendJson(cfd, 413, "{\"ok\":false,\"error\":\"too_large\"}");
        ::close(cfd);
        return;
    }
    while (body.size() < contentLen) {
        ssize_t n = ::recv(cfd, tmp, sizeof(tmp), 0);
        if (n <= 0) break;
        body.append(tmp, (size_t)n);
    }

    size_t sp1 = hdrBlock.find(' ');
    size_t sp2 = (sp1 != std::string::npos) ? hdrBlock.find(' ', sp1 + 1) : std::string::npos;
    if (sp1 == std::string::npos || sp2 == std::string::npos) { ::close(cfd); return; }
    std::string method = hdrBlock.substr(0, sp1);
    std::string target = hdrBlock.substr(sp1 + 1, sp2 - sp1 - 1);
    std::string path = target, query;
    size_t qm = target.find('?');
    if (qm != std::string::npos) {
        path = target.substr(0, qm);
        query = target.substr(qm + 1);
    }

    if (method == "GET" && path == "/") {
        StatusSnapshot st = s_cb.getStatus ? s_cb.getStatus() : StatusSnapshot{};
        char html[2048];
        snprintf(html, sizeof(html),
            "<!doctype html><html><head><meta charset='utf-8'><title>Lola-Kart WLAN Loader</title>"
            "<style>body{font-family:sans-serif;background:#0f172a;color:#e2e8f0;max-width:720px;margin:24px auto;padding:0 16px}"
            ".card{background:#1e293b;border:1px solid #334155;border-radius:10px;padding:16px;margin-bottom:16px}"
            "button{background:#f97316;color:#fff;border:0;padding:8px 16px;border-radius:6px;cursor:pointer;font-weight:bold}"
            "img{width:100%%;border-radius:8px;border:1px solid #475569}</style></head><body>"
            "<h2>Lola-Kart 3D · WLAN Loader (%s)</h2>"
            "<div class='card'><b>IP:</b> %s:%u &nbsp; <b>Spiel:</b> %s &nbsp; <b>FPS:</b> %.1f<br><b>HUD:</b> %s</div>"
            "<div class='card'><button onclick=\"fetch('/api/reload',{method:'POST'}).then(()=>location.reload())\">Spiel neu laden (Hot-Reload)</button> &nbsp; <a href='/screenshots' style='color:#38bdf8;font-weight:bold'>Gespeicherte Screenshots</a></div>"
            "<div class='card'><h3>Live-Screenshot</h3><img id='s' src='/api/screenshot?t=0'>"
            "<script>setInterval(()=>{document.getElementById('s').src='/api/screenshot?t='+Date.now()},2000)</script></div>"
            "</body></html>",
            st.deviceName.c_str(), st.ip.c_str(), (unsigned)s_httpPort,
            st.gameId.c_str(), st.fps, st.hud.c_str());
        sendHttp(cfd, 200, "OK", "text/html; charset=utf-8", html, strlen(html));
    } else if (method == "GET" && path == "/api/status") {
        StatusSnapshot st = s_cb.getStatus ? s_cb.getStatus() : StatusSnapshot{};
        char json[1024];
        snprintf(json, sizeof(json),
            "{\"ok\":true,\"device\":\"%s\",\"ip\":\"%s\",\"port\":%u,\"game\":\"%s\",\"fps\":%.1f,\"uptime_s\":%u,\"hud\":\"%s\"}",
            jsonEscape(st.deviceName).c_str(), jsonEscape(st.ip).c_str(), (unsigned)s_httpPort,
            jsonEscape(st.gameId).c_str(), st.fps, (unsigned)st.uptimeSec, jsonEscape(st.hud).c_str());
        sendJson(cfd, 200, json);
    } else if (method == "GET" && path == "/api/screenshot") {
        std::vector<uint8_t> bmp;
        if (s_cb.getScreenshotBmp && s_cb.getScreenshotBmp(bmp) && !bmp.empty()) {
            sendHttp(cfd, 200, "OK", "image/bmp", bmp.data(), bmp.size());
        } else {
            sendJson(cfd, 503, "{\"ok\":false,\"error\":\"no_frame\"}");
        }
    } else if (method == "GET" && path == "/screenshots") {
        std::string dirPath = s_gamesRoot + "/lola_kart/screenshots";
        std::string html =
            "<!doctype html><html><head><meta charset='utf-8'><title>Lola-Kart Screenshots</title>"
            "<style>body{font-family:sans-serif;background:#0f172a;color:#e2e8f0;max-width:960px;margin:24px auto;padding:0 16px}"
            ".grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:14px}"
            ".card{background:#1e293b;border:1px solid #334155;border-radius:10px;padding:10px}"
            "img{width:100%;border-radius:6px;display:block;margin-bottom:6px}"
            "a{color:#38bdf8;text-decoration:none}</style></head><body>"
            "<h2>Gespeicherte Screenshots</h2><p><a href='/'>&larr; Zurueck zum Loader</a></p><div class='grid'>";
        DIR* d = opendir(dirPath.c_str());
        int count = 0;
        if (d) {
            std::vector<std::string> names;
            struct dirent* ent;
            while ((ent = readdir(d)) != nullptr) {
                std::string n = ent->d_name;
                if (n.size() > 4 && n.compare(n.size() - 4, 4, ".bmp") == 0 && isSafeRelPath(n)) {
                    names.push_back(n);
                }
            }
            closedir(d);
            std::sort(names.begin(), names.end(), std::greater<std::string>());
            for (const auto& n : names) {
                html += "<div class='card'><a href='/screenshots/" + n + "' download='" + n + "'>"
                        "<img src='/screenshots/" + n + "'>" + n + "</a></div>";
                count++;
            }
        }
        if (count == 0) html += "<p>Noch keine Screenshots gespeichert.</p>";
        html += "</div></body></html>";
        sendHttp(cfd, 200, "OK", "text/html; charset=utf-8", html.data(), html.size());
    } else if (method == "GET" && path.rfind("/screenshots/", 0) == 0) {
        std::string name = path.substr(strlen("/screenshots/"));
        if (name.empty() || name.find('/') != std::string::npos || name.find('\\') != std::string::npos || !isSafeRelPath(name)) {
            sendJson(cfd, 400, "{\"ok\":false,\"error\":\"bad_name\"}");
        } else {
            std::string full = s_gamesRoot + "/lola_kart/screenshots/" + name;
            FILE* f = fopen(full.c_str(), "rb");
            if (!f) {
                sendJson(cfd, 404, "{\"ok\":false,\"error\":\"not_found\"}");
            } else {
                fseek(f, 0, SEEK_END);
                long sz = ftell(f);
                fseek(f, 0, SEEK_SET);
                if (sz > 0 && sz <= 16L * 1024L * 1024L) {
                    std::vector<uint8_t> buf((size_t)sz);
                    size_t rd = fread(buf.data(), 1, (size_t)sz, f);
                    fclose(f);
                    sendHttp(cfd, 200, "OK", "image/bmp", buf.data(), rd);
                } else {
                    fclose(f);
                    sendJson(cfd, 500, "{\"ok\":false,\"error\":\"bad_size\"}");
                }
            }
        }
    } else if (method == "POST" && path == "/api/reload") {
        if (s_cb.requestReload) s_cb.requestReload();
        sendJson(cfd, 200, "{\"ok\":true}");
    } else if (method == "POST" && path == "/api/input") {
        std::string xs = queryParam(query, "x");
        std::string ys = queryParam(query, "y");
        std::string btn = queryParam(query, "btn");
        std::string mss = queryParam(query, "ms");
        int x = xs.empty() ? -1 : atoi(xs.c_str());
        int y = ys.empty() ? -1 : atoi(ys.c_str());
        int ms = mss.empty() ? 150 : atoi(mss.c_str());
        if (ms < 20) ms = 20; if (ms > 3000) ms = 3000;
        if (s_cb.injectInput) s_cb.injectInput(x, y, btn, ms);
        sendJson(cfd, 200, "{\"ok\":true}");
    } else if (method == "POST" && path == "/api/games/upload") {
        std::string gid = queryParam(query, "id");
        if (gid.empty()) gid = "lola_kart";
        std::string rel = queryParam(query, "path");
        std::string fdata, fname;
        if (!extractMultipartFile(hdrBlock, body, fdata, fname)) {
            fdata = body; // fallback raw body
        }
        if (rel.empty()) rel = fname.empty() ? "main.lua" : fname;
        if (!isSafeRelPath(gid) || !isSafeRelPath(rel)) {
            sendJson(cfd, 400, "{\"ok\":false,\"error\":\"bad_path\"}");
        } else {
            std::string full = s_gamesRoot + "/" + gid + "/" + rel;
            size_t slash = full.rfind('/');
            if (slash != std::string::npos) mkdirs(full.substr(0, slash));
            std::string tmpPath = full + ".tmp";
            FILE* f = fopen(tmpPath.c_str(), "wb");
            if (!f) {
                sendJson(cfd, 500, "{\"ok\":false,\"error\":\"open_failed\"}");
            } else {
                fwrite(fdata.data(), 1, fdata.size(), f);
                fclose(f);
                rename(tmpPath.c_str(), full.c_str());
                char okJson[512];
                snprintf(okJson, sizeof(okJson), "{\"ok\":true,\"target\":\"sd\",\"path\":\"%s\",\"bytes\":%zu}",
                         jsonEscape(rel).c_str(), fdata.size());
                sendJson(cfd, 200, okJson);
            }
        }
    } else {
        sendJson(cfd, 404, "{\"ok\":false,\"error\":\"not_found\"}");
    }
    ::close(cfd);
}

static void httpLoop() {
    while (s_running.load()) {
        fd_set rfds;
        FD_ZERO(&rfds);
        FD_SET(s_listenFd, &rfds);
        struct timeval tv{ 0, 250000 };
        int rc = ::select(s_listenFd + 1, &rfds, nullptr, nullptr, &tv);
        if (rc > 0 && FD_ISSET(s_listenFd, &rfds)) {
            int cfd = ::accept(s_listenFd, nullptr, nullptr);
            if (cfd >= 0) handleClient(cfd);
        }
    }
}

static void udpBeaconLoop() {
    auto lastBeacon = std::chrono::steady_clock::now() - std::chrono::seconds(10);
    while (s_running.load()) {
        if (s_udpFd >= 0) {
            fd_set rfds;
            FD_ZERO(&rfds);
            FD_SET(s_udpFd, &rfds);
            struct timeval tv{ 0, 250000 };
            int rc = ::select(s_udpFd + 1, &rfds, nullptr, nullptr, &tv);
            char buf[256];
            sockaddr_in src{};
            socklen_t sl = sizeof(src);
            bool reply = false;
            if (rc > 0 && FD_ISSET(s_udpFd, &rfds)) {
                ssize_t n = ::recvfrom(s_udpFd, buf, sizeof(buf) - 1, 0, (sockaddr*)&src, &sl);
                if (n > 0) {
                    buf[n] = '\0';
                    if (strncmp(buf, "LELA_DISCOVER", 13) == 0) reply = true;
                }
            }
            auto now = std::chrono::steady_clock::now();
            if (reply || std::chrono::duration_cast<std::chrono::seconds>(now - lastBeacon).count() >= 3) {
                lastBeacon = now;
                std::string ip = LelaHostNet::getLocalIp();
                if (!ip.empty()) {
                    char msg[256];
                    int mlen = snprintf(msg, sizeof(msg), "LELA_HOST|%s|%s|%u|lola_kart",
                                        s_deviceName.c_str(), ip.c_str(), (unsigned)s_httpPort);
                    if (reply) {
                        ::sendto(s_udpFd, msg, (size_t)mlen, 0, (sockaddr*)&src, sl);
                    } else {
                        std::string bcast = LelaHostNet::getBroadcastIp();
                        if (bcast.empty()) bcast = "255.255.255.255";
                        sockaddr_in dst{};
                        dst.sin_family = AF_INET;
                        dst.sin_port = htons(DISCOVERY_PORT);
                        inet_pton(AF_INET, bcast.c_str(), &dst.sin_addr);
                        ::sendto(s_udpFd, msg, (size_t)mlen, 0, (sockaddr*)&dst, sizeof(dst));
                    }
                }
            }
        } else {
            std::this_thread::sleep_for(std::chrono::milliseconds(250));
        }
    }
}

bool start(const std::string& gamesRoot, const std::string& deviceName,
           uint16_t httpPort, const Callbacks& cb) {
    stop();
    s_gamesRoot  = gamesRoot;
    s_deviceName = deviceName;
    s_httpPort   = httpPort;
    s_cb         = cb;

    int lfd = ::socket(AF_INET, SOCK_STREAM, 0);
    if (lfd < 0) return false;
    int yes = 1;
    setsockopt(lfd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(httpPort);
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    if (::bind(lfd, (sockaddr*)&addr, sizeof(addr)) < 0 || ::listen(lfd, 8) < 0) {
        ::close(lfd);
        return false;
    }
    s_listenFd = lfd;

    int ufd = ::socket(AF_INET, SOCK_DGRAM, 0);
    if (ufd >= 0) {
        setsockopt(ufd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
        setsockopt(ufd, SOL_SOCKET, SO_BROADCAST, &yes, sizeof(yes));
        sockaddr_in uaddr{};
        uaddr.sin_family = AF_INET;
        uaddr.sin_port = htons(DISCOVERY_PORT);
        uaddr.sin_addr.s_addr = htonl(INADDR_ANY);
        if (::bind(ufd, (sockaddr*)&uaddr, sizeof(uaddr)) < 0) {
            ::close(ufd);
            ufd = -1;
        }
    }
    s_udpFd = ufd;

    s_running.store(true);
    s_httpThread = std::thread(httpLoop);
    s_udpThread  = std::thread(udpBeaconLoop);
    return true;
}

void stop() {
    s_running.store(false);
    if (s_httpThread.joinable()) s_httpThread.join();
    if (s_udpThread.joinable())  s_udpThread.join();
    if (s_listenFd >= 0) { ::close(s_listenFd); s_listenFd = -1; }
    if (s_udpFd >= 0)    { ::close(s_udpFd);    s_udpFd = -1; }
}

bool isRunning() {
    return s_running.load();
}

} // namespace LelaHostWebServer
