package com.mojang.minecraftpe.platforms;

import android.app.Activity;
import android.content.Context;
import android.graphics.PixelFormat;
import android.os.Handler;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;

/**
 * Attaches Apollon's transparent GLES UI directly to Minecraft's Activity
 * content. No TYPE_APPLICATION/TYPE_APPLICATION_OVERLAY windows are created.
 */
public final class Platform1 {
    private static FrameLayout container;
    private static View touchView;
    private static Platform2 display;
    private static Handler handler;
    private static Runnable boundsUpdater;
    private static Activity host;

    private Platform1() {}

    public static synchronized void initialize(Context context) {
        if (!(context instanceof Activity)) {
            throw new IllegalArgumentException("Minecraft context must be an Activity");
        }

        Activity activity = (Activity) context;
        if (container != null && host == activity && container.getParent() != null) {
            return;
        }
        cleanup();

        System.loadLibrary("ReverseSigma");

        host = activity;
        container = new FrameLayout(activity);
        container.setClipChildren(false);
        container.setClipToPadding(false);

        display = new Platform2(activity);
        display.setZOrderOnTop(true);
        display.getHolder().setFormat(PixelFormat.TRANSLUCENT);
        FrameLayout.LayoutParams displayParams = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT);
        container.addView(display, displayParams);

        touchView = new View(activity);
        touchView.setBackgroundColor(android.graphics.Color.TRANSPARENT);
        touchView.setClickable(true);
        touchView.setOnTouchListener((view, event) -> {
            int action = event.getActionMasked();
            switch (action) {
                case MotionEvent.ACTION_DOWN:
                case MotionEvent.ACTION_MOVE:
                case MotionEvent.ACTION_UP:
                case MotionEvent.ACTION_CANCEL:
                    Platform2.MotionEventClick(
                            action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_MOVE,
                            event.getRawX(), event.getRawY());
                    return true;
                default:
                    return true;
            }
        });
        FrameLayout.LayoutParams touchParams = new FrameLayout.LayoutParams(1, 1);
        container.addView(touchView, touchParams);

        activity.addContentView(container, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT));

        handler = new Handler(activity.getMainLooper());
        boundsUpdater = new Runnable() {
            @Override public void run() {
                if (host != activity || container == null || touchView == null) return;
                try {
                    String[] rect = Platform2.getWindowRect().split("\\|");
                    if (rect.length == 4) {
                        int x = Integer.parseInt(rect[0]);
                        int y = Integer.parseInt(rect[1]);
                        int width = Integer.parseInt(rect[2]);
                        int height = Integer.parseInt(rect[3]);
                        FrameLayout.LayoutParams params = (FrameLayout.LayoutParams)
                                touchView.getLayoutParams();
                        if (params.width != width || params.height != height
                                || params.leftMargin != x || params.topMargin != y) {
                            params.width = Math.max(1, width);
                            params.height = Math.max(1, height);
                            params.leftMargin = x;
                            params.topMargin = y;
                            touchView.setLayoutParams(params);
                        }
                    }
                } catch (RuntimeException ignored) {
                    // Native UI may not have published its hit rectangle yet.
                }
                handler.postDelayed(this, 20L);
            }
        };
        handler.post(boundsUpdater);
    }

    public static synchronized void shutdown() {
        cleanup();
    }

    private static void cleanup() {
        if (handler != null && boundsUpdater != null) {
            handler.removeCallbacks(boundsUpdater);
        }
        if (container != null && container.getParent() instanceof android.view.ViewGroup) {
            ((android.view.ViewGroup) container.getParent()).removeView(container);
        }
        if (display != null) {
            display.onPause();
        }
        handler = null;
        boundsUpdater = null;
        touchView = null;
        display = null;
        container = null;
        host = null;
    }
}
