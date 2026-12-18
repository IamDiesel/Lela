package de.lela.remotewatch;

import android.content.Context;
import android.content.SharedPreferences;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.util.Log;
import org.json.JSONObject;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InterfaceAddress;
import java.net.NetworkInterface;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/**
 * UDP-Client & WLAN-Verwaltung fuer LelaRemote Wear OS.
 * Kompatibel mit LelaRemote.exe (Windows) und LelaRemote-AndroidTV.apk (Port 8765 / Beacon 8766).
 */
public final class WatchRemoteClient {
    public static final int DEFAULT_PORT = 8765;
    public static final int DISCOVERY_PORT = 8766;
    public static final String EXTRA_PREFER_OS = "prefer_os";

    private static final String TAG = "LelaWatchNet";
    private static final String PREFS = "lela_watch_net";

    public static final class Peer {
        public String name;
        public String ip;
        public int port;
        public String os;
        public long lastSeenMs;
        public boolean live;
    }

    public interface Listener {
        void onPeersChanged();
        void onCalExtendedReceived(JSONObject cal);
        void onRemoteConfigReceived(JSONObject cfg);
        void onConfigRequested();
        void onCalModeChanged(boolean on);
        void onWifiState(boolean ready);
    }

    private final Context ctx;
    private final Listener listener;
    private final HandlerThread sendThread;
    private final Handler sendHandler;
    private final ConnectivityManager cm;

    private final List<Peer> peers = new ArrayList<>();
    private int selectedIdx = -1;
    private volatile String preferredIp = "";
    private volatile String preferredOs = "";

    private volatile boolean rxRunning = false;
    private DatagramSocket rxSock;
    private Thread rxThread;
    private DatagramSocket txSock;

    private boolean wifiRequested = false;
    private volatile boolean wifiReady = false;

    private final ConnectivityManager.NetworkCallback wifiCb = new ConnectivityManager.NetworkCallback() {
        @Override
        public void onAvailable(Network network) {
            cm.bindProcessToNetwork(network);
            wifiReady = true;
            sendHandler.post(() -> {
                try { if (txSock != null) txSock.close(); } catch (Exception ignored) {}
                txSock = null;
            });
            listener.onWifiState(true);
            discover();
            ping();
        }

        @Override
        public void onLost(Network network) {
            cm.bindProcessToNetwork(null);
            wifiReady = false;
            listener.onWifiState(false);
        }
    };

    public WatchRemoteClient(Context appContext, Listener listener) {
        this.ctx = appContext.getApplicationContext();
        this.listener = listener;
        this.cm = (ConnectivityManager) ctx.getSystemService(Context.CONNECTIVITY_SERVICE);
        this.preferredIp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("lastIp", "");
        restoreSavedPeers();
        this.sendThread = new HandlerThread("LelaWatchTx");
        this.sendThread.start();
        this.sendHandler = new Handler(sendThread.getLooper());
    }

    private synchronized void restoreSavedPeers() {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        addSavedPeerIfValid(sp.getString("lastIp", ""), sp.getString("lastName", ""),
                sp.getString("lastOs", "win"), sp.getInt("lastPort", DEFAULT_PORT));
        addSavedPeerIfValid(sp.getString("lastTvIp", ""), sp.getString("lastTvName", ""),
                "atv", sp.getInt("lastTvPort", DEFAULT_PORT));
        addSavedPeerIfValid(sp.getString("lastPcIp", ""), sp.getString("lastPcName", ""),
                "win", sp.getInt("lastPcPort", DEFAULT_PORT));
        if (!peers.isEmpty() && selectedIdx < 0) {
            selectedIdx = 0;
            preferredIp = peers.get(0).ip;
        }
    }

    private void addSavedPeerIfValid(String ip, String name, String os, int port) {
        if (ip == null || ip.isEmpty()) return;
        for (Peer p : peers) {
            if (ip.equals(p.ip)) return;
        }
        Peer p = new Peer();
        p.ip = ip;
        p.name = (name != null && !name.isEmpty()) ? name : ip;
        p.os = (os != null && !os.isEmpty()) ? os : "win";
        p.port = (port > 0 && port <= 65535) ? port : DEFAULT_PORT;
        p.lastSeenMs = 0L;
        p.live = false;
        peers.add(p);
    }

    public void start() {
        requestWifi();
        startRx();
        ping();
        discover();
    }

    public void stop() {
        stopRx();
        releaseWifi();
    }

    public void destroy() {
        stop();
        sendThread.quitSafely();
    }

    public synchronized Peer getSelectedPeer() {
        if (selectedIdx >= 0 && selectedIdx < peers.size()) {
            Peer p = peers.get(selectedIdx);
            Peer copy = new Peer();
            copy.name = p.name; copy.ip = p.ip; copy.port = p.port;
            copy.os = p.os; copy.lastSeenMs = p.lastSeenMs; copy.live = p.live;
            return copy;
        }
        return null;
    }

    public synchronized int getPeerCount() {
        return peers.size();
    }

    public synchronized void cyclePeer() {
        if (peers.isEmpty()) {
            discover();
            return;
        }
        selectedIdx = (selectedIdx + 1) % peers.size();
        Peer sel = peers.get(selectedIdx);
        preferredOs = "";
        preferredIp = sel.ip;
        persistSelectedPeer(sel);
        ping();
        listener.onPeersChanged();
    }

    public synchronized void setPreferredOs(String os) {
        if (os == null || os.isEmpty()) return;
        preferredOs = os;
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String savedIp = "atv".equals(os) ? sp.getString("lastTvIp", "") : sp.getString("lastPcIp", "");
        String savedName = "atv".equals(os) ? sp.getString("lastTvName", "") : sp.getString("lastPcName", "");
        int savedPort = "atv".equals(os) ? sp.getInt("lastTvPort", DEFAULT_PORT) : sp.getInt("lastPcPort", DEFAULT_PORT);
        if (!savedIp.isEmpty()) {
            preferredIp = savedIp;
            addSavedPeerIfValid(savedIp, savedName, os, savedPort);
        }
        for (int i = 0; i < peers.size(); i++) {
            Peer p = peers.get(i);
            if (os.equals(p.os)) {
                selectedIdx = i;
                preferredIp = p.ip;
                persistSelectedPeer(p);
                ping();
                listener.onPeersChanged();
                return;
            }
        }
        discover();
    }

    private void persistSelectedPeer(Peer p) {
        if (p == null || p.ip == null || p.ip.isEmpty()) return;
        SharedPreferences.Editor ed = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("lastIp", p.ip)
            .putString("lastName", p.name != null ? p.name : p.ip)
            .putString("lastOs", p.os != null ? p.os : "win")
            .putInt("lastPort", p.port > 0 ? p.port : DEFAULT_PORT);
        if ("atv".equals(p.os)) {
            ed.putString("lastTvIp", p.ip)
              .putString("lastTvName", p.name != null ? p.name : p.ip)
              .putInt("lastTvPort", p.port > 0 ? p.port : DEFAULT_PORT);
        } else if ("win".equals(p.os)) {
            ed.putString("lastPcIp", p.ip)
              .putString("lastPcName", p.name != null ? p.name : p.ip)
              .putInt("lastPcPort", p.port > 0 ? p.port : DEFAULT_PORT);
        }
        ed.apply();
        LelaComplicationService.requestUpdate(ctx);
        LelaRemoteTileService.requestUpdate(ctx);
    }

    public static String getLastTargetShort(Context ctx) {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String os = sp.getString("lastOs", "");
        if ("atv".equals(os)) return "TV";
        if ("win".equals(os)) return "PC";
        return "Remote";
    }

    public static String getLastTargetDisplay(Context ctx) {
        SharedPreferences sp = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String ip = sp.getString("lastIp", "");
        if (ip.isEmpty()) return "Air-Mouse bereit";
        String os = sp.getString("lastOs", "");
        String prefix = "atv".equals(os) ? "TV" : ("win".equals(os) ? "PC" : "");
        String name = sp.getString("lastName", ip);
        String full = prefix.isEmpty() ? name : (prefix + " · " + name);
        return (full.length() > 16) ? full.substring(0, 15) + "…" : full;
    }

    public static void sendQuickKey(Context ctx, String keyName) {
        sendQuickKey(ctx, keyName, false);
    }

    public static void sendQuickKey(Context ctx, String keyName, boolean preferTv) {
        if (ctx == null || keyName == null || keyName.isEmpty()) return;
        final Context appCtx = ctx.getApplicationContext();
        SharedPreferences sp = appCtx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String ip = "";
        int port = DEFAULT_PORT;
        if (preferTv) {
            ip = sp.getString("lastTvIp", "");
            port = sp.getInt("lastTvPort", DEFAULT_PORT);
        }
        if (ip.isEmpty()) {
            ip = sp.getString("lastIp", "");
            port = sp.getInt("lastPort", DEFAULT_PORT);
        }
        if (ip.isEmpty()) {
            ip = sp.getString("lastTvIp", "");
            port = sp.getInt("lastTvPort", DEFAULT_PORT);
        }
        if (ip.isEmpty()) {
            ip = sp.getString("lastPcIp", "");
            port = sp.getInt("lastPcPort", DEFAULT_PORT);
        }
        if (ip.isEmpty()) return;

        try {
            Vibrator vib = (Vibrator) appCtx.getSystemService(Context.VIBRATOR_SERVICE);
            if (vib != null && vib.hasVibrator()) {
                vib.vibrate(VibrationEffect.createOneShot(15, 160));
            }
        } catch (Throwable ignored) {}

        final String targetIp = ip;
        final int targetPort = (port > 0 && port <= 65535) ? port : DEFAULT_PORT;
        final String payload = "{\"c\":\"key\",\"n\":\"" + keyName + "\"}";
        Thread t = new Thread(() -> {
            DatagramSocket sock = null;
            try {
                sock = new DatagramSocket();
                ConnectivityManager cm = (ConnectivityManager) appCtx.getSystemService(Context.CONNECTIVITY_SERVICE);
                if (cm != null) {
                    for (Network net : cm.getAllNetworks()) {
                        NetworkCapabilities nc = cm.getNetworkCapabilities(net);
                        if (nc != null && nc.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                            try { net.bindSocket(sock); } catch (Exception ignored) {}
                            break;
                        }
                    }
                }
                byte[] data = payload.getBytes(StandardCharsets.UTF_8);
                InetAddress addr = InetAddress.getByName(targetIp);
                sock.send(new DatagramPacket(data, data.length, addr, targetPort));
            } catch (Exception e) {
                Log.w(TAG, "sendQuickKey err: " + e.getMessage());
            } finally {
                if (sock != null) {
                    try { sock.close(); } catch (Exception ignored) {}
                }
            }
        }, "LelaWatchQuickKey");
        t.setDaemon(true);
        t.start();
    }

    public boolean isWifiReady() {
        return wifiReady;
    }

    public void discover() {
        sendHandler.post(() -> {
            try {
                if (txSock == null || txSock.isClosed()) {
                    txSock = new DatagramSocket();
                    txSock.setBroadcast(true);
                }
                byte[] data = "{\"c\":\"ping\",\"discover\":1}".getBytes(StandardCharsets.UTF_8);
                for (NetworkInterface ni : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                    if (!ni.isUp() || ni.isLoopback()) continue;
                    for (InterfaceAddress ia : ni.getInterfaceAddresses()) {
                        InetAddress bc = ia.getBroadcast();
                        if (bc instanceof Inet4Address) {
                            txSock.send(new DatagramPacket(data, data.length, bc, DEFAULT_PORT));
                        }
                    }
                }
                txSock.send(new DatagramPacket(data, data.length, InetAddress.getByName("255.255.255.255"), DEFAULT_PORT));
            } catch (Exception e) {
                Log.w(TAG, "discover err: " + e.getMessage());
            }
        });
    }

    public void ping() {
        sendJson("{\"c\":\"ping\"}");
    }

    public void sendMove(int dx, int dy) {
        if (dx == 0 && dy == 0) return;
        sendJson("{\"c\":\"move\",\"dx\":" + dx + ",\"dy\":" + dy + "}");
    }

    public void sendClick(int btn, int act) {
        sendJson("{\"c\":\"click\",\"b\":" + btn + ",\"a\":" + act + "}");
    }

    public void sendScroll(int dx, int dy) {
        if (dx == 0 && dy == 0) return;
        sendJson("{\"c\":\"scroll\",\"dx\":" + dx + ",\"dy\":" + dy + "}");
    }

    public void sendKey(String name) {
        if (name == null || name.isEmpty()) return;
        sendJson("{\"c\":\"key\",\"n\":\"" + name + "\"}");
    }

    public void sendTapDiag(WatchAirMouseEngine.PinchDiag d, float effThresh, boolean calibrated) {
        String msg = String.format(Locale.US,
            "{\"c\":\"tapdiag\",\"sh\":%.3f,\"pw\":%.1f,\"pow\":%.1f,\"ma\":%.3f," +
            "\"gd\":%.4f,\"ax\":%.2f,\"ok\":%d,\"rsn\":\"%s\",\"th\":%.3f," +
            "\"cal\":%d,\"pos\":%d,\"hx\":%.3f,\"hy\":%.3f,\"hz\":%.3f}",
            d.peakSh, d.preWMed, d.postWMax, d.minPreA, d.gdCross, d.axisDot,
            d.passed ? 1 : 0, d.reason, effThresh, calibrated ? 1 : 0, d.posture,
            d.hpN[0], d.hpN[1], d.hpN[2]);
        sendJson(msg);
    }

    public void sendCalTel(WatchAirMouseEngine.Out out, float thP, float thU) {
        String msg = String.format(Locale.US,
            "{\"c\":\"caltel\",\"pos\":%d,\"roll\":%.1f,\"dp\":%.1f,\"dy\":%.1f," +
            "\"dir\":%d,\"auto\":%d,\"thP\":%.3f,\"thU\":%.3f}",
            out.posture, out.rollDeg, out.dPitchDeg, out.dYawDeg,
            out.palmDir, out.palmAuto ? 1 : 0, thP, thU);
        sendJson(msg);
    }

    public void sendWatchConfig(String wcfgJson) {
        if (wcfgJson == null || wcfgJson.isEmpty()) return;
        sendJson(wcfgJson);
    }

    private void sendJson(String msg) {
        Peer p = getSelectedPeer();
        if (p == null || p.ip == null || p.ip.isEmpty()) return;
        sendHandler.post(() -> {
            try {
                if (txSock == null || txSock.isClosed()) {
                    txSock = new DatagramSocket();
                    txSock.setBroadcast(true);
                }
                byte[] data = msg.getBytes(StandardCharsets.UTF_8);
                InetAddress addr = InetAddress.getByName(p.ip);
                txSock.send(new DatagramPacket(data, data.length, addr, p.port > 0 ? p.port : DEFAULT_PORT));
            } catch (Exception ignored) {
            }
        });
    }

    private void requestWifi() {
        if (wifiRequested || cm == null) return;
        try {
            NetworkRequest req = new NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .build();
            cm.requestNetwork(req, wifiCb);
            wifiRequested = true;
        } catch (Exception e) {
            Log.w(TAG, "requestWifi failed: " + e.getMessage());
        }
    }

    private void releaseWifi() {
        if (!wifiRequested || cm == null) return;
        wifiRequested = false;
        wifiReady = false;
        try { cm.bindProcessToNetwork(null); } catch (Exception ignored) {}
        try { cm.unregisterNetworkCallback(wifiCb); } catch (Exception ignored) {}
    }

    private void startRx() {
        if (rxRunning) return;
        rxRunning = true;
        rxThread = new Thread(() -> {
            try {
                rxSock = new DatagramSocket(null);
                rxSock.setReuseAddress(true);
                rxSock.bind(new java.net.InetSocketAddress(DISCOVERY_PORT));
                byte[] buf = new byte[1024];
                while (rxRunning && !rxSock.isClosed()) {
                    DatagramPacket pkt = new DatagramPacket(buf, buf.length);
                    rxSock.receive(pkt);
                    String raw = new String(pkt.getData(), 0, pkt.getLength(), StandardCharsets.UTF_8);
                    handleRx(raw, pkt.getAddress(), pkt.getPort());
                }
            } catch (Exception e) {
                if (rxRunning) Log.w(TAG, "rx loop end: " + e.getMessage());
            }
        }, "LelaWatchRx");
        rxThread.start();
    }

    private void stopRx() {
        rxRunning = false;
        try { if (rxSock != null) rxSock.close(); } catch (Exception ignored) {}
        rxSock = null;
        try { if (txSock != null) txSock.close(); } catch (Exception ignored) {}
        txSock = null;
    }

    private void handleRx(String raw, InetAddress fromAddr, int fromPort) {
        try {
            JSONObject o = new JSONObject(raw);
            String c = o.optString("c", "");
            if ("settapcal".equals(c)) {
                listener.onCalExtendedReceived(o);
                byte[] ack = "{\"c\":\"tapcal_ack\",\"ok\":1}".getBytes(StandardCharsets.UTF_8);
                if (rxSock != null && !rxSock.isClosed()) {
                    rxSock.send(new DatagramPacket(ack, ack.length, fromAddr, fromPort));
                }
                return;
            }
            if ("setcfg".equals(c)) {
                listener.onRemoteConfigReceived(o);
                byte[] ack = "{\"c\":\"setcfg_ack\",\"ok\":1}".getBytes(StandardCharsets.UTF_8);
                if (rxSock != null && !rxSock.isClosed()) {
                    rxSock.send(new DatagramPacket(ack, ack.length, fromAddr, fromPort));
                }
                return;
            }
            if ("getcfg".equals(c)) {
                listener.onConfigRequested();
                return;
            }
            if ("calmode".equals(c)) {
                listener.onCalModeChanged(o.optInt("on", 0) != 0);
                return;
            }
            if (!"beacon".equals(c) && !"pong".equals(c)) return;

            String ip = fromAddr.getHostAddress();
            String name = o.optString("name", ip);
            String os = o.optString("os", "win");
            int port = o.optInt("port", DEFAULT_PORT);
            if (port <= 0 || port > 65535) port = DEFAULT_PORT;
            long now = System.currentTimeMillis();

            boolean changed = false;
            Peer selNow = null;
            synchronized (this) {
                Peer match = null;
                int matchIdx = -1;
                for (int i = 0; i < peers.size(); i++) {
                    if (peers.get(i).ip.equals(ip)) {
                        match = peers.get(i);
                        matchIdx = i;
                        break;
                    }
                }
                if (match == null) {
                    match = new Peer();
                    match.ip = ip;
                    match.name = name;
                    match.os = os;
                    match.port = port;
                    match.lastSeenMs = now;
                    match.live = true;
                    peers.add(match);
                    matchIdx = peers.size() - 1;
                    changed = true;
                } else {
                    if (!name.equals(match.name) || match.port != port || !os.equals(match.os) || !match.live) changed = true;
                    match.name = name;
                    match.os = os;
                    match.port = port;
                    match.lastSeenMs = now;
                    match.live = true;
                }
                boolean curMatchesPrefOs = selectedIdx >= 0 && selectedIdx < peers.size()
                    && !preferredOs.isEmpty() && preferredOs.equals(peers.get(selectedIdx).os);
                if (selectedIdx < 0
                    || (!preferredOs.isEmpty() && os.equals(preferredOs) && !curMatchesPrefOs)
                    || (!preferredIp.isEmpty() && ip.equals(preferredIp) && selectedIdx != matchIdx)) {
                    selectedIdx = matchIdx;
                    preferredIp = match.ip;
                    selNow = match;
                    changed = true;
                }
            }
            if (selNow != null) persistSelectedPeer(selNow);
            if (changed) listener.onPeersChanged();
        } catch (Exception ignored) {
        }
    }
}
