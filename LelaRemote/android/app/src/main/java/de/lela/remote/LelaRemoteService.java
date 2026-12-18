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

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InterfaceAddress;
import java.net.NetworkInterface;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.util.Enumeration;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;

public class LelaRemoteService extends Service {
    public static final String PREFS_NAME = "lela_remote_prefs";
    public static final String KEY_PORT = "port";
    public static final String KEY_TOKEN = "token";
    public static final String KEY_EDGE_MODE = "edge_mode";
    public static final String KEY_EDGE_AXES = "edge_axes";
    public static final String KEY_HOVER_FOCUS = "hover_focus";
    public static final String KEY_FOCUS_OK = "focus_ok";
    public static final String KEY_CANVAS_DPAD = "canvas_dpad";
    private static final int DISCOVERY_BEACON_PORT = 8766;
    public static final int PAIRING_WEB_PORT = 8767;
    private static final String CHANNEL_ID = "lela_remote_channel";
    private static volatile boolean sRunning = false;
    private static volatile LelaRemoteService sInstance = null;
    private static volatile LiveDiagListener sLiveListener = null;

    public interface LiveDiagListener {
        void onTapDiag(JSONObject diag);
        void onCalTel(JSONObject tel);
        void onWatchCfg(JSONObject cfg);
        void onWatchEvent(String eventLabel);
    }

    public static void setLiveDiagListener(LiveDiagListener l) {
        sLiveListener = l;
    }

    public static LelaRemoteService getInstance() {
        return sInstance;
    }

    private DatagramSocket socket;
    private ServerSocket webServer;
    private Thread thread;
    private Thread beaconThread;
    private Thread webThread;
    private PhilipsJointSpaceClient jsClient;
    private final ExecutorService watchTxExec = Executors.newSingleThreadExecutor();
    private volatile boolean loopRunning = false;
    private volatile String lastWatchIp = "";
    private volatile long lastWatchSeenMs = 0L;
    private volatile JSONObject lastWatchCfg = null;

    public static boolean isRunning() {
        return sRunning;
    }

    public String getLastWatchIp() { return lastWatchIp; }
    public long getLastWatchSeenMs() { return lastWatchSeenMs; }
    public JSONObject getLastWatchCfg() { return lastWatchCfg; }

    public void sendToWatch(String json) {
        String ip = lastWatchIp;
        if (ip == null || ip.isEmpty() || json == null || json.isEmpty()) return;
        watchTxExec.execute(() -> {
            DatagramSocket tx = null;
            try {
                tx = new DatagramSocket();
                byte[] b = json.getBytes(StandardCharsets.UTF_8);
                tx.send(new DatagramPacket(b, b.length, InetAddress.getByName(ip), DISCOVERY_BEACON_PORT));
            } catch (Throwable ignored) {
            } finally {
                if (tx != null) { try { tx.close(); } catch (Throwable ignored) {} }
            }
        });
    }

    public void requestWatchConfig() {
        sendToWatch("{\"c\":\"getcfg\"}");
    }

    public void sendCalMode(boolean on) {
        sendToWatch("{\"c\":\"calmode\",\"on\":" + (on ? 1 : 0) + "}");
    }

    public void sendCalibrationToWatch(JSONObject payload) {
        if (payload != null) sendToWatch(payload.toString());
    }

    public void sendConfigToWatch(JSONObject payload) {
        if (payload != null) sendToWatch(payload.toString());
    }

    public void dispatchTvKey(String keyName) {
        if (keyName == null || keyName.isEmpty()) return;
        LiveDiagListener live = sLiveListener;
        if (live != null) live.onWatchEvent("RAND: " + keyName.toUpperCase(Locale.US));
        if (jsClient != null && jsClient.isPaired() && jsClient.supportsKey(keyName)) {
            jsClient.sendKeyAsync(keyName);
            return;
        }
        LelaRemoteAccessibilityService acc = LelaRemoteAccessibilityService.getInstance();
        if (acc != null) acc.sendNamedKey(keyName);
    }

    public static boolean isTvKeysPaired(android.content.Context ctx) {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS_NAME, MODE_PRIVATE);
        return !sp.getString("js_user", "").isEmpty() && !sp.getString("js_pass", "").isEmpty();
    }

    @Override
    public void onCreate() {
        super.onCreate();
        sInstance = this;
        jsClient = new PhilipsJointSpaceClient(this);
        createNotificationChannel();
        startForeground(101, buildNotification());
        sRunning = true;
        startUdpThread();
        startPairingWebThread();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (!loopRunning) {
            startUdpThread();
            startPairingWebThread();
        }
        return START_STICKY;
    }

    @Override
    public void onDestroy() {
        sRunning = false;
        sInstance = null;
        loopRunning = false;
        if (socket != null) {
            try { socket.close(); } catch (Throwable ignored) {}
            socket = null;
        }
        if (webServer != null) {
            try { webServer.close(); } catch (Throwable ignored) {}
            webServer = null;
        }
        watchTxExec.shutdownNow();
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
            if (pkt.getAddress() != null) {
                lastWatchIp = pkt.getAddress().getHostAddress();
                lastWatchSeenMs = System.currentTimeMillis();
            }
            LiveDiagListener live = sLiveListener;
            if ("tapdiag".equals(cmd)) {
                if (live != null) live.onTapDiag(obj);
                return;
            }
            if ("caltel".equals(cmd)) {
                if (live != null) live.onCalTel(obj);
                return;
            }
            if ("wcfg".equals(cmd)) {
                lastWatchCfg = obj;
                if (live != null) live.onWatchCfg(obj);
                return;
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
            if ("key".equals(cmd)) {
                String k = obj.optString("n", "");
                if (live != null) live.onWatchEvent("TASTE: " + k.toUpperCase(Locale.US));
                if (jsClient != null && jsClient.isPaired() && jsClient.supportsKey(k)) {
                    jsClient.sendKeyAsync(k);
                    return;
                }
            }
            LelaRemoteAccessibilityService acc = LelaRemoteAccessibilityService.getInstance();
            if (acc == null) return;

            switch (cmd) {
                case "move":
                    acc.moveCursor(obj.optInt("dx", 0), obj.optInt("dy", 0));
                    break;
                case "click":
                    if (live != null) live.onWatchEvent(obj.optInt("b", 0) == 1 ? "R-KLICK / ZURÜCK" : "L-KLICK");
                    acc.clickCursor(obj.optInt("b", 0), obj.optInt("a", 0));
                    break;
                case "scroll":
                    if (live != null) {
                        int sdx = obj.optInt("dx", 0);
                        int sdy = obj.optInt("dy", 0);
                        live.onWatchEvent(sdy != 0 ? (sdy < 0 ? "SCROLL ↓" : "SCROLL ↑") : (sdx < 0 ? "SCROLL →" : "SCROLL ←"));
                    }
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

    private void startPairingWebThread() {
        if (webThread != null && webThread.isAlive()) return;
        webThread = new Thread(() -> {
            try {
                webServer = new ServerSocket(PAIRING_WEB_PORT);
                while (loopRunning && webServer != null && !webServer.isClosed()) {
                    Socket cli = webServer.accept();
                    handleWebClient(cli);
                }
            } catch (Throwable ignored) {
            }
        }, "LelaRemoteWebPair");
        webThread.setDaemon(true);
        webThread.start();
    }

    private void handleWebClient(Socket cli) {
        try (Socket s = cli) {
            s.setSoTimeout(4000);
            BufferedReader br = new BufferedReader(new InputStreamReader(s.getInputStream(), StandardCharsets.UTF_8));
            String reqLine = br.readLine();
            if (reqLine == null) return;
            String[] parts = reqLine.split(" ");
            String method = parts.length > 0 ? parts[0] : "GET";
            String pathAndQuery = parts.length > 1 ? parts[1] : "/";
            int contentLen = 0;
            String line;
            while ((line = br.readLine()) != null && !line.isEmpty()) {
                int idx = line.indexOf(':');
                if (idx > 0 && line.substring(0, idx).trim().equalsIgnoreCase("Content-Length")) {
                    try { contentLen = Integer.parseInt(line.substring(idx + 1).trim()); } catch (Throwable ignored) {}
                }
            }
            String body = "";
            if (contentLen > 0 && contentLen < 4096) {
                char[] cbuf = new char[contentLen];
                int read = 0;
                while (read < contentLen) {
                    int n = br.read(cbuf, read, contentLen - read);
                    if (n < 0) break;
                    read += n;
                }
                body = new String(cbuf, 0, read);
            }

            String path = pathAndQuery;
            String query = "";
            int qIdx = pathAndQuery.indexOf('?');
            if (qIdx >= 0) {
                path = pathAndQuery.substring(0, qIdx);
                query = pathAndQuery.substring(qIdx + 1);
            }

            String msg = "";
            boolean okMsg = true;
            if ("/pair/start".equals(path)) {
                try {
                    msg = jsClient.startPairing();
                } catch (Throwable t) {
                    okMsg = false;
                    msg = t.getMessage();
                }
                if ("json".equals(extractFormParam(query, "fmt"))) {
                    sendHttp(s, 200, "application/json; charset=utf-8",
                        "{\"ok\":" + okMsg + ",\"msg\":" + JSONObject.quote(msg) + "}");
                    return;
                }
            } else if ("/pair/finish".equals(path)) {
                String pin = extractFormParam(body.isEmpty() ? query : body, "pin");
                try {
                    msg = jsClient.finishPairing(pin);
                } catch (Throwable t) {
                    okMsg = false;
                    msg = t.getMessage();
                }
                if ("json".equals(extractFormParam(query, "fmt"))) {
                    sendHttp(s, 200, "application/json; charset=utf-8",
                        "{\"ok\":" + okMsg + ",\"paired\":" + jsClient.isPaired() + ",\"msg\":" + JSONObject.quote(msg) + "}");
                    return;
                }
            } else if ("/pair/clear".equals(path)) {
                jsClient.clearPairing();
                msg = "Kopplung gelöscht.";
            } else if ("/watch/refresh".equals(path)) {
                if (lastWatchIp.isEmpty()) {
                    okMsg = false;
                    msg = "Noch keine Watch verbunden – bitte App auf der Uhr öffnen.";
                } else {
                    requestWatchConfig();
                    try { Thread.sleep(350); } catch (InterruptedException ignored) {}
                    msg = "Watch-Konfiguration aktualisiert.";
                }
            } else if ("/watch/save".equals(path)) {
                if (lastWatchIp.isEmpty()) {
                    okMsg = false;
                    msg = "Keine Watch-IP bekannt – bitte App auf der Uhr öffnen.";
                } else {
                    String f = body.isEmpty() ? query : body;
                    try {
                        JSONObject cfg = new JSONObject();
                        cfg.put("c", "setcfg");
                        cfg.put("spd", parseIntSafe(extractFormParam(f, "spd"), 100));
                        cfg.put("invY", "1".equals(extractFormParam(f, "invY")) ? 1 : 0);
                        cfg.put("rw", "1".equals(extractFormParam(f, "rw")) ? 1 : 0);
                        cfg.put("pm", parseIntSafe(extractFormParam(f, "pm"), 1));
                        cfg.put("ps", parseIntSafe(extractFormParam(f, "ps"), 1));
                        cfg.put("arm", "1".equals(extractFormParam(f, "arm")) ? 1 : 0);
                        cfg.put("cl", "1".equals(extractFormParam(f, "cl")) ? 1 : 0);
                        cfg.put("pg", "1".equals(extractFormParam(f, "pg")) ? 1 : 0);
                        cfg.put("cm", parseIntSafe(extractFormParam(f, "cm"), 0));
                        cfg.put("ppm", parseIntSafe(extractFormParam(f, "ppm"), 0));
                        cfg.put("pym", parseIntSafe(extractFormParam(f, "pym"), 0));
                        JSONArray slots = new JSONArray();
                        for (int i = 0; i < 7; i++) {
                            slots.put(parseIntSafe(extractFormParam(f, "s" + i), 0));
                        }
                        cfg.put("slots", slots);
                        double th = parseDoubleSafe(extractFormParam(f, "th"), -1);
                        double thU = parseDoubleSafe(extractFormParam(f, "thU"), -1);
                        double rOff = parseDoubleSafe(extractFormParam(f, "rOff"), 0);
                        double pEnt = parseDoubleSafe(extractFormParam(f, "pEnt"), 18);
                        double pAuto = parseDoubleSafe(extractFormParam(f, "pAuto"), 33);
                        double yEnt = parseDoubleSafe(extractFormParam(f, "yEnt"), 11);
                        double yAuto = parseDoubleSafe(extractFormParam(f, "yAuto"), 23);
                        if (th > 0.02) cfg.put("th", th);
                        if (thU > 0.02) cfg.put("thU", thU);
                        cfg.put("rOff", rOff);
                        cfg.put("pEnt", pEnt);
                        cfg.put("pAuto", pAuto);
                        cfg.put("yEnt", yEnt);
                        cfg.put("yAuto", yAuto);
                        sendConfigToWatch(cfg);
                        try { Thread.sleep(250); } catch (InterruptedException ignored) {}
                        msg = "Einstellungen an Watch (" + lastWatchIp + ") gesendet!";
                    } catch (Throwable t) {
                        okMsg = false;
                        msg = "Fehler: " + t.getMessage();
                    }
                }
            } else if ("/tv/calib".equals(path)) {
                try {
                    Intent i = new Intent(this, CalibrationActivity.class);
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    startActivity(i);
                    msg = "Kalibrierungs-Assistent auf dem TV gestartet.";
                } catch (Throwable t) {
                    okMsg = false;
                    msg = "Konnte Assistent nicht starten: " + t.getMessage();
                }
            } else if ("/tv/edge".equals(path)) {
                String f = body.isEmpty() ? query : body;
                int em = Math.max(0, Math.min(2, parseIntSafe(extractFormParam(f, "em"), 1)));
                int ea = Math.max(0, Math.min(1, parseIntSafe(extractFormParam(f, "ea"), 0)));
                int hf = "1".equals(extractFormParam(f, "hf")) ? 1 : 0;
                int fok = "1".equals(extractFormParam(f, "fok")) ? 1 : 0;
                int cdp = "1".equals(extractFormParam(f, "cdp")) ? 1 : 0;
                getSharedPreferences(PREFS_NAME, MODE_PRIVATE).edit()
                    .putInt(KEY_EDGE_MODE, em)
                    .putInt(KEY_EDGE_AXES, ea)
                    .putInt(KEY_HOVER_FOCUS, hf)
                    .putInt(KEY_FOCUS_OK, fok)
                    .putInt(KEY_CANVAS_DPAD, cdp)
                    .apply();
                msg = "TV Maus- & Rand-Steuerung gespeichert.";
            } else if ("/test".equals(path)) {
                String k = extractFormParam(body.isEmpty() ? query : body, "k");
                try {
                    msg = "Test: " + jsClient.sendKeySync(k);
                } catch (Throwable t) {
                    okMsg = false;
                    msg = t.getMessage();
                }
                if ("json".equals(extractFormParam(query, "fmt"))) {
                    sendHttp(s, 200, "application/json; charset=utf-8",
                        "{\"ok\":" + okMsg + ",\"msg\":" + JSONObject.quote(msg) + "}");
                    return;
                }
            }

            String html = buildPairingHtml(msg, okMsg);
            sendHttp(s, 200, "text/html; charset=utf-8", html);
        } catch (Throwable ignored) {
        }
    }

    private String buildPairingHtml(String msg, boolean okMsg) {
        boolean paired = (jsClient != null && jsClient.isPaired());
        String statusBadge = paired
            ? "<span style='color:#4ade80;font-weight:bold'>GEKOPPELT (Hardware-Tasten aktiv)</span>"
            : "<span style='color:#fbbf24;font-weight:bold'>Noch nicht gekoppelt</span>";
        String banner = (msg != null && !msg.isEmpty())
            ? "<div style='padding:10px;border-radius:8px;margin:12px 0;background:" + (okMsg ? "#14532d" : "#7f1d1d") + "'>" + escapeHtml(msg) + "</div>"
            : "";

        JSONObject c = lastWatchCfg != null ? lastWatchCfg : new JSONObject();
        int spd = c.optInt("spd", 100);
        boolean invY = c.optInt("invY", 0) != 0;
        boolean rw = c.optInt("rw", 0) != 0;
        int pm = c.optInt("pm", 1);
        int ps = c.optInt("ps", 1);
        boolean arm = c.optInt("arm", 1) != 0;
        boolean cl = c.optInt("cl", 1) != 0;
        boolean pg = c.optInt("pg", 1) != 0;
        int cm = c.optInt("cm", 0);
        int ppm = c.optInt("ppm", 0);
        int pym = c.optInt("pym", 0);
        JSONArray slArr = c.optJSONArray("slots");
        int[] defSlots = { 5, 6, 9, 10, 7, 8, 6 };
        // Note: def SLOT_PALM_PINCH=1 -> OK(13)
        defSlots[1] = 13;
        int[] sl = new int[7];
        for (int i = 0; i < 7; i++) sl[i] = (slArr != null && i < slArr.length()) ? slArr.optInt(i, defSlots[i]) : defSlots[i];
        double th = c.optDouble("th", 0.13);
        double thU = c.optDouble("thU", 0.10);
        double rOff = c.optDouble("rOff", 0.0);
        double pEnt = c.optDouble("pEnt", 18.0);
        double pAuto = c.optDouble("pAuto", 33.0);
        double yEnt = c.optDouble("yEnt", 11.0);
        double yAuto = c.optDouble("yAuto", 23.0);

        String watchBadge = lastWatchIp.isEmpty()
            ? "<span style='color:#94a3b8'>Noch keine Watch verbunden</span>"
            : "<span style='color:#38bdf8'>" + escapeHtml(lastWatchIp) + "</span>";

        StringBuilder sb = new StringBuilder();
        sb.append("<!doctype html><html><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>")
          .append("<title>LelaRemote Steuerzentrale</title>")
          .append("<style>body{font-family:sans-serif;background:#0b1220;color:#f8fafc;max-width:520px;margin:18px auto;padding:0 14px}")
          .append(".card{background:#1e293b;padding:14px;border-radius:12px;margin-top:14px}")
          .append(".row{display:flex;justify-content:space-between;align-items:center;gap:8px;margin:8px 0}")
          .append("label{font-size:14px;color:#cbd5e1;flex:1}")
          .append("select,input[type=number],input[type=text]{background:#0f172a;color:#fff;border:1px solid #475569;border-radius:8px;padding:7px 9px;font-size:14px}")
          .append("input[type=number]{width:82px}")
          .append("button{font-size:15px;border-radius:8px;border:0;padding:9px 13px;background:#0284c7;color:#fff;cursor:pointer;margin:3px 3px 3px 0}")
          .append(".g{background:#16a34a}.p{background:#7e22ce}.r{background:#334155}</style></head><body>")
          .append("<h2>LelaRemote · TV & Watch Zentrale</h2>")
          .append("<p>TV-Tasten: ").append(statusBadge).append(" · Watch: ").append(watchBadge).append("</p>")
          .append(banner);

        // Karte 1: TV Kalibrierungs-Assistent
        sb.append("<div class='card'><b>TV-Kalibrierung & Zielscheiben-Test</b><br>")
          .append("<p style='font-size:13px;color:#94a3b8;margin:6px 0 10px'>Öffnet den 4-Schritt-Assistenten direkt auf dem Fernseher (Zielscheiben, Handkante/Oben-Pinch, Arm-Gesten-Radar, Live-Test).</p>")
          .append("<form method='post' action='/tv/calib' style='display:inline'><button class='p' type='submit'>Assistent am TV öffnen</button></form>")
          .append("<form method='post' action='/watch/refresh' style='display:inline'><button class='r' type='submit'>Daten von Watch laden</button></form>")
          .append("</div>");

        // Karte 2: Watch-Fernkonfiguration
        sb.append("<div class='card'><b>Watch-Einstellungen (Live-Sync)</b>")
          .append("<form method='post' action='/watch/save'>")
          .append("<div class='row'><label>Maus-Tempo (<span id='spdv'>").append(spd).append("</span>%)</label>")
          .append("<input type='range' name='spd' min='25' max='250' step='5' value='").append(spd).append("' oninput=\"document.getElementById('spdv').textContent=this.value\" style='flex:1'></div>")
          .append(selectRow("Krone", "cm", cm, new String[]{"Scroll Hoch/Runter","Lautstärke +/-","D-Pad Hoch/Runter","D-Pad Links/Rechts","Scroll Links/Rechts","Maus-Tempo","Aus"}))
          .append(selectRow("Handkante + Pinch", "s0", sl[0], ACTION_LABELS))
          .append(selectRow("Hand oben · 1× Pinch", "s1", sl[1], ACTION_LABELS))
          .append(selectRow("Hand oben · 2× Pinch", "s6", sl[6], ACTION_LABELS))
          .append(selectRow("Hoch/Runter Modus", "ppm", ppm, new String[]{"Einzel → Auto","Stufenlos"}))
          .append(selectRow("Arm hoch", "s2", sl[2], ACTION_LABELS))
          .append(selectRow("Arm runter", "s3", sl[3], ACTION_LABELS))
          .append(selectRow("Links/Rechts Modus", "pym", pym, new String[]{"Einzel → Auto","Stufenlos"}))
          .append(selectRow("Arm links", "s4", sl[4], ACTION_LABELS))
          .append(selectRow("Arm rechts", "s5", sl[5], ACTION_LABELS))
          .append(selectRow("Handfläche unten · Pinch", "pm", pm, new String[]{"Aus","1x Pinch","2x Pinch"}))
          .append(selectRow("Pinch-Stärke", "ps", ps, new String[]{"Leicht","Mittel","Stark"}))
          .append(checkRow("Hand oben Gesten aktiv", "pg", pg))
          .append(checkRow("Dreh-Clutch (Pause)", "cl", cl))
          .append(checkRow("Arm runter Pause", "arm", arm))
          .append(checkRow("Y-Achse umgekehrt", "invY", invY))
          .append(checkRow("Rechte Handgelenk-Seite", "rw", rw))
          .append("<details style='margin-top:8px'><summary style='cursor:pointer;color:#38bdf8;font-size:13px'>Feinwerte & Schwellen (g / Grad)</summary>")
          .append(numRow("Pinch Unten Schwelle (g)", "th", th, "0.005"))
          .append(numRow("Pinch Oben/Kante Schwelle (g)", "thU", thU, "0.005"))
          .append(numRow("Neutral-Roll-Offset (°)", "rOff", rOff, "0.5"))
          .append(numRow("Hoch/Runter Start (°)", "pEnt", pEnt, "1"))
          .append(numRow("Hoch/Runter Auto (°)", "pAuto", pAuto, "1"))
          .append(numRow("Links/Rechts Start (°)", "yEnt", yEnt, "1"))
          .append(numRow("Links/Rechts Auto (°)", "yAuto", yAuto, "1"))
          .append("</details><br>")
          .append("<button class='g' type='submit'>Auf Watch speichern</button></form></div>");

        // Karte 3: Smart TV Maus-, Fokus- & Bildschirmrand-Steuerung
        SharedPreferences edgeSp = getSharedPreferences(PREFS_NAME, MODE_PRIVATE);
        int edgeMode = edgeSp.getInt(KEY_EDGE_MODE, 1);
        int edgeAxes = edgeSp.getInt(KEY_EDGE_AXES, 0);
        boolean hoverFocusOn = edgeSp.getInt(KEY_HOVER_FOCUS, 1) != 0;
        boolean focusOkOn = edgeSp.getInt(KEY_FOCUS_OK, 1) != 0;
        boolean canvasDpadOn = edgeSp.getInt(KEY_CANVAS_DPAD, 1) != 0;
        String activeApp = LelaRemoteAccessibilityService.getActiveAppDebug();
        sb.append("<div class='card'><b>TV Maus, Fokus & Rand-Steuerung</b>")
          .append("<p style='font-size:12px;color:#38bdf8;margin:4px 0 8px'>Aktive TV-App: ").append(escapeHtml(activeApp)).append("</p>")
          .append("<form method='post' action='/tv/edge'>")
          .append(checkRow("Hover-Fokus (TV-Rahmen folgt Maus)", "hf", hoverFocusOn))
          .append(checkRow("Fokus + OK bei Mausklick", "fok", focusOkOn))
          .append(checkRow("Auto-Steuerkreuz in Netflix/YouTube", "cdp", canvasDpadOn))
          .append(selectRow("Rand-Aktion", "em", edgeMode, new String[]{"Aus","Pfeiltasten (D-Pad)","Scrollen"}))
          .append(selectRow("Aktive Ränder", "ea", edgeAxes, new String[]{"Alle 4 Ränder","Nur Oben & Unten"}))
          .append("<button class='g' type='submit'>TV-Steuerung speichern</button></form></div>");

        // Karte 4: Philips TV-Tasten & Kopplung
        sb.append("<div class='card'><b>Philips TV-Tasten & Test</b><br><br>")
          .append("<form method='post' action='/test' style='display:inline'>")
          .append("<button name='k' value='left'>← Links</button>")
          .append("<button name='k' value='up'>↑ Hoch</button>")
          .append("<button name='k' value='ok' class='g'>OK</button>")
          .append("<button name='k' value='down'>↓ Runter</button>")
          .append("<button name='k' value='right'>Rechts →</button>")
          .append("<button name='k' value='back' class='r'>Zurück</button></form>")
          .append("<details style='margin-top:10px'").append(paired ? "" : " open").append("><summary style='cursor:pointer;color:#94a3b8;font-size:13px'>TV-Kopplung (PIN)</summary><br>")
          .append("<form method='post' action='/pair/start' style='margin-bottom:8px'><button type='submit'>1. PIN am TV anfordern</button></form>")
          .append("<form method='post' action='/pair/finish'><input type='text' name='pin' placeholder='z.B. 1234' style='width:120px;margin-right:6px'>")
          .append("<button class='g' type='submit'>2. Koppeln</button></form></details></div>")
          .append("</body></html>");
        return sb.toString();
    }

    private static final String[] ACTION_LABELS = {
        "Aus", "Scroll runter", "Scroll hoch", "Lautstärke +", "Lautstärke −",
        "Zurück", "Home", "Links", "Rechts", "Hoch", "Runter",
        "Play/Pause", "Mute", "OK / Enter", "Rechtsklick"
    };

    private static String selectRow(String label, String name, int val, String[] opts) {
        StringBuilder sb = new StringBuilder("<div class='row'><label>").append(escapeHtml(label))
            .append("</label><select name='").append(name).append("'>");
        for (int i = 0; i < opts.length; i++) {
            sb.append("<option value='").append(i).append("'")
              .append(i == val ? " selected" : "").append(">")
              .append(escapeHtml(opts[i])).append("</option>");
        }
        sb.append("</select></div>");
        return sb.toString();
    }

    private static String checkRow(String label, String name, boolean checked) {
        return "<div class='row'><label>" + escapeHtml(label) + "</label>"
            + "<input type='checkbox' name='" + name + "' value='1'" + (checked ? " checked" : "") + " style='width:20px;height:20px'></div>";
    }

    private static String numRow(String label, String name, double val, String step) {
        return String.format(Locale.US,
            "<div class='row'><label>%s</label><input type='number' name='%s' step='%s' value='%.3f'></div>",
            escapeHtml(label), name, step, val);
    }

    private static int parseIntSafe(String s, int def) {
        try { return Integer.parseInt(s.trim()); } catch (Throwable t) { return def; }
    }

    private static double parseDoubleSafe(String s, double def) {
        try { return Double.parseDouble(s.trim().replace(',', '.')); } catch (Throwable t) { return def; }
    }

    private static String extractFormParam(String raw, String key) {
        if (raw == null || raw.isEmpty()) return "";
        for (String pair : raw.split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0 && pair.substring(0, eq).equals(key)) {
                try { return URLDecoder.decode(pair.substring(eq + 1), "UTF-8"); } catch (Throwable ignored) {}
            }
        }
        return "";
    }

    private static String escapeHtml(String s) {
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;");
    }

    private static void sendHttp(Socket s, int code, String contentType, String body) throws Exception {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        String hdr = "HTTP/1.1 " + code + " OK\r\n"
            + "Content-Type: " + contentType + "\r\n"
            + "Content-Length: " + bytes.length + "\r\n"
            + "Connection: close\r\n\r\n";
        OutputStream os = s.getOutputStream();
        os.write(hdr.getBytes(StandardCharsets.US_ASCII));
        os.write(bytes);
        os.flush();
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
