package de.lela.remote;

import android.content.Context;
import android.content.SharedPreferences;
import android.util.Base64;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.security.cert.X509Certificate;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import javax.net.ssl.HostnameVerifier;
import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLSocketFactory;
import javax.net.ssl.TrustManager;
import javax.net.ssl.X509TrustManager;

/**
 * Client fuer die lokale Philips JointSpace v6 API (https://127.0.0.1:1926/6/...).
 * Sendet echte Hardware-Fernbedienungscodes (CursorUp/Down/Left/Right, Confirm, Back, Home, ...).
 */
public final class PhilipsJointSpaceClient {
    private static final String TAG = "PhilipsJS";
    private static final String KEY_USER = "js_user";
    private static final String KEY_PASS = "js_pass";
    private static final byte[] AUTH_SHARED_KEY = Base64.decode(
        "ZmVay1EQVFOaZhwQ4Kv81ypLAZNczV9sG4KkseXWn1NEk6cXmPKO/MCa9sryslvLCFMnNe4Z4CPXzToowvhHvA==",
        Base64.DEFAULT);

    private static final Map<String, String> KEY_MAP = new HashMap<>();
    static {
        KEY_MAP.put("up", "CursorUp");
        KEY_MAP.put("down", "CursorDown");
        KEY_MAP.put("left", "CursorLeft");
        KEY_MAP.put("right", "CursorRight");
        KEY_MAP.put("ok", "Confirm");
        KEY_MAP.put("enter", "Confirm");
        KEY_MAP.put("back", "Back");
        KEY_MAP.put("esc", "Back");
        KEY_MAP.put("home", "Home");
        KEY_MAP.put("vol_up", "VolumeUp");
        KEY_MAP.put("vol_down", "VolumeDown");
        KEY_MAP.put("mute", "Mute");
        KEY_MAP.put("play_pause", "PlayPause");
        KEY_MAP.put("next", "Next");
        KEY_MAP.put("prev", "Previous");
        KEY_MAP.put("menu", "Options");
    }

    private final Context ctx;
    private final ExecutorService keyExec = Executors.newSingleThreadExecutor();
    private final AtomicInteger queuedKeys = new AtomicInteger(0);
    private final SecureRandom rng = new SecureRandom();
    private final SSLSocketFactory localSslFactory;
    private final HostnameVerifier localVerifier = (host, session) -> "127.0.0.1".equals(host);

    private String pairedUser = "";
    private String pairedPass = "";

    // Laufendes Pairing
    private JSONObject pendingDevice;
    private Object pendingTimestamp;
    private String pendingAuthKey;

    // Gecachte Digest-Challenge
    private String chRealm;
    private String chNonce;
    private String chQop;
    private String chOpaque;
    private int nonceCount = 0;

    private static final class HttpRes {
        int code;
        String body;
        String wwwAuth;
    }

    public PhilipsJointSpaceClient(Context context) {
        this.ctx = context.getApplicationContext();
        this.localSslFactory = createLocalTrustAllFactory();
        SharedPreferences sp = this.ctx.getSharedPreferences(LelaRemoteService.PREFS_NAME, Context.MODE_PRIVATE);
        pairedUser = sp.getString(KEY_USER, "");
        pairedPass = sp.getString(KEY_PASS, "");
    }

    public synchronized boolean isPaired() {
        return !pairedUser.isEmpty() && !pairedPass.isEmpty();
    }

    public boolean supportsKey(String lelaKey) {
        if (lelaKey == null) return false;
        return KEY_MAP.containsKey(lelaKey.toLowerCase(Locale.US));
    }

    public synchronized void clearPairing() {
        pairedUser = "";
        pairedPass = "";
        resetDigestChallenge();
        ctx.getSharedPreferences(LelaRemoteService.PREFS_NAME, Context.MODE_PRIVATE).edit()
            .remove(KEY_USER)
            .remove(KEY_PASS)
            .apply();
    }

    public synchronized String startPairing() throws Exception {
        String deviceId = randomHex(16);
        JSONObject dev = new JSONObject();
        dev.put("device_name", "LelaRemote");
        dev.put("device_os", "Android");
        dev.put("type", "native");
        dev.put("id", deviceId);
        dev.put("app_id", "de.lela.remote");
        dev.put("app_name", "LelaRemote");

        JSONObject access = new JSONObject();
        JSONArray scope = new JSONArray();
        scope.put("read");
        scope.put("write");
        scope.put("control");
        access.put("scope", scope);

        // Optional featuring aus /6/system mitgeben
        try {
            HttpRes sys = doHttp("http://127.0.0.1:1925/6/system", "GET", null, null);
            if (sys.code == 200 && sys.body != null) {
                JSONObject sysObj = new JSONObject(sys.body);
                JSONObject feat = sysObj.optJSONObject("featuring");
                if (feat != null) access.put("featuring", feat);
            }
        } catch (Throwable ignored) {
        }

        JSONObject body = new JSONObject();
        body.put("access", access);
        body.put("device", dev);

        HttpRes res = doHttp("https://127.0.0.1:1926/6/pair/request", "POST", body.toString(), null);
        if (res.body == null || res.body.isEmpty()) {
            throw new IllegalStateException("Leere Antwort von TV Port 1926 (HTTP " + res.code + ")");
        }
        if (res.code != 200) {
            String snippet = res.body.replaceAll("<[^>]+>", " ").replaceAll("\\s+", " ").trim();
            if (snippet.length() > 140) snippet = snippet.substring(0, 140);
            throw new IllegalStateException("TV HTTP " + res.code + ": " + snippet);
        }
        JSONObject resp = new JSONObject(res.body);
        if (!"SUCCESS".equals(resp.optString("error_id"))) {
            throw new IllegalStateException("Pairing-Anfrage fehlgeschlagen: " + res.body);
        }

        pendingDevice = dev;
        pendingTimestamp = resp.get("timestamp");
        pendingAuthKey = resp.getString("auth_key");
        return "PIN wird jetzt auf dem TV angezeigt – bitte eingeben.";
    }

    public synchronized String finishPairing(String pin) throws Exception {
        if (pendingDevice == null || pendingTimestamp == null || pendingAuthKey == null) {
            throw new IllegalStateException("Bitte zuerst Schritt 1 ('PIN am TV anzeigen') drücken.");
        }
        String cleanPin = (pin == null) ? "" : pin.trim();
        if (cleanPin.isEmpty()) {
            throw new IllegalArgumentException("PIN fehlt.");
        }
        String devId = pendingDevice.getString("id");
        String sig = hmacSha1Base64(AUTH_SHARED_KEY, String.valueOf(pendingTimestamp) + cleanPin);

        JSONObject auth = new JSONObject();
        auth.put("auth_appId", "1");
        auth.put("auth_timestamp", pendingTimestamp);
        auth.put("auth_signature", sig);
        auth.put("pin", cleanPin);

        JSONObject payload = new JSONObject();
        payload.put("auth", auth);
        payload.put("device", pendingDevice);

        resetDigestChallenge();
        HttpRes res = postWithDigest("/6/pair/grant", payload.toString(), devId, pendingAuthKey);
        if (res.body == null || res.body.isEmpty()) {
            throw new IllegalStateException("Keine Antwort beim Koppeln (HTTP " + res.code + ")");
        }
        if (res.code != 200) {
            String snippet = res.body.replaceAll("<[^>]+>", " ").replaceAll("\\s+", " ").trim();
            if (snippet.length() > 140) snippet = snippet.substring(0, 140);
            throw new IllegalStateException("TV HTTP " + res.code + " (" + snippet + ") – bitte erneut Schritt 1 drücken.");
        }
        JSONObject resp = new JSONObject(res.body);
        if (!"SUCCESS".equals(resp.optString("error_id"))) {
            throw new IllegalStateException("Kopplung fehlgeschlagen: " + res.body);
        }

        pairedUser = devId;
        pairedPass = pendingAuthKey;
        resetDigestChallenge();
        ctx.getSharedPreferences(LelaRemoteService.PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putString(KEY_USER, pairedUser)
            .putString(KEY_PASS, pairedPass)
            .apply();

        pendingDevice = null;
        pendingTimestamp = null;
        pendingAuthKey = null;
        return "Erfolgreich gekoppelt! Echte TV-Tasten sind sofort aktiv.";
    }

    public void sendKeyAsync(String lelaKey) {
        if (!isPaired() || lelaKey == null) return;
        String philipsKey = KEY_MAP.get(lelaKey.toLowerCase(Locale.US));
        if (philipsKey == null) return;
        if (queuedKeys.get() >= 8) return;
        queuedKeys.incrementAndGet();
        keyExec.execute(() -> {
            try {
                sendPhilipsKey(philipsKey);
            } catch (Throwable t) {
                Log.w(TAG, "sendKey err (" + philipsKey + "): " + t.getMessage());
            } finally {
                queuedKeys.decrementAndGet();
            }
        });
    }

    public String sendKeySync(String lelaKey) throws Exception {
        if (!isPaired()) throw new IllegalStateException("TV noch nicht gekoppelt.");
        String philipsKey = KEY_MAP.get(lelaKey == null ? "" : lelaKey.toLowerCase(Locale.US));
        if (philipsKey == null) throw new IllegalArgumentException("Unbekannte Taste: " + lelaKey);
        return sendPhilipsKey(philipsKey);
    }

    private synchronized String sendPhilipsKey(String philipsKey) throws Exception {
        if (!isPaired()) return "unpaired";
        JSONObject obj = new JSONObject();
        obj.put("key", philipsKey);
        HttpRes res = postWithDigest("/6/input/key", obj.toString(), pairedUser, pairedPass);
        if (res.code == 401) {
            Log.w(TAG, "401 bei /6/input/key");
            return "401 Unauthorized";
        }
        return "HTTP " + res.code + " (" + philipsKey + ")";
    }

    private HttpRes postWithDigest(String path, String jsonBody, String user, String pass) throws Exception {
        String url = "https://127.0.0.1:1926" + path;
        if (chNonce == null || chRealm == null) {
            HttpRes probe = doHttp(url, "POST", jsonBody, null);
            if (probe.code != 401 || probe.wwwAuth == null) return probe;
            parseDigestChallenge(probe.wwwAuth);
        }

        String hdr = buildDigestHeader("POST", path, user, pass);
        HttpRes res = doHttp(url, "POST", jsonBody, hdr);
        if (res.code == 401 && res.wwwAuth != null) {
            parseDigestChallenge(res.wwwAuth);
            hdr = buildDigestHeader("POST", path, user, pass);
            res = doHttp(url, "POST", jsonBody, hdr);
        }
        return res;
    }

    private void resetDigestChallenge() {
        chRealm = null;
        chNonce = null;
        chQop = null;
        chOpaque = null;
        nonceCount = 0;
    }

    private void parseDigestChallenge(String header) {
        chRealm = extractParam(header, "realm");
        chNonce = extractParam(header, "nonce");
        chQop = extractParam(header, "qop");
        chOpaque = extractParam(header, "opaque");
        nonceCount = 0;
    }

    private static String extractParam(String header, String key) {
        Matcher m = Pattern.compile("(?i)(?:^|[\\s,])" + Pattern.quote(key) + "\\s*=\\s*(?:\"([^\"]*)\"|([^,\\s]+))").matcher(header);
        if (!m.find()) return null;
        return m.group(1) != null ? m.group(1) : m.group(2);
    }

    private String buildDigestHeader(String method, String uri, String user, String pass) throws Exception {
        String realm = (chRealm != null) ? chRealm : "";
        String nonce = (chNonce != null) ? chNonce : "";
        String ha1 = md5Hex(user + ":" + realm + ":" + pass);
        String ha2 = md5Hex(method + ":" + uri);

        StringBuilder sb = new StringBuilder();
        sb.append("Digest username=\"").append(user).append('"')
          .append(", realm=\"").append(realm).append('"')
          .append(", nonce=\"").append(nonce).append('"')
          .append(", uri=\"").append(uri).append('"')
          .append(", algorithm=MD5");

        if (chQop != null && chQop.toLowerCase(Locale.US).contains("auth")) {
            nonceCount++;
            String nc = String.format(Locale.US, "%08x", nonceCount);
            String cnonce = randomHex(8);
            String response = md5Hex(ha1 + ":" + nonce + ":" + nc + ":" + cnonce + ":auth:" + ha2);
            sb.append(", qop=auth")
              .append(", nc=").append(nc)
              .append(", cnonce=\"").append(cnonce).append('"')
              .append(", response=\"").append(response).append('"');
        } else {
            String response = md5Hex(ha1 + ":" + nonce + ":" + ha2);
            sb.append(", response=\"").append(response).append('"');
        }
        if (chOpaque != null && !chOpaque.isEmpty()) {
            sb.append(", opaque=\"").append(chOpaque).append('"');
        }
        return sb.toString();
    }

    private HttpRes doHttp(String urlStr, String method, String jsonBody, String authHeader) throws Exception {
        HttpURLConnection conn = (HttpURLConnection) new URL(urlStr).openConnection();
        if (conn instanceof HttpsURLConnection) {
            HttpsURLConnection s = (HttpsURLConnection) conn;
            if (localSslFactory != null) s.setSSLSocketFactory(localSslFactory);
            s.setHostnameVerifier(localVerifier);
        }
        conn.setConnectTimeout(1500);
        conn.setReadTimeout(2500);
        conn.setRequestMethod(method);
        conn.setRequestProperty("Accept", "application/json");
        if (authHeader != null) conn.setRequestProperty("Authorization", authHeader);
        if (jsonBody != null) {
            byte[] data = jsonBody.getBytes(StandardCharsets.UTF_8);
            conn.setDoOutput(true);
            conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8");
            conn.setFixedLengthStreamingMode(data.length);
            try (OutputStream os = conn.getOutputStream()) {
                os.write(data);
            }
        }
        HttpRes r = new HttpRes();
        r.code = conn.getResponseCode();
        r.wwwAuth = conn.getHeaderField("WWW-Authenticate");
        InputStream is = (r.code >= 400) ? conn.getErrorStream() : conn.getInputStream();
        if (is != null) {
            ByteArrayOutputStream bos = new ByteArrayOutputStream();
            byte[] buf = new byte[1024];
            int n;
            while ((n = is.read(buf)) > 0) bos.write(buf, 0, n);
            r.body = new String(bos.toByteArray(), StandardCharsets.UTF_8);
            is.close();
        }
        conn.disconnect();
        return r;
    }

    private String randomHex(int bytesLen) {
        byte[] b = new byte[bytesLen];
        rng.nextBytes(b);
        StringBuilder sb = new StringBuilder(bytesLen * 2);
        for (byte v : b) sb.append(String.format(Locale.US, "%02x", v & 0xFF));
        return sb.toString();
    }

    private static String md5Hex(String s) throws Exception {
        MessageDigest md = MessageDigest.getInstance("MD5");
        byte[] d = md.digest(s.getBytes(StandardCharsets.UTF_8));
        StringBuilder sb = new StringBuilder(d.length * 2);
        for (byte v : d) sb.append(String.format(Locale.US, "%02x", v & 0xFF));
        return sb.toString();
    }

    private static String hmacSha1Base64(byte[] key, String msg) throws Exception {
        Mac mac = Mac.getInstance("HmacSHA1");
        mac.init(new SecretKeySpec(key, "HmacSHA1"));
        byte[] out = mac.doFinal(msg.getBytes(StandardCharsets.UTF_8));
        return Base64.encodeToString(out, Base64.NO_WRAP);
    }

    private static SSLSocketFactory createLocalTrustAllFactory() {
        try {
            TrustManager[] tm = new TrustManager[] {
                new X509TrustManager() {
                    @Override public void checkClientTrusted(X509Certificate[] c, String a) {}
                    @Override public void checkServerTrusted(X509Certificate[] c, String a) {}
                    @Override public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
                }
            };
            SSLContext sc = SSLContext.getInstance("TLS");
            sc.init(null, tm, new SecureRandom());
            return sc.getSocketFactory();
        } catch (Throwable t) {
            return null;
        }
    }
}
