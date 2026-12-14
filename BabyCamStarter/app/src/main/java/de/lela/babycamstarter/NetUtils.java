package de.lela.babycamstarter;

import java.net.Inet4Address;
import java.net.Inet6Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.util.Collections;
import java.util.Enumeration;

/**
 * Network address utilities for local LAN access checks and IP display.
 */
public final class NetUtils {

    private NetUtils() {
    }

    /**
     * Returns the first active non-loopback IPv4 address, preferring wlan interfaces.
     */
    public static String getLocalIpv4Address() {
        String fallback = null;
        try {
            Enumeration<NetworkInterface> ifaces = NetworkInterface.getNetworkInterfaces();
            if (ifaces == null) {
                return "<keine WLAN-IP>";
            }
            for (NetworkInterface nif : Collections.list(ifaces)) {
                if (!nif.isUp() || nif.isLoopback() || nif.isVirtual()) {
                    continue;
                }
                String name = nif.getName() != null ? nif.getName() : "";
                boolean isWlan = name.startsWith("wlan");
                for (InetAddress addr : Collections.list(nif.getInetAddresses())) {
                    if (addr instanceof Inet4Address && !addr.isLoopbackAddress()) {
                        String host = addr.getHostAddress();
                        if (host == null) {
                            continue;
                        }
                        if (isWlan) {
                            return host;
                        }
                        if (fallback == null) {
                            fallback = host;
                        }
                    }
                }
            }
        } catch (Exception ignored) {
        }
        return fallback != null ? fallback : "<keine WLAN-IP>";
    }

    /**
     * Normalizes an InetAddress to a plain IP string without IPv6 scope IDs or v4-mapped prefix.
     */
    public static String normalizeIp(InetAddress addr) {
        if (addr == null) {
            return "";
        }
        String raw = addr.getHostAddress();
        if (raw == null) {
            return "";
        }
        int pct = raw.indexOf('%');
        if (pct >= 0) {
            raw = raw.substring(0, pct);
        }
        if (raw.startsWith("::ffff:")) {
            raw = raw.substring(7);
        }
        return raw;
    }

    /**
     * Returns true if the remote address belongs to loopback or a private/local subnet.
     */
    public static boolean isPrivateOrLoopback(InetAddress addr) {
        if (addr == null) {
            return false;
        }
        if (addr.isLoopbackAddress() || addr.isLinkLocalAddress() || addr.isSiteLocalAddress()) {
            return true;
        }
        byte[] bytes = addr.getAddress();
        if (bytes.length == 4) {
            int b0 = bytes[0] & 0xFF;
            int b1 = bytes[1] & 0xFF;
            if (b0 == 127 || b0 == 10) {
                return true;
            }
            if (b0 == 172 && b1 >= 16 && b1 <= 31) {
                return true;
            }
            if (b0 == 192 && b1 == 168) {
                return true;
            }
            return b0 == 169 && b1 == 254;
        }
        if (addr instanceof Inet6Address && bytes.length == 16) {
            int b0 = bytes[0] & 0xFF;
            // IPv6 ULA fc00::/7
            return (b0 & 0xFE) == 0xFC;
        }
        return false;
    }
}
