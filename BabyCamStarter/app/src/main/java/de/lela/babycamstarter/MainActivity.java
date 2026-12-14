package de.lela.babycamstarter;

import android.Manifest;
import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.PowerManager;
import android.provider.Settings;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.TextView;
import android.widget.Toast;

/**
 * Configuration and status screen for BabyCam-Starter.
 */
public final class MainActivity extends Activity {

    private static final int REQ_POST_NOTIFICATIONS = 2001;

    private TextView tvServiceStatus;
    private TextView tvEndpointUrl;
    private TextView tvBabyCamStatus;
    private TextView tvLastEvent;
    private Button btnToggleService;
    private EditText etPort;
    private EditText etToken;
    private EditText etAllowedIp;
    private CheckBox cbAutoBoot;
    private CheckBox cbLaunchOnBoot;
    private TextView tvPermOverlay;
    private Button btnPermOverlay;
    private TextView tvPermNotif;
    private Button btnPermNotif;
    private TextView tvPermBattery;
    private Button btnPermBattery;

    private final BroadcastReceiver stateReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            refreshUi();
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        bindViews();
        loadSettingsIntoFields();
        wireActions();

        if (Prefs.isServiceEnabled(this) && !StarterService.isRunning()) {
            StarterService.start(this, StarterService.ACTION_START);
        }
    }

    @Override
    protected void onStart() {
        super.onStart();
        IntentFilter filter = new IntentFilter(StarterService.ACTION_STATE_CHANGED);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(stateReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(stateReceiver, filter);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        refreshUi();
    }

    @Override
    protected void onStop() {
        try {
            unregisterReceiver(stateReceiver);
        } catch (IllegalArgumentException ignored) {
        }
        super.onStop();
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            refreshUi();
        }
    }

    private void bindViews() {
        tvServiceStatus = findViewById(R.id.tvServiceStatus);
        tvEndpointUrl = findViewById(R.id.tvEndpointUrl);
        tvBabyCamStatus = findViewById(R.id.tvBabyCamStatus);
        tvLastEvent = findViewById(R.id.tvLastEvent);
        btnToggleService = findViewById(R.id.btnToggleService);
        etPort = findViewById(R.id.etPort);
        etToken = findViewById(R.id.etToken);
        etAllowedIp = findViewById(R.id.etAllowedIp);
        cbAutoBoot = findViewById(R.id.cbAutoBoot);
        cbLaunchOnBoot = findViewById(R.id.cbLaunchOnBoot);
        tvPermOverlay = findViewById(R.id.tvPermOverlay);
        btnPermOverlay = findViewById(R.id.btnPermOverlay);
        tvPermNotif = findViewById(R.id.tvPermNotif);
        btnPermNotif = findViewById(R.id.btnPermNotif);
        tvPermBattery = findViewById(R.id.tvPermBattery);
        btnPermBattery = findViewById(R.id.btnPermBattery);
    }

    private void loadSettingsIntoFields() {
        etPort.setText(String.valueOf(Prefs.getPort(this)));
        etToken.setText(Prefs.getToken(this));
        etAllowedIp.setText(Prefs.getAllowedIp(this));
        cbAutoBoot.setChecked(Prefs.isAutoStartOnBoot(this));
        cbLaunchOnBoot.setChecked(Prefs.isLaunchBabyCamOnBoot(this));
    }

    private void wireActions() {
        btnToggleService.setOnClickListener(v -> {
            if (StarterService.isRunning()) {
                Prefs.setServiceEnabled(this, false);
                StarterService.start(this, StarterService.ACTION_STOP);
            } else {
                Prefs.setServiceEnabled(this, true);
                StarterService.start(this, StarterService.ACTION_START);
            }
            refreshUi();
        });

        findViewById(R.id.btnTestLaunch).setOnClickListener(v -> {
            BabyCamLauncher.Result res = BabyCamLauncher.launch(this, "UI-Test");
            Toast.makeText(this, "Start-Ergebnis: " + res.name(), Toast.LENGTH_SHORT).show();
            refreshUi();
        });

        findViewById(R.id.btnCopyToken).setOnClickListener(v -> {
            String token = etToken.getText().toString().trim();
            ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
            if (cm != null) {
                cm.setPrimaryClip(ClipData.newPlainText("BabyCamStarter Token", token));
                Toast.makeText(this, "Token kopiert", Toast.LENGTH_SHORT).show();
            }
        });

        findViewById(R.id.btnRegenerateToken).setOnClickListener(v -> {
            String newToken = Prefs.regenerateToken(this);
            etToken.setText(newToken);
            Toast.makeText(this, "Neues Token erzeugt", Toast.LENGTH_SHORT).show();
        });

        findViewById(R.id.btnSave).setOnClickListener(v -> saveAndReload());

        btnPermOverlay.setOnClickListener(v -> openOverlaySettings());
        btnPermNotif.setOnClickListener(v -> requestNotifPermission());
        btnPermBattery.setOnClickListener(v -> openBatteryOptimizationSettings());
    }

    private void saveAndReload() {
        int port;
        try {
            port = Integer.parseInt(etPort.getText().toString().trim());
        } catch (NumberFormatException e) {
            Toast.makeText(this, "Ungültiger Port (1024-65535)", Toast.LENGTH_SHORT).show();
            return;
        }
        if (port < Prefs.MIN_PORT || port > Prefs.MAX_PORT) {
            Toast.makeText(this, "Port muss zwischen 1024 und 65535 liegen", Toast.LENGTH_SHORT).show();
            return;
        }

        Prefs.setPort(this, port);
        Prefs.setToken(this, etToken.getText().toString().trim());
        Prefs.setAllowedIp(this, etAllowedIp.getText().toString().trim());
        Prefs.setAutoStartOnBoot(this, cbAutoBoot.isChecked());
        Prefs.setLaunchBabyCamOnBoot(this, cbLaunchOnBoot.isChecked());

        if (Prefs.isServiceEnabled(this)) {
            StarterService.start(this, StarterService.ACTION_RELOAD);
        }
        Toast.makeText(this, "Gespeichert", Toast.LENGTH_SHORT).show();
        refreshUi();
    }

    private void refreshUi() {
        boolean running = StarterService.isRunning();
        int port = running ? StarterService.getBoundPort() : Prefs.getPort(this);
        String err = StarterService.getLastError();
        if (running) {
            tvServiceStatus.setText("Dienst: Läuft auf Port " + port);
            btnToggleService.setText(R.string.btn_stop_service);
        } else if (!err.isEmpty()) {
            tvServiceStatus.setText("Dienst: Fehler (" + err + ")");
            btnToggleService.setText(R.string.btn_start_service);
        } else {
            tvServiceStatus.setText("Dienst: Gestoppt");
            btnToggleService.setText(R.string.btn_start_service);
        }

        String ip = NetUtils.getLocalIpv4Address();
        tvEndpointUrl.setText("POST http://" + ip + ":" + port + "/launch");

        String version = BabyCamLauncher.getBabyCamVersion(this);
        if (version != null) {
            tvBabyCamStatus.setText("Ziel-App: BabyCam v" + version + " installiert");
        } else {
            tvBabyCamStatus.setText("Ziel-App: com.arjonasoftware.babycam NICHT gefunden");
        }

        tvLastEvent.setText("Letztes Ereignis: " + Prefs.getLastEvent(this));

        refreshPermissionViews();
    }

    private void refreshPermissionViews() {
        if (!BabyCamLauncher.needsOverlayPermission()) {
            tvPermOverlay.setText("Hintergrundstart (Overlay): Nicht nötig (Android < 10)");
            btnPermOverlay.setEnabled(false);
        } else if (BabyCamLauncher.canLaunchFromBackground(this)) {
            tvPermOverlay.setText("Hintergrundstart (Overlay): OK");
            btnPermOverlay.setEnabled(true);
        } else {
            tvPermOverlay.setText("Hintergrundstart (Overlay): FEHLT (nötig ab Android 10)");
            btnPermOverlay.setEnabled(true);
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            tvPermNotif.setText("Benachrichtigungen: OK (unter Android 13 automatisch)");
            btnPermNotif.setEnabled(false);
        } else {
            boolean granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                    == PackageManager.PERMISSION_GRANTED;
            tvPermNotif.setText(granted ? "Benachrichtigungen: OK" : "Benachrichtigungen: FEHLT");
            btnPermNotif.setEnabled(!granted);
        }

        boolean ignoringBattery = isIgnoringBatteryOptimizations();
        tvPermBattery.setText(ignoringBattery
                ? "Akku-Optimierung ignorieren: OK"
                : "Akku-Optimierung ignorieren: Nicht aktiv (empfohlen)");
        btnPermBattery.setEnabled(true);
    }

    private boolean isIgnoringBatteryOptimizations() {
        PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
        return pm != null && pm.isIgnoringBatteryOptimizations(getPackageName());
    }

    private void openOverlaySettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return;
        }
        Intent intent = new Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:" + getPackageName())
        );
        tryStartActivity(intent);
    }

    private void requestNotifPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQ_POST_NOTIFICATIONS);
        }
    }

    private void openBatteryOptimizationSettings() {
        Intent req = new Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:" + getPackageName())
        );
        if (tryStartActivity(req)) {
            return;
        }
        tryStartActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS));
    }

    private boolean tryStartActivity(Intent intent) {
        try {
            startActivity(intent);
            return true;
        } catch (Exception e) {
            Toast.makeText(this, "Einstellungsseite nicht verfügbar", Toast.LENGTH_SHORT).show();
            return false;
        }
    }
}
