package de.lela.remotewatch;

import android.content.Context;

import androidx.annotation.NonNull;
import androidx.wear.protolayout.ActionBuilders;
import androidx.wear.protolayout.ColorBuilders;
import androidx.wear.protolayout.DimensionBuilders;
import androidx.wear.protolayout.LayoutElementBuilders;
import androidx.wear.protolayout.ModifiersBuilders;
import androidx.wear.protolayout.ResourceBuilders;
import androidx.wear.protolayout.TimelineBuilders;
import androidx.wear.tiles.RequestBuilders;
import androidx.wear.tiles.TileBuilders;
import androidx.wear.tiles.TileService;

import com.google.common.util.concurrent.Futures;
import com.google.common.util.concurrent.ListenableFuture;

/**
 * Wear-OS-Kachel (Tile) mit Direktstart für Air-Mouse (Allg., TV, PC) und schnellen Medientasten.
 */
public final class LelaRemoteTileService extends TileService {
    private static final String RESOURCES_VERSION = "1";

    private static final int COL_BG        = 0xFF0F172A;
    private static final int COL_SURFACE   = 0xFF1E293B;
    private static final int COL_PRIMARY   = 0xFF0284C7;
    private static final int COL_TEXT      = 0xFFFFFFFF;
    private static final int COL_ACCENT    = 0xFF38BDF8;
    private static final int COL_GREEN     = 0xFF22C55E;
    private static final int COL_MUTED     = 0xFF94A3B8;
    private static final int COL_BORDER    = 0xFF475569;
    private static final int COL_TEAL      = 0xFF0F766E;
    private static final int COL_TEAL_BDR  = 0xFF14B8A6;

    public static void requestUpdate(Context ctx) {
        try {
            TileService.getUpdater(ctx.getApplicationContext()).requestUpdate(LelaRemoteTileService.class);
        } catch (Throwable ignored) {
        }
    }

    @NonNull
    @Override
    protected ListenableFuture<TileBuilders.Tile> onTileRequest(@NonNull RequestBuilders.TileRequest requestParams) {
        String clickId = (requestParams.getCurrentState() != null)
                ? requestParams.getCurrentState().getLastClickableId()
                : "";
        if (clickId != null && clickId.startsWith("key_")) {
            String k = clickId.substring(4);
            WatchRemoteClient.sendQuickKey(this, k, "home".equals(k));
        }

        String targetSub = WatchRemoteClient.getLastTargetDisplay(this);

        LayoutElementBuilders.LayoutElement content = new LayoutElementBuilders.Box.Builder()
                .setWidth(DimensionBuilders.expand())
                .setHeight(DimensionBuilders.expand())
                .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                .setModifiers(new ModifiersBuilders.Modifiers.Builder()
                        .setBackground(new ModifiersBuilders.Background.Builder()
                                .setColor(ColorBuilders.argb(COL_BG))
                                .build())
                        .build())
                .addContent(new LayoutElementBuilders.Column.Builder()
                        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                        .addContent(textEl("LelaRemote", 14, COL_ACCENT, true))
                        .addContent(spacerH(2))
                        .addContent(textEl(targetSub, 11, COL_MUTED, false))
                        .addContent(spacerH(8))
                        .addContent(pillButton("Air-Mouse", 144, 38, 19, COL_PRIMARY, COL_ACCENT, 14,
                                launchClickable("open_main", null)))
                        .addContent(spacerH(6))
                        .addContent(new LayoutElementBuilders.Row.Builder()
                                .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                                .addContent(pillButton("TV", 44, 30, 15, COL_SURFACE, COL_ACCENT, 12,
                                        launchClickable("open_tv", "atv")))
                                .addContent(spacerW(5))
                                .addContent(pillButton("Home", 50, 30, 15, COL_TEAL, COL_TEAL_BDR, 11,
                                        loadClickable("key_home")))
                                .addContent(spacerW(5))
                                .addContent(pillButton("PC", 44, 30, 15, COL_SURFACE, COL_GREEN, 12,
                                        launchClickable("open_pc", "win")))
                                .build())
                        .addContent(spacerH(6))
                        .addContent(new LayoutElementBuilders.Row.Builder()
                                .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                                .addContent(pillButton("Vol-", 44, 28, 14, COL_SURFACE, COL_BORDER, 11,
                                        loadClickable("key_vol_down")))
                                .addContent(spacerW(6))
                                .addContent(pillButton("Play", 44, 28, 14, COL_SURFACE, COL_BORDER, 11,
                                        loadClickable("key_play_pause")))
                                .addContent(spacerW(6))
                                .addContent(pillButton("Vol+", 44, 28, 14, COL_SURFACE, COL_BORDER, 11,
                                        loadClickable("key_vol_up")))
                                .build())
                        .build())
                .build();

        TileBuilders.Tile tile = new TileBuilders.Tile.Builder()
                .setResourcesVersion(RESOURCES_VERSION)
                .setTileTimeline(new TimelineBuilders.Timeline.Builder()
                        .addTimelineEntry(new TimelineBuilders.TimelineEntry.Builder()
                                .setLayout(new LayoutElementBuilders.Layout.Builder()
                                        .setRoot(content)
                                        .build())
                                .build())
                        .build())
                .build();
        return Futures.immediateFuture(tile);
    }

    @NonNull
    @Override
    protected ListenableFuture<ResourceBuilders.Resources> onTileResourcesRequest(
            @NonNull RequestBuilders.ResourcesRequest requestParams) {
        return Futures.immediateFuture(new ResourceBuilders.Resources.Builder()
                .setVersion(RESOURCES_VERSION)
                .build());
    }

    private static LayoutElementBuilders.Text textEl(String txt, float spSize, int argb, boolean bold) {
        LayoutElementBuilders.FontStyle.Builder fs = new LayoutElementBuilders.FontStyle.Builder()
                .setSize(DimensionBuilders.sp(spSize))
                .setColor(ColorBuilders.argb(argb));
        if (bold) fs.setWeight(LayoutElementBuilders.FONT_WEIGHT_BOLD);
        return new LayoutElementBuilders.Text.Builder()
                .setText(txt)
                .setMaxLines(1)
                .setFontStyle(fs.build())
                .build();
    }

    private static LayoutElementBuilders.LayoutElement pillButton(
            String label, float wDp, float hDp, float radiusDp,
            int fillCol, int borderCol, float textSp,
            ModifiersBuilders.Clickable clickable) {
        return new LayoutElementBuilders.Box.Builder()
                .setWidth(DimensionBuilders.dp(wDp))
                .setHeight(DimensionBuilders.dp(hDp))
                .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                .setModifiers(new ModifiersBuilders.Modifiers.Builder()
                        .setBackground(new ModifiersBuilders.Background.Builder()
                                .setColor(ColorBuilders.argb(fillCol))
                                .setCorner(new ModifiersBuilders.Corner.Builder()
                                        .setRadius(DimensionBuilders.dp(radiusDp))
                                        .build())
                                .build())
                        .setBorder(new ModifiersBuilders.Border.Builder()
                                .setWidth(DimensionBuilders.dp(1.2f))
                                .setColor(ColorBuilders.argb(borderCol))
                                .build())
                        .setClickable(clickable)
                        .build())
                .addContent(textEl(label, textSp, COL_TEXT, true))
                .build();
    }

    private ModifiersBuilders.Clickable launchClickable(String id, String preferOs) {
        ActionBuilders.AndroidActivity.Builder act = new ActionBuilders.AndroidActivity.Builder()
                .setPackageName(getPackageName())
                .setClassName(MainActivity.class.getName());
        if (preferOs != null && !preferOs.isEmpty()) {
            act.addKeyToExtraMapping(WatchRemoteClient.EXTRA_PREFER_OS,
                    new ActionBuilders.AndroidStringExtra.Builder().setValue(preferOs).build());
        }
        return new ModifiersBuilders.Clickable.Builder()
                .setId(id)
                .setOnClick(new ActionBuilders.LaunchAction.Builder()
                        .setAndroidActivity(act.build())
                        .build())
                .build();
    }

    private static ModifiersBuilders.Clickable loadClickable(String id) {
        return new ModifiersBuilders.Clickable.Builder()
                .setId(id)
                .setOnClick(new ActionBuilders.LoadAction.Builder().build())
                .build();
    }

    private static LayoutElementBuilders.Spacer spacerH(float dpVal) {
        return new LayoutElementBuilders.Spacer.Builder()
                .setHeight(DimensionBuilders.dp(dpVal))
                .build();
    }

    private static LayoutElementBuilders.Spacer spacerW(float dpVal) {
        return new LayoutElementBuilders.Spacer.Builder()
                .setWidth(DimensionBuilders.dp(dpVal))
                .build();
    }
}
