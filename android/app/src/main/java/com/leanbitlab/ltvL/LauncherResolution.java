package com.omeda.arc;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.hardware.display.DisplayManager;
import android.os.Handler;
import android.os.Looper;
import android.view.Display;

import java.util.Map;

final class LauncherResolution implements DisplayManager.DisplayListener {
    private static final String KEY = "height";
    private final Activity activity;
    private final DisplayManager displays;
    private final SharedPreferences preferences;
    private boolean listening;

    LauncherResolution(Activity activity) {
        this.activity = activity;
        displays = activity.getSystemService(DisplayManager.class);
        preferences = activity.getSharedPreferences("arc_resolution", Context.MODE_PRIVATE);
    }

    void start() {
        if (!listening) {
            displays.registerDisplayListener(this, new Handler(Looper.getMainLooper()));
            listening = true;
        }
        apply();
    }

    void stop() {
        if (listening) displays.unregisterDisplayListener(this);
        listening = false;
    }

    Map<String, Object> status() {
        Display display = display();
        Display.Mode active = display.getMode();
        return Map.of("selected", preferences.getInt(KEY, 0),
                "width", active.getPhysicalWidth(), "height", active.getPhysicalHeight(),
                "supports1080p", findMode(display, 1080) != 0,
                "supports2160p", findMode(display, 2160) != 0);
    }

    boolean set(int height) {
        if (height != 0 && height != 1080 && height != 2160) return false;
        if (height != 0 && findMode(display(), height) == 0) return false;
        preferences.edit().putInt(KEY, height).apply();
        apply();
        return true;
    }

    @SuppressWarnings("deprecation")
    private Display display() {
        return activity.getWindowManager().getDefaultDisplay();
    }

    private void apply() {
        int preferred = findMode(display(), preferences.getInt(KEY, 0));
        var window = activity.getWindow();
        var attributes = window.getAttributes();
        if (attributes.preferredDisplayModeId == preferred) return;
        attributes.preferredDisplayModeId = preferred;
        window.setAttributes(attributes);
    }

    private static int findMode(Display display, int height) {
        if (height == 0) return 0;
        int width = height == 1080 ? 1920 : 3840;
        Display.Mode active = display.getMode();
        Display.Mode best = null;
        float bestDistance = Float.MAX_VALUE;
        for (Display.Mode mode : display.getSupportedModes()) {
            if (mode.getPhysicalWidth() != width || mode.getPhysicalHeight() != height) continue;
            if (mode.getModeId() == active.getModeId()) return mode.getModeId();
            float distance = Math.abs(mode.getRefreshRate() - active.getRefreshRate());
            if (distance < bestDistance) {
                best = mode;
                bestDistance = distance;
            }
        }
        return best == null ? 0 : best.getModeId();
    }

    @Override public void onDisplayAdded(int id) { apply(); }
    @Override public void onDisplayRemoved(int id) { apply(); }
    @Override public void onDisplayChanged(int id) {
        if (id == display().getDisplayId()) apply();
    }
}
