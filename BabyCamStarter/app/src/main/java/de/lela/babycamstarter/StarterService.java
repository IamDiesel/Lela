package de.lela.babycamstarter;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;

import java.io.IOException;

/**
 * Foreground service hosting the local HTTP trigger server.
 */
public final class StarterService extends Service {

    public static final String ACTION_START = "de.lela.babycamstarter.action.START";
    public static final String ACTION_STOP = "de.lela.babycamstarter.action.STOP";
    public static final String ACTION_RELOAD = "de.lela.babycamstarter.action.RELOAD";
    public static final String ACTION_BOOT_START = "de.lela.babycamstarter.action.BOOT_START";
    public static final String ACTION_STATE_CHANGED = "de.lela.babycamstarter.action.STATE_CHANGED";

    private static final int NOTIF_ID = 1001;

    private static volatile boolean sRunning = false;
    private static volatile int sBoundPort = Prefs.DEFAULT_PORT;
    private static volatile String sLastError = "";

    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private LocalHttpServer httpServer;
    private WifiManager.WifiLock wifiLock;

    public static boolean isRunning() {
        return sRunning;
    }

    public static int getBoundPort() {
        return sBoundPort;
    }

    public static String getLastError() {
        return sLastError;
    }

    public static void start(Context context, String action) {
        Intent intent = new Intent(context.getApplicationContext(), StarterService.class);
        intent.setAction(action);
        context.getApplicationContext().startForegroundService(intent);
    }

    public static void stop(Context context) {
        Intent intent = new Intent(context.getApplicationContext(), StarterService.class);
        context.getApplicationContext().stopService(intent);
    }

    public static void notifyStateChanged(Context context) {
        Intent broadcast = new Intent(ACTION_STATE_CHANGED);
        broadcast.setPackage(context.getPackageName());
        context.getApplicationContext().sendBroadcast(broadcast);
    }

    @Override
    public void onCreate() {
        super.onCreate();
        ensureNotificationChannel();
        acquireWifiLock();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String action = intent != null ? intent.getAction() : ACTION_START;

        if (ACTION_STOP.equals(action)) {
            stopServer();
            sRunning = false;
            sLastError = "";
            stopForeground(STOP_FOREGROUND_REMOVE);
            stopSelf();
            notifyStateChanged(this);
            return START_NOT_STICKY;
        }

        int targetPort = Prefs.getPort(this);
        enterForeground(buildNotification(targetPort, ""));

        boolean needRestart = httpServer == null
                || ACTION_RELOAD.equals(action)
                || httpServer.getPort() != targetPort;
        if (needRestart) {
            restartServer(targetPort);
        }

        if (ACTION_BOOT_START.equals(action) && Prefs.isLaunchBabyCamOnBoot(this)) {
            mainHandler.postDelayed(() -> BabyCamLauncher.launch(this, "Boot"), 3000L);
        }

        return START_STICKY;
    }

    @Override
    public void onDestroy() {
        mainHandler.removeCallbacksAndMessages(null);
        stopServer();
        releaseWifiLock();
        sRunning = false;
        notifyStateChanged(this);
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private void restartServer(int port) {
        stopServer();
        try {
            LocalHttpServer server = new LocalHttpServer(this, port);
            server.start();
            httpServer = server;
            sRunning = true;
            sBoundPort = port;
            sLastError = "";
        } catch (IOException e) {
            sRunning = false;
            sBoundPort = port;
            sLastError = e.getMessage() != null ? e.getMessage() : e.getClass().getSimpleName();
        }
        enterForeground(buildNotification(port, sLastError));
        notifyStateChanged(this);
    }

    private void stopServer() {
        if (httpServer != null) {
            httpServer.stop();
            httpServer = null;
        }
    }

    private void enterForeground(Notification notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE);
        } else {
            startForeground(NOTIF_ID, notification);
        }
    }

    private void ensureNotificationChannel() {
        NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) {
            return;
        }
        NotificationChannel channel = new NotificationChannel(
                getString(R.string.notif_channel_id),
                getString(R.string.notif_channel_name),
                NotificationManager.IMPORTANCE_LOW
        );
        channel.setShowBadge(false);
        nm.createNotificationChannel(channel);
    }

    private Notification buildNotification(int port, String error) {
        Intent openUi = new Intent(this, MainActivity.class);
        openUi.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        int piFlags = PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
        PendingIntent contentIntent = PendingIntent.getActivity(this, 0, openUi, piFlags);

        String text = (error == null || error.isEmpty())
                ? getString(R.string.notif_text_running, port)
                : getString(R.string.notif_text_error, port, error);

        return new Notification.Builder(this, getString(R.string.notif_channel_id))
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(getString(R.string.notif_title))
                .setContentText(text)
                .setOngoing(true)
                .setContentIntent(contentIntent)
                .build();
    }

    @SuppressWarnings("deprecation")
    private void acquireWifiLock() {
        WifiManager wm = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        if (wm == null) {
            return;
        }
        int mode = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
                ? WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                : WifiManager.WIFI_MODE_FULL_HIGH_PERF;
        try {
            wifiLock = wm.createWifiLock(mode, "BabyCamStarter:WifiLock");
            wifiLock.setReferenceCounted(false);
            wifiLock.acquire();
        } catch (Exception ignored) {
            wifiLock = null;
        }
    }

    private void releaseWifiLock() {
        if (wifiLock != null && wifiLock.isHeld()) {
            try {
                wifiLock.release();
            } catch (Exception ignored) {
            }
        }
        wifiLock = null;
    }
}
