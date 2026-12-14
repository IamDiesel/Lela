package de.lela.babycamstarter;

import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * Launches BabyCam safely from background or UI with cooldown and screen wakeup.
 */
public final class BabyCamLauncher {

    public enum Result {
        OK,
        COOLDOWN_OK,
        NOT_INSTALLED,
        NO_OVERLAY_PERMISSION,
        ERROR
    }

    public static final long COOLDOWN_MS = 3000L;
    private static long sLastLaunchMonoMs = 0L;

    private BabyCamLauncher() {
    }

    public static boolean isBabyCamInstalled(Context context) {
        return getBabyCamVersion(context) != null;
    }

    public static String getBabyCamVersion(Context context) {
        try {
            PackageManager pm = context.getPackageManager();
            PackageInfo info = pm.getPackageInfo(Prefs.TARGET_PACKAGE, 0);
            return info.versionName != null ? info.versionName : String.valueOf(info.versionCode);
        } catch (PackageManager.NameNotFoundException e) {
            return null;
        } catch (Exception e) {
            return null;
        }
    }

    public static boolean needsOverlayPermission() {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q;
    }

    public static boolean canLaunchFromBackground(Context context) {
        return !needsOverlayPermission() || Settings.canDrawOverlays(context);
    }

    public static synchronized Result launch(Context context, String source) {
        Context app = context.getApplicationContext();
        PackageManager pm = app.getPackageManager();

        Intent launchIntent = pm.getLaunchIntentForPackage(Prefs.TARGET_PACKAGE);
        if (launchIntent == null) {
            recordEvent(app, source + " -> NOT_INSTALLED");
            return Result.NOT_INSTALLED;
        }

        if (!canLaunchFromBackground(app)) {
            recordEvent(app, source + " -> NO_OVERLAY_PERMISSION");
            return Result.NO_OVERLAY_PERMISSION;
        }

        long nowMono = android.os.SystemClock.elapsedRealtime();
        if (sLastLaunchMonoMs != 0L && (nowMono - sLastLaunchMonoMs) < COOLDOWN_MS) {
            recordEvent(app, source + " -> COOLDOWN_OK");
            return Result.COOLDOWN_OK;
        }

        wakeScreenBriefly(app);

        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
        try {
            app.startActivity(launchIntent);
            sLastLaunchMonoMs = nowMono;
            Prefs.setLastLaunchEpochMs(app, System.currentTimeMillis());
            recordEvent(app, source + " -> OK");
            return Result.OK;
        } catch (Exception e) {
            recordEvent(app, source + " -> ERROR: " + e.getClass().getSimpleName());
            return Result.ERROR;
        }
    }

    @SuppressWarnings("deprecation")
    private static void wakeScreenBriefly(Context app) {
        PowerManager powerManager = (PowerManager) app.getSystemService(Context.POWER_SERVICE);
        if (powerManager == null) {
            return;
        }
        try {
            int flags = PowerManager.SCREEN_BRIGHT_WAKE_LOCK
                    | PowerManager.ACQUIRE_CAUSES_WAKEUP
                    | PowerManager.ON_AFTER_RELEASE;
            PowerManager.WakeLock wl = powerManager.newWakeLock(flags, "BabyCamStarter:WakeLaunch");
            wl.setReferenceCounted(false);
            wl.acquire(5000L);
        } catch (Exception ignored) {
            try {
                PowerManager.WakeLock wl = powerManager.newWakeLock(
                        PowerManager.PARTIAL_WAKE_LOCK, "BabyCamStarter:PartialWakeLaunch");
                wl.setReferenceCounted(false);
                wl.acquire(3000L);
            } catch (Exception ignoredToo) {
            }
        }
    }

    private static void recordEvent(Context app, String message) {
        String ts = new SimpleDateFormat("HH:mm:ss", Locale.GERMANY).format(new Date());
        Prefs.setLastEvent(app, ts + " | " + message);
        StarterService.notifyStateChanged(app);
    }
}
