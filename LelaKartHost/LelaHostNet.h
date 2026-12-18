#pragma once
// Portable POSIX Non-Blocking UDP Socket + LAN IP Helpers (Android & Linux)
#include <stddef.h>
#include <stdint.h>
#include <string>

namespace LelaHostNet {

bool open(uint16_t port);
void close();
bool isOpen();
bool send(const char* ipStr, uint16_t port, const char* data, size_t len);
int  recv(char* outBuf, size_t maxLen, char* outIp, size_t outIpLen, uint16_t* outPort);

std::string getLocalIp();
std::string getBroadcastIp();

} // namespace LelaHostNet
