package de.lela.remote;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.media.AudioManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;

public class LelaRemoteAccessibilityService extends AccessibilityService {
    private static volatile LelaRemoteAccessibilityService sInstance;

    public static LelaRemoteAccessibilityService getInstance() {
        return sInstance;
    }

    private WindowManager wm;
    private CursorView cursorView;
    private WindowManager.LayoutParams cursorParams;
    private Handler mainHandler;

    private int screenW = 1920;
    private int screenH = 1080;
    private float cursorX = 960f;
    private float cursorY = 540f;
    private boolean cursorVisible = false;

    private final Runnable hideCursorTask = () -> setCursorVisible(false);

    private static final class CursorView extends View {
        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path arrow = new Path();

        CursorView(Context ctx) {
            super(ctx);
            fillPaint.setColor(Color.WHITE);
            fillPaint.setStyle(Paint.Style.FILL);
            strokePaint.setColor(Color.parseColor("#0EA5E9"));
            strokePaint.setStyle(Paint.Style.STROKE);
            strokePaint.setStrokeWidth(3.5f);
            arrow.moveTo(2f, 2f);
            arrow.lineTo(2f, 36f);
            arrow.lineTo(12f, 27f);
            arrow.lineTo(20f, 41f);
            arrow.lineTo(26f, 38f);
            arrow.lineTo(18f, 24f);
            arrow.lineTo(31f, 23f);
            arrow.close();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            canvas.drawPath(arrow, fillPaint);
            canvas.drawPath(arrow, strokePaint);
        }
    }

    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        sInstance = this;
        mainHandler = new Handler(Looper.getMainLooper());
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        updateScreenMetrics();
        cursorX = screenW / 2f;
        cursorY = screenH / 2f;
    }

    @Override
    public void onDestroy() {
        removeCursorOverlay();
        sInstance = null;
        super.onDestroy();
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
    }

    @Override
    public void onInterrupt() {
    }

    private void updateScreenMetrics() {
        if (wm == null) return;
        DisplayMetrics dm = new DisplayMetrics();
        wm.getDefaultDisplay().getRealMetrics(dm);
        if (dm.widthPixels > 0 && dm.heightPixels > 0) {
            screenW = dm.widthPixels;
            screenH = dm.heightPixels;
        }
    }

    private void ensureCursorOverlay() {
        if (cursorView != null || wm == null) return;
        updateScreenMetrics();
        cursorView = new CursorView(this);
        cursorParams = new WindowManager.LayoutParams(
                48, 52,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        cursorParams.gravity = Gravity.TOP | Gravity.START;
        cursorParams.x = Math.round(cursorX);
        cursorParams.y = Math.round(cursorY);
        try {
            wm.addView(cursorView, cursorParams);
            cursorVisible = true;
        } catch (Throwable t) {
            cursorView = null;
        }
    }

    private void removeCursorOverlay() {
        if (cursorView != null && wm != null) {
            try {
                wm.removeView(cursorView);
            } catch (Throwable ignored) {
            }
            cursorView = null;
        }
        cursorVisible = false;
    }

    private void setCursorVisible(boolean vis) {
        if (!vis) {
            if (cursorView != null) cursorView.setVisibility(View.GONE);
            cursorVisible = false;
            return;
        }
        ensureCursorOverlay();
        if (cursorView != null) {
            cursorView.setVisibility(View.VISIBLE);
            cursorVisible = true;
        }
    }

    private void scheduleHide() {
        if (mainHandler == null) return;
        mainHandler.removeCallbacks(hideCursorTask);
        mainHandler.postDelayed(hideCursorTask, 6000);
    }

    public void moveCursor(int dx, int dy) {
        if (mainHandler == null) return;
        mainHandler.post(() -> {
            updateScreenMetrics();
            cursorX = Math.max(4f, Math.min(screenW - 12f, cursorX + dx * 1.4f));
            cursorY = Math.max(4f, Math.min(screenH - 12f, cursorY + dy * 1.4f));
            setCursorVisible(true);
            if (cursorView != null && cursorParams != null && wm != null) {
                cursorParams.x = Math.round(cursorX);
                cursorParams.y = Math.round(cursorY);
                try {
                    wm.updateViewLayout(cursorView, cursorParams);
                } catch (Throwable ignored) {
                }
            }
            scheduleHide();
        });
    }

    public void clickCursor(int btn, int act) {
        if (mainHandler == null) return;
        mainHandler.post(() -> {
            if (act == 2) return; // up only unused
            if (btn == 1) {
                performGlobalAction(GLOBAL_ACTION_BACK);
                return;
            }
            setCursorVisible(true);
            scheduleHide();
            Path path = new Path();
            path.moveTo(cursorX, cursorY);
            GestureDescription.Builder gb = new GestureDescription.Builder();
            gb.addStroke(new GestureDescription.StrokeDescription(path, 0, 50));
            dispatchGesture(gb.build(), null, null);
        });
    }

    public void scrollAtCursor(int dx, int dy) {
        if (mainHandler == null) return;
        mainHandler.post(() -> {
            updateScreenMetrics();
            float sx = cursorVisible ? cursorX : screenW / 2f;
            float sy = cursorVisible ? cursorY : screenH / 2f;
            float ex = Math.max(20f, Math.min(screenW - 20f, sx + dx * 45f));
            float ey = Math.max(20f, Math.min(screenH - 20f, sy + dy * 45f));
            Path path = new Path();
            path.moveTo(sx, sy);
            path.lineTo(ex, ey);
            GestureDescription.Builder gb = new GestureDescription.Builder();
            gb.addStroke(new GestureDescription.StrokeDescription(path, 0, 180));
            dispatchGesture(gb.build(), null, null);
        });
    }

    public void sendNamedKey(String name) {
        if (mainHandler == null || name == null) return;
        mainHandler.post(() -> handleKey(name));
    }

    private void handleKey(String name) {
        String k = name.toLowerCase();
        if ("back".equals(k) || "esc".equals(k)) {
            performGlobalAction(GLOBAL_ACTION_BACK);
            return;
        }
        if ("home".equals(k)) {
            performGlobalAction(GLOBAL_ACTION_HOME);
            return;
        }
        if ("menu".equals(k)) {
            performGlobalAction(GLOBAL_ACTION_RECENTS);
            return;
        }
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        if (am != null) {
            if ("vol_up".equals(k)) {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI);
                return;
            }
            if ("vol_down".equals(k)) {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI);
                return;
            }
            if ("mute".equals(k)) {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_TOGGLE_MUTE, AudioManager.FLAG_SHOW_UI);
                return;
            }
            if ("play_pause".equals(k)) {
                dispatchMedia(am, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE);
                return;
            }
            if ("next".equals(k)) {
                dispatchMedia(am, KeyEvent.KEYCODE_MEDIA_NEXT);
                return;
            }
            if ("prev".equals(k)) {
                dispatchMedia(am, KeyEvent.KEYCODE_MEDIA_PREVIOUS);
                return;
            }
        }
        if ("bs".equals(k)) {
            backspaceEditable();
            return;
        }
        if ("ok".equals(k) || "enter".equals(k)) {
            if (!clickFocusedNode()) {
                clickCursor(0, 0);
            }
            return;
        }
        // Focus search first for Android TV D-Pad navigation; swipe only as fallback
        int step = 180;
        if ("up".equals(k)) {
            if (!moveFocus(View.FOCUS_UP)) swipeDir(0, step);
        } else if ("down".equals(k)) {
            if (!moveFocus(View.FOCUS_DOWN)) swipeDir(0, -step);
        } else if ("left".equals(k)) {
            if (!moveFocus(View.FOCUS_LEFT)) swipeDir(step, 0);
        } else if ("right".equals(k)) {
            if (!moveFocus(View.FOCUS_RIGHT)) swipeDir(-step, 0);
        }
    }

    private boolean moveFocus(int dir) {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;
        AccessibilityNodeInfo focused = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
        if (focused == null) focused = root.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY);
        boolean ok = false;
        if (focused != null) {
            AccessibilityNodeInfo next = focused.focusSearch(dir);
            if (next != null) {
                ok = next.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
                        || next.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS);
                next.recycle();
            }
            focused.recycle();
        }
        root.recycle();
        return ok;
    }

    private void dispatchMedia(AudioManager am, int keyCode) {
        long now = SystemClock.uptimeMillis();
        am.dispatchMediaKeyEvent(new KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0));
        am.dispatchMediaKeyEvent(new KeyEvent(now, now, KeyEvent.ACTION_UP, keyCode, 0));
    }

    private void swipeDir(float dx, float dy) {
        updateScreenMetrics();
        float sx = screenW / 2f;
        float sy = screenH / 2f;
        Path path = new Path();
        path.moveTo(sx, sy);
        path.lineTo(sx + dx, sy + dy);
        GestureDescription.Builder gb = new GestureDescription.Builder();
        gb.addStroke(new GestureDescription.StrokeDescription(path, 0, 120));
        dispatchGesture(gb.build(), null, null);
    }

    private boolean clickFocusedNode() {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;
        AccessibilityNodeInfo focused = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
        if (focused == null) focused = root.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY);
        if (focused != null) {
            boolean ok = focused.performAction(AccessibilityNodeInfo.ACTION_CLICK);
            focused.recycle();
            root.recycle();
            return ok;
        }
        root.recycle();
        return false;
    }

    private AccessibilityNodeInfo findEditableFocus() {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return null;
        AccessibilityNodeInfo focused = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
        root.recycle();
        if (focused != null && focused.isEditable()) return focused;
        if (focused != null) focused.recycle();
        return null;
    }

    public void appendText(String txt) {
        if (mainHandler == null || txt == null) return;
        mainHandler.post(() -> {
            AccessibilityNodeInfo node = findEditableFocus();
            if (node == null) return;
            CharSequence cur = node.getText();
            String next = (cur != null ? cur.toString() : "") + txt;
            Bundle args = new Bundle();
            args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, next);
            node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args);
            node.recycle();
        });
    }

    private void backspaceEditable() {
        AccessibilityNodeInfo node = findEditableFocus();
        if (node == null) return;
        CharSequence cur = node.getText();
        if (cur != null && cur.length() > 0) {
            String next = cur.subSequence(0, cur.length() - 1).toString();
            Bundle args = new Bundle();
            args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, next);
            node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args);
        }
        node.recycle();
    }

    public void handleHid(int mod, int hidKey) {
        if (hidKey == 0x28) { sendNamedKey("enter"); return; }
        if (hidKey == 0x29) { sendNamedKey("esc"); return; }
        if (hidKey == 0x2A) { sendNamedKey("bs"); return; }
        if (hidKey == 0x4F) { sendNamedKey("right"); return; }
        if (hidKey == 0x50) { sendNamedKey("left"); return; }
        if (hidKey == 0x51) { sendNamedKey("down"); return; }
        if (hidKey == 0x52) { sendNamedKey("up"); return; }
        char c = hidToAscii(mod, hidKey);
        if (c != 0) appendText(String.valueOf(c));
    }

    private static char hidToAscii(int mod, int k) {
        boolean shift = (mod & 0x22) != 0;
        if (k >= 0x04 && k <= 0x1D) {
            char base = (char) ('a' + (k - 0x04));
            return shift ? Character.toUpperCase(base) : base;
        }
        if (k >= 0x1E && k <= 0x26) {
            String s = "!@#$%^&*(";
            return shift ? s.charAt(k - 0x1E) : (char) ('1' + (k - 0x1E));
        }
        if (k == 0x27) return shift ? ')' : '0';
        if (k == 0x2C) return ' ';
        if (k == 0x2D) return shift ? '_' : '-';
        if (k == 0x2E) return shift ? '+' : '=';
        if (k == 0x36) return shift ? '<' : ',';
        if (k == 0x37) return shift ? '>' : '.';
        if (k == 0x38) return shift ? '?' : '/';
        return 0;
    }
}
