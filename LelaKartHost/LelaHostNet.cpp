#include "LelaHostNet.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

namespace LelaHostNet {

static int s_fd = -1;

bool open(uint16_t port) {
    close();
    if (port == 0) return false;
    int fd = ::socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return false;

    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, sizeof(yes));

    int flags = fcntl(fd, F_GETFL, 0);
    if (flags >= 0) fcntl(fd, F_SETFL, flags | O_NONBLOCK);

    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    if (::bind(fd, (sockaddr*)&addr, sizeof(addr)) < 0) {
        ::close(fd);
        return false;
    }
    s_fd = fd;
    return true;
}

void close() {
    if (s_fd >= 0) {
        ::close(s_fd);
        s_fd = -1;
    }
}

bool isOpen() {
    return s_fd >= 0;
}

bool send(const char* ipStr, uint16_t port, const char* data, size_t len) {
    if (s_fd < 0 || !ipStr || !data || len == 0 || port == 0) return false;
    std::string targetIp = ipStr;
    if (targetIp == "broadcast") {
        targetIp = getBroadcastIp();
        if (targetIp.empty()) targetIp = "255.255.255.255";
    }
    sockaddr_in dst{};
    dst.sin_family = AF_INET;
    dst.sin_port = htons(port);
    if (inet_pton(AF_INET, targetIp.c_str(), &dst.sin_addr) != 1) return false;
    const ssize_t sent = ::sendto(s_fd, data, len, 0, (const sockaddr*)&dst, sizeof(dst));
    return sent == (ssize_t)len;
}

int recv(char* outBuf, size_t maxLen, char* outIp, size_t outIpLen, uint16_t* outPort) {
    if (s_fd < 0 || !outBuf || maxLen == 0) return 0;
    sockaddr_in src{};
    socklen_t slen = sizeof(src);
    const ssize_t n = ::recvfrom(s_fd, outBuf, maxLen, 0, (sockaddr*)&src, &slen);
    if (n <= 0) return 0;
    if (outIp && outIpLen > 0) {
        inet_ntop(AF_INET, &src.sin_addr, outIp, (socklen_t)outIpLen);
    }
    if (outPort) *outPort = ntohs(src.sin_port);
    return (int)n;
}

static void findLanAddrs(std::string& outIp, std::string& outBcast) {
    outIp.clear();
    outBcast.clear();
    struct ifaddrs* ifas = nullptr;
    if (getifaddrs(&ifas) == 0 && ifas) {
        std::string fallbackIp, fallbackBcast;
        for (struct ifaddrs* p = ifas; p; p = p->ifa_next) {
            if (!p->ifa_addr || p->ifa_addr->sa_family != AF_INET) continue;
            if ((p->ifa_flags & IFF_LOOPBACK) || !(p->ifa_flags & IFF_UP)) continue;
            const auto* sin = (const sockaddr_in*)p->ifa_addr;
            char buf[INET_ADDRSTRLEN] = {};
            if (!inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) continue;
            std::string bcast = "255.255.255.255";
            if (p->ifa_netmask) {
                const auto* msk = (const sockaddr_in*)p->ifa_netmask;
                struct in_addr b{};
                b.s_addr = sin->sin_addr.s_addr | (~msk->sin_addr.s_addr);
                char bbuf[INET_ADDRSTRLEN] = {};
                if (inet_ntop(AF_INET, &b, bbuf, sizeof(bbuf))) bcast = bbuf;
            }
            const bool isWifi = (p->ifa_name && strncmp(p->ifa_name, "wlan", 4) == 0);
            if (isWifi) {
                outIp = buf;
                outBcast = bcast;
                break;
            } else if (fallbackIp.empty()) {
                fallbackIp = buf;
                fallbackBcast = bcast;
            }
        }
        freeifaddrs(ifas);
        if (outIp.empty() && !fallbackIp.empty()) {
            outIp = fallbackIp;
            outBcast = fallbackBcast;
        }
    }
    if (outIp.empty()) {
        int s = ::socket(AF_INET, SOCK_DGRAM, 0);
        if (s >= 0) {
            sockaddr_in remote{};
            remote.sin_family = AF_INET;
            remote.sin_port = htons(53);
            inet_pton(AF_INET, "8.8.8.8", &remote.sin_addr);
            if (::connect(s, (sockaddr*)&remote, sizeof(remote)) == 0) {
                sockaddr_in local{};
                socklen_t lsz = sizeof(local);
                if (::getsockname(s, (sockaddr*)&local, &lsz) == 0) {
                    char buf[INET_ADDRSTRLEN] = {};
                    if (inet_ntop(AF_INET, &local.sin_addr, buf, sizeof(buf))) {
                        outIp = buf;
                    }
                }
            }
            ::close(s);
        }
    }
    if (outBcast.empty() && !outIp.empty()) {
        const size_t dot = outIp.rfind('.');
        if (dot != std::string::npos) outBcast = outIp.substr(0, dot) + ".255";
    }
}

std::string getLocalIp() {
    std::string ip, bcast;
    findLanAddrs(ip, bcast);
    return ip;
}

std::string getBroadcastIp() {
    std::string ip, bcast;
    findLanAddrs(ip, bcast);
    return bcast;
}

} // namespace LelaHostNet
