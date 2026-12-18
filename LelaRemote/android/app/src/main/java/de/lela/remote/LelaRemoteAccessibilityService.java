package de.lela.remote;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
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
import java.util.List;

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
    private int pendingScrollDx = 0;
    private int pendingScrollDy = 0;
    private boolean scrollFlushScheduled = false;

    private int activeEdge = 0; // 0=none, 1=UP, 2=DOWN, 3=LEFT, 4=RIGHT
    private long edgeEnteredMs = 0L;
    private float edgeOvershootPx = 0f;
    private boolean edgeFiredOnce = false;

    private volatile String lastWindowPkg = "";
    private volatile boolean cachedCanvasDpad = false;
    private long lastCanvasCheckMs = 0L;
    private float canvasAccX = 0f;
    private float canvasAccY = 0f;
    private long lastCanvasMoveMs = 0L;
    private long lastCanvasStepMs = 0L;
    private long lastHoverFocusMs = 0L;

    public static String getActiveAppDebug() {
        LelaRemoteAccessibilityService s = sInstance;
        if (s == null) return "Dienst aus";
        String pkg = s.lastWindowPkg;
        if (pkg == null || pkg.isEmpty()) return "unbekannt";
        return pkg + (s.cachedCanvasDpad ? " (D-Pad-Canvas)" : " (Maus + Fokus)");
    }

    private final Runnable hideCursorTask = () -> setCursorVisible(false);
    private final Runnable flushScrollTask = this::flushScroll;
    private final Runnable edgeTickTask = this::onEdgeTick;

    private static final class CursorView extends View {
        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path arrow = new Path();
        private boolean edgeActive = false;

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

        void setEdgeActive(boolean active) {
            if (this.edgeActive == active) return;
            this.edgeActive = active;
            strokePaint.setColor(Color.parseColor(active ? "#C084FC" : "#0EA5E9"));
            strokePaint.setStrokeWidth(active ? 5.0f : 3.5f);
            invalidate();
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
        stopEdge();
        removeCursorOverlay();
        sInstance = null;
        super.onDestroy();
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event != null && event.getEventType() == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            lastCanvasCheckMs = 0L;
            if (event.getPackageName() != null) {
                lastWindowPkg = event.getPackageName().toString();
            }
        }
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
            stopEdge();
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

    private void stopEdge() {
        if (mainHandler != null) mainHandler.removeCallbacks(edgeTickTask);
        activeEdge = 0;
        edgeOvershootPx = 0f;
        edgeFiredOnce = false;
        if (cursorView != null) cursorView.setEdgeActive(false);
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
            android.content.SharedPreferences sp = getSharedPreferences(LelaRemoteService.PREFS_NAME, MODE_PRIVATE);
            boolean canvasDpadOn = sp.getInt(LelaRemoteService.KEY_CANVAS_DPAD, 1) != 0;
            boolean hoverFocusOn = sp.getInt(LelaRemoteService.KEY_HOVER_FOCUS, 1) != 0;
            long now = System.currentTimeMillis();

            if (canvasDpadOn && isCanvasDpadApp()) {
                setCursorVisible(false);
                if (now - lastCanvasMoveMs > 360L) {
                    canvasAccX = 0f;
                    canvasAccY = 0f;
                }
                lastCanvasMoveMs = now;
                canvasAccX += dx * 1.4f;
                canvasAccY += dy * 1.4f;
                if (now - lastCanvasStepMs >= 165L && (Math.abs(canvasAccX) >= 85f || Math.abs(canvasAccY) >= 85f)) {
                    String dirKey = (Math.abs(canvasAccX) >= Math.abs(canvasAccY))
                        ? (canvasAccX > 0f ? "right" : "left")
                        : (canvasAccY > 0f ? "down" : "up");
                    canvasAccX = 0f;
                    canvasAccY = 0f;
                    lastCanvasStepMs = now;
                    dispatchDirectionKey(dirKey);
                }
                return;
            }

            canvasAccX = 0f;
            canvasAccY = 0f;
            float nextX = cursorX + dx * 1.4f;
            float nextY = cursorY + dy * 1.4f;
            cursorX = Math.max(4f, Math.min(screenW - 12f, nextX));
            cursorY = Math.max(4f, Math.min(screenH - 12f, nextY));
            setCursorVisible(true);
            if (cursorView != null && cursorParams != null && wm != null) {
                cursorParams.x = Math.round(cursorX);
                cursorParams.y = Math.round(cursorY);
                try {
                    wm.updateViewLayout(cursorView, cursorParams);
                } catch (Throwable ignored) {
                }
            }
            updateEdgeState(nextX, nextY);
            if (hoverFocusOn && (now - lastHoverFocusMs) >= 120L) {
                lastHoverFocusMs = now;
                tryHoverFocusAtCursor();
            }
            scheduleHide();
        });
    }

    private void dispatchDirectionKey(String dirKey) {
        LelaRemoteService svc = LelaRemoteService.getInstance();
        if (svc != null) svc.dispatchTvKey(dirKey);
        else sendNamedKey(dirKey);
    }

    private boolean isCanvasDpadApp() {
        long now = System.currentTimeMillis();
        if (now - lastCanvasCheckMs < 1000L) return cachedCanvasDpad;
        lastCanvasCheckMs = now;

        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return cachedCanvasDpad;
        String pkg = (root.getPackageName() != null) ? root.getPackageName().toString() : "";
        lastWindowPkg = pkg;

        if ("de.lela.remote".equals(pkg)) {
            root.recycle();
            cachedCanvasDpad = false;
            return false;
        }
        if ("com.netflix.ninja".equals(pkg)
                || "com.google.android.youtube.tv".equals(pkg)
                || "com.liskovsoft.smarttubetv".equals(pkg)
                || "com.teamsmart.videomanager.tv".equals(pkg)) {
            root.recycle();
            cachedCanvasDpad = true;
            return true;
        }

        long maxItemArea = (long) (screenW * screenH * 0.65f);
        int[] budget = new int[] { 48 };
        boolean hasItem = hasSmallInteractiveNode(root, maxItemArea, budget);
        root.recycle();
        cachedCanvasDpad = !hasItem;
        return cachedCanvasDpad;
    }

    private boolean hasSmallInteractiveNode(AccessibilityNodeInfo node, long maxArea, int[] budget) {
        if (node == null || budget[0] <= 0) return false;
        budget[0]--;
        if (node.isVisibleToUser()) {
            Rect r = new Rect();
            node.getBoundsInScreen(r);
            long area = (long) Math.max(0, r.width()) * (long) Math.max(0, r.height());
            if (area > 0 && area <= maxArea) {
                if (node.isClickable() || node.isFocusable()
                        || hasAction(node, AccessibilityNodeInfo.ACTION_CLICK)
                        || hasAction(node, AccessibilityNodeInfo.ACTION_FOCUS)) {
                    return true;
                }
            }
        }
        int count = node.getChildCount();
        for (int i = 0; i < count && budget[0] > 0; i++) {
            AccessibilityNodeInfo child = node.getChild(i);
            if (child == null) continue;
            boolean found = hasSmallInteractiveNode(child, maxArea, budget);
            child.recycle();
            if (found) return true;
        }
        return false;
    }

    private void updateEdgeState(float nextX, float nextY) {
        android.content.SharedPreferences sp = getSharedPreferences(LelaRemoteService.PREFS_NAME, MODE_PRIVATE);
        int edgeMode = sp.getInt(LelaRemoteService.KEY_EDGE_MODE, 1);
        int edgeAxes = sp.getInt(LelaRemoteService.KEY_EDGE_AXES, 0);
        if (edgeMode == 0) {
            stopEdge();
            return;
        }

        // Release-Hysterese (44px) fuer bereits aktiven Rand
        if (activeEdge != 0) {
            boolean stillIn = false;
            float over = 0f;
            if (activeEdge == 2 && cursorY >= screenH - 44f) {
                stillIn = true;
                over = Math.max(0f, nextY - (screenH - 12f));
            } else if (activeEdge == 1 && cursorY <= 44f) {
                stillIn = true;
                over = Math.max(0f, 4f - nextY);
            } else if (edgeAxes == 0 && activeEdge == 4 && cursorX >= screenW - 44f) {
                stillIn = true;
                over = Math.max(0f, nextX - (screenW - 12f));
            } else if (edgeAxes == 0 && activeEdge == 3 && cursorX <= 44f) {
                stillIn = true;
                over = Math.max(0f, 4f - nextX);
            }
            if (stillIn) {
                edgeOvershootPx = Math.min(300f, edgeOvershootPx + over);
                return;
            }
            stopEdge();
        }

        int newEdge = 0;
        float overshoot = 0f;
        if (cursorY >= screenH - 24f) {
            newEdge = 2;
            overshoot = Math.max(0f, nextY - (screenH - 12f));
        } else if (cursorY <= 20f) {
            newEdge = 1;
            overshoot = Math.max(0f, 4f - nextY);
        } else if (edgeAxes == 0 && cursorX >= screenW - 24f) {
            newEdge = 4;
            overshoot = Math.max(0f, nextX - (screenW - 12f));
        } else if (edgeAxes == 0 && cursorX <= 20f) {
            newEdge = 3;
            overshoot = Math.max(0f, 4f - nextX);
        }

        if (newEdge != 0) {
            activeEdge = newEdge;
            edgeEnteredMs = System.currentTimeMillis();
            edgeOvershootPx = Math.min(300f, overshoot);
            edgeFiredOnce = false;
            if (cursorView != null) cursorView.setEdgeActive(true);
            mainHandler.removeCallbacks(edgeTickTask);
            mainHandler.postDelayed(edgeTickTask, 80L);
        }
    }

    private void onEdgeTick() {
        if (!cursorVisible || activeEdge == 0 || mainHandler == null) {
            stopEdge();
            return;
        }
        int edgeMode = getSharedPreferences(LelaRemoteService.PREFS_NAME, MODE_PRIVATE)
            .getInt(LelaRemoteService.KEY_EDGE_MODE, 1);
        if (edgeMode == 0) {
            stopEdge();
            return;
        }

        long now = System.currentTimeMillis();
        if (!edgeFiredOnce) {
            long reqDwell = (edgeOvershootPx >= 40f) ? 260L : 520L;
            if (now - edgeEnteredMs >= reqDwell) {
                fireEdgeAction(activeEdge, edgeMode);
                edgeFiredOnce = true;
                edgeOvershootPx = 0f;
                scheduleHide();
                mainHandler.postDelayed(edgeTickTask, 420L);
            } else {
                mainHandler.postDelayed(edgeTickTask, 70L);
            }
        } else {
            fireEdgeAction(activeEdge, edgeMode);
            edgeOvershootPx *= 0.35f;
            scheduleHide();
            long delay = (edgeOvershootPx >= 30f) ? 260L : 420L;
            mainHandler.postDelayed(edgeTickTask, delay);
        }
    }

    private void fireEdgeAction(int edge, int edgeMode) {
        if (edgeMode == 1) {
            String k = (edge == 1) ? "up" : (edge == 2 ? "down" : (edge == 3 ? "left" : "right"));
            LelaRemoteService svc = LelaRemoteService.getInstance();
            if (svc != null) svc.dispatchTvKey(k);
            else sendNamedKey(k);
        } else if (edgeMode == 2) {
            if (edge == 1) scrollAtCursor(0, 2);
            else if (edge == 2) scrollAtCursor(0, -2);
            else if (edge == 3) scrollAtCursor(2, 0);
            else if (edge == 4) scrollAtCursor(-2, 0);
        }
    }

    public void clickCursor(int btn, int act) {
        if (mainHandler == null) return;
        mainHandler.post(() -> {
            if (act == 2) return; // up only unused
            stopEdge();
            if (btn == 1) {
                LelaRemoteService svc = LelaRemoteService.getInstance();
                if (svc != null) svc.dispatchTvKey("back");
                else performGlobalAction(GLOBAL_ACTION_BACK);
                return;
            }
            canvasAccX = 0f;
            canvasAccY = 0f;
            if (isCanvasDpadApp()) {
                LelaRemoteService svc = LelaRemoteService.getInstance();
                if (svc != null) svc.dispatchTvKey("ok");
                else sendNamedKey("ok");
                return;
            }
            setCursorVisible(true);
            scheduleHide();
            boolean focusOkOn = getSharedPreferences(LelaRemoteService.PREFS_NAME, MODE_PRIVATE)
                .getInt(LelaRemoteService.KEY_FOCUS_OK, 1) != 0;
            if (focusOkOn && tryFocusAndConfirmAtCursor()) return;
            if (tryAccessibleClickAtCursor()) return;
            Path path = new Path();
            path.moveTo(cursorX, cursorY);
            GestureDescription.Builder gb = new GestureDescription.Builder();
            gb.addStroke(new GestureDescription.StrokeDescription(path, 0, 50));
            dispatchGesture(gb.build(), null, null);
        });
    }

    private void tryHoverFocusAtCursor() {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return;
        long maxArea = (long) (screenW * screenH * 0.65f);
        AccessibilityNodeInfo best = findTargetNodeAt(root, Math.round(cursorX), Math.round(cursorY), true, maxArea);
        root.recycle();
        if (best == null) return;
        if (!best.isFocused()) {
            best.performAction(AccessibilityNodeInfo.ACTION_FOCUS);
        }
        best.recycle();
    }

    private boolean tryFocusAndConfirmAtCursor() {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;
        long maxArea = (long) (screenW * screenH * 0.65f);
        AccessibilityNodeInfo best = findTargetNodeAt(root, Math.round(cursorX), Math.round(cursorY), true, maxArea);
        root.recycle();
        if (best == null) return false;
        boolean focused = best.isFocused() || best.performAction(AccessibilityNodeInfo.ACTION_FOCUS);
        best.recycle();
        if (!focused) return false;
        mainHandler.postDelayed(() -> {
            LelaRemoteService svc = LelaRemoteService.getInstance();
            if (svc != null) svc.dispatchTvKey("ok");
            else sendNamedKey("ok");
        }, 55L);
        return true;
    }

    private boolean tryAccessibleClickAtCursor() {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;
        long maxArea = (long) (screenW * screenH * 0.65f);
        AccessibilityNodeInfo best = findTargetNodeAt(root, Math.round(cursorX), Math.round(cursorY), false, maxArea);
        root.recycle();
        if (best == null) return false;
        boolean ok = best.performAction(AccessibilityNodeInfo.ACTION_CLICK);
        best.recycle();
        return ok;
    }

    private AccessibilityNodeInfo findTargetNodeAt(
            AccessibilityNodeInfo node, int x, int y, boolean wantFocus, long maxArea) {
        if (node == null || !node.isVisibleToUser()) return null;
        Rect r = new Rect();
        node.getBoundsInScreen(r);
        if (!r.contains(x, y)) return null;

        long area = (long) Math.max(0, r.width()) * (long) Math.max(0, r.height());
        AccessibilityNodeInfo best = null;
        if (area > 0 && area <= maxArea) {
            boolean match = wantFocus
                ? (node.isFocusable() || hasAction(node, AccessibilityNodeInfo.ACTION_FOCUS))
                : (node.isClickable() || hasAction(node, AccessibilityNodeInfo.ACTION_CLICK));
            if (match) {
                best = AccessibilityNodeInfo.obtain(node);
            }
        }
        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            AccessibilityNodeInfo child = node.getChild(i);
            if (child == null) continue;
            AccessibilityNodeInfo sub = findTargetNodeAt(child, x, y, wantFocus, maxArea);
            child.recycle();
            if (sub != null) {
                if (best != null) best.recycle();
                best = sub;
            }
        }
        return best;
    }

    public void scrollAtCursor(int dx, int dy) {
        if (mainHandler == null || (dx == 0 && dy == 0)) return;
        mainHandler.post(() -> {
            pendingScrollDx += dx;
            pendingScrollDy += dy;
            if (!scrollFlushScheduled) {
                scrollFlushScheduled = true;
                mainHandler.postDelayed(flushScrollTask, 80L);
            }
        });
    }

    private void flushScroll() {
        int dx = pendingScrollDx;
        int dy = pendingScrollDy;
        pendingScrollDx = 0;
        pendingScrollDy = 0;
        scrollFlushScheduled = false;
        if (dx == 0 && dy == 0) return;

        updateScreenMetrics();
        if (isCanvasDpadApp()) {
            String dirKey = (Math.abs(dy) >= Math.abs(dx))
                ? (dy < 0 ? "down" : "up")
                : (dx < 0 ? "right" : "left");
            dispatchDirectionKey(dirKey);
            return;
        }
        if (tryAccessibleScroll(dx, dy)) return;

        float sx = cursorVisible ? cursorX : screenW * 0.5f;
        float sy = cursorVisible ? cursorY : screenH * 0.5f;
        sx = Math.max(100f, Math.min(screenW - 100f, sx));
        sy = Math.max(100f, Math.min(screenH - 100f, sy));

        float ex = sx;
        float ey = sy;
        if (Math.abs(dy) >= Math.abs(dx)) {
            float dist = Math.max(220f, Math.min(screenH * 0.52f, Math.abs(dy) * 140f));
            float dir = (dy < 0) ? -1f : 1f;
            float half = dist * 0.5f;
            sy = Math.max(100f, Math.min(screenH - 100f, sy - dir * half));
            ey = Math.max(100f, Math.min(screenH - 100f, sy + dir * dist));
        } else {
            float dist = Math.max(260f, Math.min(screenW * 0.45f, Math.abs(dx) * 160f));
            float dir = (dx < 0) ? -1f : 1f;
            float half = dist * 0.5f;
            sx = Math.max(100f, Math.min(screenW - 100f, sx - dir * half));
            ex = Math.max(100f, Math.min(screenW - 100f, sx + dir * dist));
        }

        if (Math.abs(ex - sx) < 8f && Math.abs(ey - sy) < 8f) return;
        Path path = new Path();
        path.moveTo(sx, sy);
        path.lineTo(ex, ey);
        GestureDescription.Builder gb = new GestureDescription.Builder();
        gb.addStroke(new GestureDescription.StrokeDescription(path, 0, 170));
        dispatchGesture(gb.build(), null, null);
    }

    private boolean tryAccessibleScroll(int dx, int dy) {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;

        int actionId;
        if (Math.abs(dy) >= Math.abs(dx)) {
            actionId = (dy < 0)
                ? AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_DOWN.getId()
                : AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_UP.getId();
        } else {
            actionId = (dx < 0)
                ? AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_RIGHT.getId()
                : AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_LEFT.getId();
        }

        AccessibilityNodeInfo bestCursorMatch = findScrollableNode(root, actionId, true, new int[] { -1 });
        AccessibilityNodeInfo bestAny = (bestCursorMatch == null)
            ? findScrollableNode(root, actionId, false, new int[] { -1 })
            : null;
        root.recycle();

        AccessibilityNodeInfo target = (bestCursorMatch != null) ? bestCursorMatch : bestAny;
        if (target == null) return false;

        boolean ok = target.performAction(actionId);
        target.recycle();
        return ok;
    }

    private AccessibilityNodeInfo findScrollableNode(
            AccessibilityNodeInfo node, int actionId, boolean requireCursorHit, int[] bestAreaOut) {
        if (node == null) return null;
        AccessibilityNodeInfo best = null;
        int bestDepthArea = bestAreaOut[0];

        if (node.isVisibleToUser()) {
            Rect r = new Rect();
            node.getBoundsInScreen(r);
            boolean hit = !requireCursorHit || (cursorVisible && r.contains(Math.round(cursorX), Math.round(cursorY)));
            if (hit && hasAction(node, actionId)) {
                int area = Math.max(1, r.width() * r.height());
                if (requireCursorHit) {
                    // Deepest node containing cursor wins; children checked below override parent.
                    best = AccessibilityNodeInfo.obtain(node);
                    bestDepthArea = area;
                } else if (area > bestDepthArea) {
                    best = AccessibilityNodeInfo.obtain(node);
                    bestDepthArea = area;
                }
            }
        }

        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            AccessibilityNodeInfo child = node.getChild(i);
            if (child == null) continue;
            int[] childMetric = new int[] { requireCursorHit ? -1 : bestDepthArea };
            AccessibilityNodeInfo sub = findScrollableNode(child, actionId, requireCursorHit, childMetric);
            child.recycle();
            if (sub != null) {
                if (best != null) best.recycle();
                best = sub;
                bestDepthArea = childMetric[0];
            }
        }
        bestAreaOut[0] = bestDepthArea;
        return best;
    }

    private static boolean hasAction(AccessibilityNodeInfo node, int actionId) {
        List<AccessibilityNodeInfo.AccessibilityAction> actions = node.getActionList();
        if (actions == null) return false;
        for (AccessibilityNodeInfo.AccessibilityAction a : actions) {
            if (a.getId() == actionId) return true;
        }
        return false;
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
