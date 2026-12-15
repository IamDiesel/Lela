package de.lela.remote;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.os.IBinder;

import org.json.JSONObject;

import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InterfaceAddress;
import java.net.NetworkInterface;
import java.nio.charset.StandardCharsets;
import java.util.Enumeration;

public class LelaRemoteService extends Service {
    public static final String PREFS_NAME = "lela_remote_prefs";
    public static final String KEY_PORT = "port";
    public static final String KEY_TOKEN = "token";
    private static final int DISCOVERY_BEACON_PORT = 8766;
    private static final String CHANNEL_ID = "lela_remote_channel";
    private static volatile boolean sRunning = false;

    private DatagramSocket socket;
    private Thread thread;
    private Thread beaconThread;
    private volatile boolean loopRunning = false;

    public static boolean isRunning() {
        return sRunning;
    }

    @Override
    public void onCreate() {
        super.onCreate();
        createNotificationChannel();
        startForeground(101, buildNotification());
        sRunning = true;
        startUdpThread();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (!loopRunning) {
            startUdpThread();
        }
        return START_STICKY;
    }

    @Override
    public void onDestroy() {
        sRunning = false;
        loopRunning = false;
        if (socket != null) {
            try { socket.close(); } catch (Throwable ignored) {}
            socket = null;
        }
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private void startUdpThread() {
        loopRunning = true;
        thread = new Thread(() -> {
            SharedPreferences sp = getSharedPreferences(PREFS_NAME, MODE_PRIVATE);
            int port = sp.getInt(KEY_PORT, 8765);
            try {
                socket = new DatagramSocket(port);
                socket.setBroadcast(true);
                byte[] buf = new byte[2048];
                while (loopRunning && !socket.isClosed()) {
                    DatagramPacket pkt = new DatagramPacket(buf, buf.length);
                    socket.receive(pkt);
                    String raw = new String(pkt.getData(), 0, pkt.getLength(), StandardCharsets.UTF_8);
                    handlePacket(raw, pkt);
                }
            } catch (Throwable ignored) {
            }
        }, "LelaRemoteUdp");
        thread.start();
        startBeaconThread();
    }

    private void startBeaconThread() {
        beaconThread = new Thread(() -> {
            while (loopRunning) {
                DatagramSocket bc = null;
                try {
                    SharedPreferences sp = getSharedPreferences(PREFS_NAME, MODE_PRIVATE);
                    int port = sp.getInt(KEY_PORT, 8765);
                    boolean hasTok = !sp.getString(KEY_TOKEN, "").isEmpty();
                    JSONObject b = new JSONObject();
                    b.put("c", "beacon");
                    b.put("os", "atv");
                    b.put("name", Build.MODEL != null ? Build.MODEL : "AndroidTV");
                    b.put("port", port);
                    b.put("auth", hasTok);
                    byte[] out = b.toString().getBytes(StandardCharsets.UTF_8);

                    bc = new DatagramSocket();
                    bc.setBroadcast(true);
                    boolean sentSpecific = false;
                    Enumeration<NetworkInterface> ifaces = NetworkInterface.getNetworkInterfaces();
                    while (ifaces != null && ifaces.hasMoreElements()) {
                        NetworkInterface ni = ifaces.nextElement();
                        if (!ni.isUp() || ni.isLoopback()) continue;
                        for (InterfaceAddress ia : ni.getInterfaceAddresses()) {
                            InetAddress addr = ia.getAddress();
                            InetAddress bcast = ia.getBroadcast();
                            if (addr instanceof Inet4Address && bcast != null) {
                                try {
                                    bc.send(new DatagramPacket(out, out.length, bcast, DISCOVERY_BEACON_PORT));
                                    sentSpecific = true;
                                } catch (Throwable ignored) {
                                }
                            }
                        }
                    }
                    if (!sentSpecific) {
                        try {
                            bc.send(new DatagramPacket(out, out.length,
                                    InetAddress.getByName("255.255.255.255"), DISCOVERY_BEACON_PORT));
                        } catch (Throwable ignored) {
                        }
                    }
                } catch (Throwable ignored) {
                } finally {
                    if (bc != null) {
                        try { bc.close(); } catch (Throwable ignored) {}
                    }
                }
                try {
                    Thread.sleep(3000);
                } catch (InterruptedException ignored) {
                    break;
                }
            }
        }, "LelaRemoteBeacon");
        beaconThread.start();
    }

    private void handlePacket(String raw, DatagramPacket pkt) {
        try {
            JSONObject obj = new JSONObject(raw);
            SharedPreferences sp = getSharedPreferences(PREFS_NAME, MODE_PRIVATE);
            String expectedTok = sp.getString(KEY_TOKEN, "");
            boolean hasTok = !expectedTok.isEmpty();
            String cmd = obj.optString("c", "");
            int port = sp.getInt(KEY_PORT, 8765);
            if ("ping".equals(cmd) && obj.optInt("discover", 0) == 1) {
                JSONObject pong = new JSONObject();
                pong.put("c", "pong");
                pong.put("os", "atv");
                pong.put("name", Build.MODEL != null ? Build.MODEL : "AndroidTV");
                pong.put("port", port);
                pong.put("auth", hasTok);
                byte[] out = pong.toString().getBytes(StandardCharsets.UTF_8);
                socket.send(new DatagramPacket(out, out.length, pkt.getAddress(), pkt.getPort()));
                return;
            }
            if (hasTok) {
                if (!expectedTok.equals(obj.optString("t", ""))) return;
            }
            if ("ping".equals(cmd)) {
                JSONObject pong = new JSONObject();
                pong.put("c", "pong");
                pong.put("os", "atv");
                pong.put("name", Build.MODEL != null ? Build.MODEL : "AndroidTV");
                pong.put("port", port);
                pong.put("auth", hasTok);
                byte[] out = pong.toString().getBytes(StandardCharsets.UTF_8);
                socket.send(new DatagramPacket(out, out.length, pkt.getAddress(), pkt.getPort()));
                return;
            }
            LelaRemoteAccessibilityService acc = LelaRemoteAccessibilityService.getInstance();
            if (acc == null) return;

            switch (cmd) {
                case "move":
                    acc.moveCursor(obj.optInt("dx", 0), obj.optInt("dy", 0));
                    break;
                case "click":
                    acc.clickCursor(obj.optInt("b", 0), obj.optInt("a", 0));
                    break;
                case "scroll":
                    acc.scrollAtCursor(obj.optInt("dx", 0), obj.optInt("dy", 0));
                    break;
                case "text":
                    acc.appendText(obj.optString("s", ""));
                    break;
                case "key":
                    acc.sendNamedKey(obj.optString("n", ""));
                    break;
                case "hid":
                    acc.handleHid(obj.optInt("m", 0), obj.optInt("k", 0));
                    break;
            }
        } catch (Throwable ignored) {
        }
    }

    private void createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel ch = new NotificationChannel(
                    CHANNEL_ID, "LelaRemote Hintergrunddienst", NotificationManager.IMPORTANCE_LOW);
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.createNotificationChannel(ch);
        }
    }

    private Notification buildNotification() {
        Intent i = new Intent(this, MainActivity.class);
        PendingIntent pi = PendingIntent.getActivity(this, 0, i, PendingIntent.FLAG_IMMUTABLE);
        return new Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("LelaRemote TV bereit")
                .setContentText("Empfängt Maus- und Fernbedienungssignale vom Tab5")
                .setSmallIcon(android.R.drawable.ic_menu_compass)
                .setContentIntent(pi)
                .setOngoing(true)
                .build();
    }
}
