package de.lela.remotewatch;

import android.content.Context;
import android.content.SharedPreferences;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkRequest;
import android.os.Handler;
import android.os.HandlerThread;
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

    private static final String TAG = "LelaWatchNet";
    private static final String PREFS = "lela_watch_net";

    public static final class Peer {
        public String name;
        public String ip;
        public int port;
        public String os;
        public long lastSeenMs;
    }

    public interface Listener {
        void onPeersChanged();
        void onCalReceived(boolean reset, float med, float th, float ax, float ay, float az);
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
        this.sendThread = new HandlerThread("LelaWatchTx");
        this.sendThread.start();
        this.sendHandler = new Handler(sendThread.getLooper());
    }

    public void start() {
        requestWifi();
        startRx();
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
            copy.os = p.os; copy.lastSeenMs = p.lastSeenMs;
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
        preferredIp = peers.get(selectedIdx).ip;
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("lastIp", preferredIp).apply();
        ping();
        listener.onPeersChanged();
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

    public void sendTapDiag(WatchAirMouseEngine.PinchDiag d, float effThresh, boolean calibrated) {
        String msg = String.format(Locale.US,
            "{\"c\":\"tapdiag\",\"sh\":%.3f,\"pw\":%.1f,\"pow\":%.1f,\"ma\":%.3f," +
            "\"gd\":%.4f,\"ax\":%.2f,\"ok\":%d,\"rsn\":\"%s\",\"th\":%.3f," +
            "\"cal\":%d,\"hx\":%.3f,\"hy\":%.3f,\"hz\":%.3f}",
            d.peakSh, d.preWMed, d.postWMax, d.minPreA, d.gdCross, d.axisDot,
            d.passed ? 1 : 0, d.reason, effThresh, calibrated ? 1 : 0,
            d.hpN[0], d.hpN[1], d.hpN[2]);
        sendJson(msg);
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
                boolean rst = o.optInt("reset", 0) != 0;
                float med = (float) o.optDouble("med", 0.28);
                float th  = (float) o.optDouble("th", 0.18);
                float ax  = (float) o.optDouble("ax", 1.0);
                float ay  = (float) o.optDouble("ay", 0.0);
                float az  = (float) o.optDouble("az", 0.0);
                listener.onCalReceived(rst, med, th, ax, ay, az);
                byte[] ack = "{\"c\":\"tapcal_ack\",\"ok\":1}".getBytes(StandardCharsets.UTF_8);
                if (rxSock != null && !rxSock.isClosed()) {
                    rxSock.send(new DatagramPacket(ack, ack.length, fromAddr, fromPort));
                }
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
                    peers.add(match);
                    matchIdx = peers.size() - 1;
                    changed = true;
                } else {
                    if (!name.equals(match.name) || match.port != port) changed = true;
                    match.name = name;
                    match.os = os;
                    match.port = port;
                    match.lastSeenMs = now;
                }
                if (selectedIdx < 0 || (!preferredIp.isEmpty() && ip.equals(preferredIp) && selectedIdx != matchIdx)) {
                    selectedIdx = matchIdx;
                    changed = true;
                }
            }
            if (changed) listener.onPeersChanged();
        } catch (Exception ignored) {
        }
    }
}
