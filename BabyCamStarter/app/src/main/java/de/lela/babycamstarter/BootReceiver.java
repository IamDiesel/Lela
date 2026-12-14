package de.lela.babycamstarter;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * Starts StarterService after device boot or app upgrade.
 */
public final class BootReceiver extends BroadcastReceiver {

    @Override
    public void onReceive(Context context, Intent intent) {
        if (intent == null) {
            return;
        }
        String action = intent.getAction();
        boolean isUpdate = Intent.ACTION_MY_PACKAGE_REPLACED.equals(action);
        boolean isBoot = Intent.ACTION_BOOT_COMPLETED.equals(action)
                || "android.intent.action.QUICKBOOT_POWERON".equals(action)
                || "com.htc.intent.action.QUICKBOOT_POWERON".equals(action);

        if (!isUpdate && !isBoot) {
            return;
        }
        if (!Prefs.isServiceEnabled(context)) {
            return;
        }
        if (isBoot && !Prefs.isAutoStartOnBoot(context)) {
            return;
        }

        StarterService.start(context, isBoot ? StarterService.ACTION_BOOT_START : StarterService.ACTION_START);
    }
}
