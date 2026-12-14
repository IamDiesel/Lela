package de.lela.babycamstarter;

import android.content.Context;
import android.content.SharedPreferences;

import java.security.SecureRandom;

/**
 * Persistent preferences for BabyCam-Starter.
 */
public final class Prefs {

    public static final String TARGET_PACKAGE = "com.arjonasoftware.babycam";
    public static final int DEFAULT_PORT = 8082;
    public static final int MIN_PORT = 1024;
    public static final int MAX_PORT = 65535;

    private static final String PREFS_NAME = "babycam_starter_prefs";
    private static final String KEY_PORT = "port";
    private static final String KEY_TOKEN = "token";
    private static final String KEY_ALLOWED_IP = "allowed_ip";
    private static final String KEY_SERVICE_ENABLED = "service_enabled";
    private static final String KEY_AUTO_START_ON_BOOT = "auto_start_on_boot";
    private static final String KEY_LAUNCH_BABYCAM_ON_BOOT = "launch_babycam_on_boot";
    private static final String KEY_LAST_EVENT = "last_event";
    private static final String KEY_LAST_LAUNCH_MS = "last_launch_ms";

    private static final char[] HEX = "0123456789abcdef".toCharArray();
    private static final SecureRandom RANDOM = new SecureRandom();

    private Prefs() {
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
    }

    public static int getPort(Context context) {
        int port = prefs(context).getInt(KEY_PORT, DEFAULT_PORT);
        return (port >= MIN_PORT && port <= MAX_PORT) ? port : DEFAULT_PORT;
    }

    public static void setPort(Context context, int port) {
        if (port < MIN_PORT || port > MAX_PORT) {
            port = DEFAULT_PORT;
        }
        prefs(context).edit().putInt(KEY_PORT, port).apply();
    }

    public static synchronized String getToken(Context context) {
        SharedPreferences sp = prefs(context);
        if (!sp.contains(KEY_TOKEN)) {
            String generated = generateRandomToken();
            sp.edit().putString(KEY_TOKEN, generated).apply();
            return generated;
        }
        String value = sp.getString(KEY_TOKEN, "");
        return value != null ? value : "";
    }

    public static synchronized void setToken(Context context, String token) {
        prefs(context).edit().putString(KEY_TOKEN, token != null ? token.trim() : "").apply();
    }

    public static synchronized String regenerateToken(Context context) {
        String generated = generateRandomToken();
        prefs(context).edit().putString(KEY_TOKEN, generated).apply();
        return generated;
    }

    public static String getAllowedIp(Context context) {
        String value = prefs(context).getString(KEY_ALLOWED_IP, "");
        return value != null ? value.trim() : "";
    }

    public static void setAllowedIp(Context context, String ip) {
        prefs(context).edit().putString(KEY_ALLOWED_IP, ip != null ? ip.trim() : "").apply();
    }

    public static boolean isServiceEnabled(Context context) {
        return prefs(context).getBoolean(KEY_SERVICE_ENABLED, true);
    }

    public static void setServiceEnabled(Context context, boolean enabled) {
        prefs(context).edit().putBoolean(KEY_SERVICE_ENABLED, enabled).apply();
    }

    public static boolean isAutoStartOnBoot(Context context) {
        return prefs(context).getBoolean(KEY_AUTO_START_ON_BOOT, true);
    }

    public static void setAutoStartOnBoot(Context context, boolean enabled) {
        prefs(context).edit().putBoolean(KEY_AUTO_START_ON_BOOT, enabled).apply();
    }

    public static boolean isLaunchBabyCamOnBoot(Context context) {
        return prefs(context).getBoolean(KEY_LAUNCH_BABYCAM_ON_BOOT, false);
    }

    public static void setLaunchBabyCamOnBoot(Context context, boolean enabled) {
        prefs(context).edit().putBoolean(KEY_LAUNCH_BABYCAM_ON_BOOT, enabled).apply();
    }

    public static String getLastEvent(Context context) {
        String value = prefs(context).getString(KEY_LAST_EVENT, "Noch kein Aufruf");
        return value != null ? value : "";
    }

    public static void setLastEvent(Context context, String event) {
        prefs(context).edit().putString(KEY_LAST_EVENT, event != null ? event : "").apply();
    }

    public static long getLastLaunchEpochMs(Context context) {
        return prefs(context).getLong(KEY_LAST_LAUNCH_MS, 0L);
    }

    public static void setLastLaunchEpochMs(Context context, long epochMs) {
        prefs(context).edit().putLong(KEY_LAST_LAUNCH_MS, epochMs).apply();
    }

    private static String generateRandomToken() {
        byte[] bytes = new byte[16];
        RANDOM.nextBytes(bytes);
        char[] out = new char[bytes.length * 2];
        for (int i = 0; i < bytes.length; i++) {
            int v = bytes[i] & 0xFF;
            out[i * 2] = HEX[v >>> 4];
            out[i * 2 + 1] = HEX[v & 0x0F];
        }
        return new String(out);
    }
}
