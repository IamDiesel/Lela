package de.lela.remote;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.util.Collections;

public class MainActivity extends Activity {
    private TextView tvStatus;
    private EditText etPort;
    private EditText etToken;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(Color.parseColor("#0F172A"));

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(28);
        root.setPadding(pad, pad, pad, pad);
        scroll.addView(root);

        TextView title = new TextView(this);
        title.setText("LelaRemote – Android TV Companion");
        title.setTextSize(24);
        title.setTextColor(Color.parseColor("#38BDF8"));
        root.addView(title);

        tvStatus = new TextView(this);
        tvStatus.setTextSize(16);
        tvStatus.setTextColor(Color.WHITE);
        tvStatus.setPadding(0, dp(12), 0, dp(18));
        root.addView(tvStatus);

        SharedPreferences sp = getSharedPreferences(LelaRemoteService.PREFS_NAME, MODE_PRIVATE);

        root.addView(makeLabel("UDP-Port (Standard 8765):"));
        etPort = makeInput(String.valueOf(sp.getInt(LelaRemoteService.KEY_PORT, 8765)));
        root.addView(etPort);

        root.addView(makeLabel("Token (optional, muss zum Tab5 passen):"));
        etToken = makeInput(sp.getString(LelaRemoteService.KEY_TOKEN, ""));
        root.addView(etToken);

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.START);
        row.setPadding(0, dp(16), 0, dp(12));

        Button btnSave = makeButton("Speichern & Dienst neu starten", "#22C55E");
        btnSave.setOnClickListener(v -> {
            int p = 8765;
            try {
                p = Integer.parseInt(etPort.getText().toString().trim());
                if (p < 1 || p > 65535) p = 8765;
            } catch (Throwable ignored) {}
            sp.edit()
                    .putInt(LelaRemoteService.KEY_PORT, p)
                    .putString(LelaRemoteService.KEY_TOKEN, etToken.getText().toString().trim())
                    .apply();
            restartRemoteService();
            Toast.makeText(this, "Gespeichert", Toast.LENGTH_SHORT).show();
            refreshStatus();
        });
        row.addView(btnSave);

        Button btnAcc = makeButton("Bedienungshilfe öffnen", "#0EA5E9");
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.leftMargin = dp(12);
        btnAcc.setLayoutParams(lp);
        btnAcc.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
        row.addView(btnAcc);

        Button btnCal = makeButton("Kalibrierung & Zielscheiben-Test", "#7E22CE");
        LinearLayout.LayoutParams lpCal = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lpCal.leftMargin = dp(12);
        btnCal.setLayoutParams(lpCal);
        btnCal.setOnClickListener(v -> startActivity(new Intent(this, CalibrationActivity.class)));
        row.addView(btnCal);

        root.addView(row);
        setContentView(scroll);

        if (!LelaRemoteService.isRunning()) {
            startRemoteService();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        refreshStatus();
    }

    private void startRemoteService() {
        Intent svc = new Intent(this, LelaRemoteService.class);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(svc);
        else startService(svc);
    }

    private void restartRemoteService() {
        stopService(new Intent(this, LelaRemoteService.class));
        startRemoteService();
    }

    private void refreshStatus() {
        boolean accOn = (LelaRemoteAccessibilityService.getInstance() != null);
        boolean svcOn = LelaRemoteService.isRunning();
        boolean paired = LelaRemoteService.isTvKeysPaired(this);
        LelaRemoteService svc = LelaRemoteService.getInstance();
        String wIp = (svc != null) ? svc.getLastWatchIp() : "";
        String ip = getLocalIp();
        String msg = "Geräte-IP: " + ip + "  (Web-Steuerung: http://" + ip + ":" + LelaRemoteService.PAIRING_WEB_PORT + ")\n"
                + "Watch: " + (wIp.isEmpty() ? "Noch nicht gesehen" : wIp) + "\n"
                + "Netzwerk-Dienst: " + (svcOn ? "Läuft" : "Aus") + "\n"
                + "Maus-/Tasten-Dienst (Bedienungshilfe): " + (accOn ? "AKTIV" : "INAKTIV – bitte in Bedienungshilfe aktivieren!") + "\n"
                + "TV-Tasten (Philips JointSpace): " + (paired ? "GEKOPPELT (Hardware-Tasten aktiv)" : "Noch nicht gekoppelt");
        tvStatus.setText(msg);
    }

    private TextView makeLabel(String txt) {
        TextView tv = new TextView(this);
        tv.setText(txt);
        tv.setTextColor(Color.parseColor("#94A3B8"));
        tv.setTextSize(14);
        tv.setPadding(0, dp(8), 0, dp(4));
        return tv;
    }

    private EditText makeInput(String val) {
        EditText et = new EditText(this);
        et.setText(val);
        et.setTextColor(Color.WHITE);
        et.setBackgroundColor(Color.parseColor("#1E293B"));
        et.setPadding(dp(12), dp(10), dp(12), dp(10));
        et.setFocusable(true);
        return et;
    }

    private Button makeButton(String txt, String hexColor) {
        Button b = new Button(this);
        b.setText(txt);
        b.setTextColor(Color.WHITE);
        b.setBackgroundColor(Color.parseColor(hexColor));
        b.setPadding(dp(18), dp(12), dp(18), dp(12));
        b.setFocusable(true);
        return b;
    }

    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private static String getLocalIp() {
        try {
            for (NetworkInterface ni : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (!ni.isUp() || ni.isLoopback()) continue;
                for (InetAddress addr : Collections.list(ni.getInetAddresses())) {
                    if (addr instanceof Inet4Address) return addr.getHostAddress();
                }
            }
        } catch (Throwable ignored) {}
        return "unbekannt";
    }
}
