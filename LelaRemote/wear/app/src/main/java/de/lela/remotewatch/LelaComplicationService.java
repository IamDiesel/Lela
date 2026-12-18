package de.lela.remotewatch;

import android.app.PendingIntent;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.drawable.Icon;
import android.os.RemoteException;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.wear.watchface.complications.data.ComplicationData;
import androidx.wear.watchface.complications.data.ComplicationType;
import androidx.wear.watchface.complications.data.LongTextComplicationData;
import androidx.wear.watchface.complications.data.MonochromaticImage;
import androidx.wear.watchface.complications.data.PlainComplicationText;
import androidx.wear.watchface.complications.data.ShortTextComplicationData;
import androidx.wear.watchface.complications.data.SmallImage;
import androidx.wear.watchface.complications.data.SmallImageType;
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService;
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester;
import androidx.wear.watchface.complications.datasource.ComplicationRequest;

/**
 * Watchface-Complication zum direkten Starten der LelaRemote Air-Mouse vom Zifferblatt.
 */
public final class LelaComplicationService extends ComplicationDataSourceService {

    public static void requestUpdate(Context ctx) {
        try {
            ComplicationDataSourceUpdateRequester
                    .create(ctx.getApplicationContext(), new ComponentName(ctx, LelaComplicationService.class))
                    .requestUpdateAll();
        } catch (Throwable ignored) {
        }
    }

    @Override
    public void onComplicationRequest(
            @NonNull ComplicationRequest request,
            @NonNull ComplicationRequestListener listener) {
        try {
            listener.onComplicationData(buildData(request.getComplicationType(), false));
        } catch (RemoteException ignored) {
        }
    }

    @Nullable
    @Override
    public ComplicationData getPreviewData(@NonNull ComplicationType type) {
        return buildData(type, true);
    }

    private ComplicationData buildData(ComplicationType type, boolean preview) {
        PlainComplicationText desc = new PlainComplicationText.Builder("LelaRemote Air-Mouse starten").build();
        Icon mouseIcon = Icon.createWithResource(this, R.drawable.ic_complication_mouse);
        MonochromaticImage monoImg = new MonochromaticImage.Builder(mouseIcon)
                .setAmbientImage(mouseIcon)
                .build();
        PendingIntent tapAction = preview ? null : buildTapAction();

        String shortLabel = preview ? "TV" : WatchRemoteClient.getLastTargetShort(this);
        String longSub = preview ? "TV · Wohnzimmer" : WatchRemoteClient.getLastTargetDisplay(this);

        switch (type) {
            case MONOCHROMATIC_IMAGE:
                return new androidx.wear.watchface.complications.data.MonochromaticImageComplicationData.Builder(monoImg, desc)
                        .setTapAction(tapAction)
                        .build();

            case SMALL_IMAGE: {
                Icon appIcon = Icon.createWithResource(this, R.drawable.ic_launcher);
                SmallImage smallImg = new SmallImage.Builder(appIcon, SmallImageType.ICON).build();
                return new androidx.wear.watchface.complications.data.SmallImageComplicationData.Builder(smallImg, desc)
                        .setTapAction(tapAction)
                        .build();
            }

            case LONG_TEXT:
                return new LongTextComplicationData.Builder(
                        new PlainComplicationText.Builder("LelaRemote").build(), desc)
                        .setTitle(new PlainComplicationText.Builder(longSub).build())
                        .setMonochromaticImage(monoImg)
                        .setTapAction(tapAction)
                        .build();

            case SHORT_TEXT:
            default:
                return new ShortTextComplicationData.Builder(
                        new PlainComplicationText.Builder(shortLabel).build(), desc)
                        .setMonochromaticImage(monoImg)
                        .setTapAction(tapAction)
                        .build();
        }
    }

    private PendingIntent buildTapAction() {
        Intent i = new Intent(this, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        return PendingIntent.getActivity(
                this, 2001, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }
}
