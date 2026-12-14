package de.lela.babycamstarter;

import android.content.Context;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Lightweight local HTTP/1.1 server for /launch and /status.
 */
public final class LocalHttpServer {

    private static final int SOCKET_TIMEOUT_MS = 2000;
    private static final int MAX_HEADER_BYTES = 4096;

    private final Context appContext;
    private final int port;
    private final ServerSocket serverSocket;
    private final ExecutorService workers;
    private volatile boolean running = true;
    private Thread acceptThread;

    public LocalHttpServer(Context context, int port) throws IOException {
        this.appContext = context.getApplicationContext();
        this.port = port;
        this.serverSocket = new ServerSocket();
        this.serverSocket.setReuseAddress(true);
        this.serverSocket.bind(new InetSocketAddress("0.0.0.0", port), 8);
        this.workers = Executors.newFixedThreadPool(4, r -> {
            Thread t = new Thread(r, "BabyCamHttpWorker");
            t.setDaemon(true);
            return t;
        });
    }

    public int getPort() {
        return port;
    }

    public void start() {
        acceptThread = new Thread(this::acceptLoop, "BabyCamHttpAccept");
        acceptThread.setDaemon(true);
        acceptThread.start();
    }

    public void stop() {
        running = false;
        try {
            serverSocket.close();
        } catch (IOException ignored) {
        }
        workers.shutdownNow();
    }

    private void acceptLoop() {
        while (running && !serverSocket.isClosed()) {
            try {
                Socket client = serverSocket.accept();
                workers.execute(() -> handleClient(client));
            } catch (IOException e) {
                if (!running || serverSocket.isClosed()) {
                    break;
                }
            }
        }
    }

    private void handleClient(Socket socket) {
        try (Socket s = socket) {
            s.setSoTimeout(SOCKET_TIMEOUT_MS);
            InetAddress remoteAddr = s.getInetAddress();
            String remoteIp = NetUtils.normalizeIp(remoteAddr);

            if (!isClientAllowed(remoteAddr, remoteIp)) {
                writeResponse(s.getOutputStream(), 403, "Forbidden", "text/plain; charset=utf-8", "FORBIDDEN\n", null);
                return;
            }

            String rawHeaders = readHeaderBlock(s.getInputStream());
            if (rawHeaders == null) {
                writeResponse(s.getOutputStream(), 400, "Bad Request", "text/plain; charset=utf-8", "BAD_REQUEST\n", null);
                return;
            }

            String[] lines = rawHeaders.split("\r\n");
            if (lines.length == 0) {
                writeResponse(s.getOutputStream(), 400, "Bad Request", "text/plain; charset=utf-8", "BAD_REQUEST\n", null);
                return;
            }

            String[] reqLine = lines[0].trim().split("\\s+");
            if (reqLine.length < 2) {
                writeResponse(s.getOutputStream(), 400, "Bad Request", "text/plain; charset=utf-8", "BAD_REQUEST\n", null);
                return;
            }

            String method = reqLine[0].toUpperCase(Locale.ROOT);
            String path = stripQuery(reqLine[1]);
            Map<String, String> headers = parseHeaders(lines);

            if (!isAuthorized(headers)) {
                writeResponse(s.getOutputStream(), 401, "Unauthorized", "text/plain; charset=utf-8", "UNAUTHORIZED\n", null);
                return;
            }

            if ("/status".equals(path)) {
                if (!"GET".equals(method)) {
                    writeResponse(s.getOutputStream(), 405, "Method Not Allowed",
                            "text/plain; charset=utf-8", "USE_GET\n", "Allow: GET\r\n");
                    return;
                }
                writeResponse(s.getOutputStream(), 200, "OK",
                        "application/json; charset=utf-8", buildStatusJson(), null);
                return;
            }

            if ("/launch".equals(path)) {
                if (!"POST".equals(method)) {
                    writeResponse(s.getOutputStream(), 405, "Method Not Allowed",
                            "text/plain; charset=utf-8", "USE_POST\n", "Allow: POST\r\n");
                    return;
                }
                BabyCamLauncher.Result result = BabyCamLauncher.launch(appContext, "HTTP " + remoteIp);
                switch (result) {
                    case OK:
                    case COOLDOWN_OK:
                        writeResponse(s.getOutputStream(), 200, "OK",
                                "text/plain; charset=utf-8", "OK\n", null);
                        break;
                    case NOT_INSTALLED:
                        writeResponse(s.getOutputStream(), 404, "Not Found",
                                "text/plain; charset=utf-8", "NOT_INSTALLED\n", null);
                        break;
                    case NO_OVERLAY_PERMISSION:
                        writeResponse(s.getOutputStream(), 503, "Service Unavailable",
                                "text/plain; charset=utf-8", "NO_OVERLAY_PERMISSION\n", null);
                        break;
                    case ERROR:
                    default:
                        writeResponse(s.getOutputStream(), 500, "Internal Server Error",
                                "text/plain; charset=utf-8", "ERROR\n", null);
                        break;
                }
                return;
            }

            writeResponse(s.getOutputStream(), 404, "Not Found",
                    "text/plain; charset=utf-8", "NOT_FOUND\n", null);
        } catch (IOException ignored) {
        }
    }

    private boolean isClientAllowed(InetAddress remoteAddr, String remoteIp) {
        String configuredIp = Prefs.getAllowedIp(appContext);
        if (!configuredIp.isEmpty()) {
            return configuredIp.equals(remoteIp);
        }
        return NetUtils.isPrivateOrLoopback(remoteAddr);
    }

    private boolean isAuthorized(Map<String, String> headers) {
        String expected = Prefs.getToken(appContext);
        if (expected.isEmpty()) {
            return true;
        }
        String supplied = headers.get("x-token");
        if (supplied == null) {
            String auth = headers.get("authorization");
            if (auth != null && auth.length() > 7 && auth.regionMatches(true, 0, "Bearer ", 0, 7)) {
                supplied = auth.substring(7).trim();
            }
        }
        if (supplied == null) {
            return false;
        }
        return MessageDigest.isEqual(
                expected.getBytes(StandardCharsets.UTF_8),
                supplied.trim().getBytes(StandardCharsets.UTF_8)
        );
    }

    private String buildStatusJson() {
        String version = BabyCamLauncher.getBabyCamVersion(appContext);
        boolean installed = version != null;
        boolean canLaunch = BabyCamLauncher.canLaunchFromBackground(appContext);
        long lastLaunch = Prefs.getLastLaunchEpochMs(appContext);
        return "{\"ok\":true"
                + ",\"babycamInstalled\":" + installed
                + ",\"babycamVersion\":\"" + escapeJson(installed ? version : "") + "\""
                + ",\"canLaunchFromBackground\":" + canLaunch
                + ",\"port\":" + port
                + ",\"lastLaunchMs\":" + lastLaunch
                + "}\n";
    }

    private static String escapeJson(String input) {
        StringBuilder sb = new StringBuilder(input.length());
        for (int i = 0; i < input.length(); i++) {
            char c = input.charAt(i);
            if (c == '"' || c == '\\') {
                sb.append('\\').append(c);
            } else if (c >= 0x20) {
                sb.append(c);
            }
        }
        return sb.toString();
    }

    private static String readHeaderBlock(InputStream in) throws IOException {
        ByteArrayOutputStream buf = new ByteArrayOutputStream(512);
        int state = 0;
        int b;
        while (buf.size() < MAX_HEADER_BYTES && (b = in.read()) != -1) {
            buf.write(b);
            if (b == '\r' && (state == 0 || state == 2)) {
                state++;
            } else if (b == '\n' && (state == 1 || state == 3)) {
                state++;
                if (state == 4) {
                    return buf.toString(StandardCharsets.US_ASCII.name());
                }
            } else {
                state = (b == '\r') ? 1 : 0;
            }
        }
        return null;
    }

    private static String stripQuery(String rawPath) {
        int q = rawPath.indexOf('?');
        return q >= 0 ? rawPath.substring(0, q) : rawPath;
    }

    private static Map<String, String> parseHeaders(String[] lines) {
        Map<String, String> map = new HashMap<>();
        for (int i = 1; i < lines.length; i++) {
            String line = lines[i];
            int colon = line.indexOf(':');
            if (colon <= 0) {
                continue;
            }
            String key = line.substring(0, colon).trim().toLowerCase(Locale.ROOT);
            String val = line.substring(colon + 1).trim();
            map.put(key, val);
        }
        return map;
    }

    private static void writeResponse(
            OutputStream out,
            int status,
            String reason,
            String contentType,
            String body,
            String extraHeaders
    ) throws IOException {
        byte[] bodyBytes = body.getBytes(StandardCharsets.UTF_8);
        StringBuilder head = new StringBuilder();
        head.append("HTTP/1.1 ").append(status).append(' ').append(reason).append("\r\n");
        head.append("Content-Type: ").append(contentType).append("\r\n");
        head.append("Content-Length: ").append(bodyBytes.length).append("\r\n");
        head.append("Connection: close\r\n");
        if (extraHeaders != null) {
            head.append(extraHeaders);
        }
        head.append("\r\n");
        out.write(head.toString().getBytes(StandardCharsets.US_ASCII));
        out.write(bodyBytes);
        out.flush();
    }
}
