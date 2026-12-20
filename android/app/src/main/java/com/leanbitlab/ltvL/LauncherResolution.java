package com.omeda.arc;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.view.Display;
import android.view.Gravity;
import android.widget.FrameLayout;

import java.util.Map;
import java.util.function.DoubleConsumer;

import io.flutter.embedding.android.FlutterView;

final class LauncherResolution {
    private static final String KEY = "height";
    private final Activity activity;
    private final SharedPreferences preferences;
    private final FrameLayout viewport;
    private final FlutterView surface;
    private final DoubleConsumer onScaleChanged;

    LauncherResolution(Activity activity, DoubleConsumer onScaleChanged) {
        this.activity = activity;
        this.onScaleChanged = onScaleChanged;
        preferences = activity.getSharedPreferences("arc_resolution", Context.MODE_PRIVATE);
        viewport = activity.findViewById(android.R.id.content);
        surface = (FlutterView) viewport.getChildAt(0);
        surface.setPivotX(0);
        surface.setPivotY(0);
        viewport.addOnLayoutChangeListener((view, left, top, right, bottom,
                oldLeft, oldTop, oldRight, oldBottom) -> apply());
        apply();
    }

    @SuppressWarnings("deprecation")
    Map<String, Object> status() {
        Display.Mode output = activity.getWindowManager().getDefaultDisplay().getMode();
        return Map.of("selected", preferences.getInt(KEY, 0),
                "width", output.getPhysicalWidth(), "height", output.getPhysicalHeight(),
                "renderWidth", surface.getWidth(), "renderHeight", surface.getHeight());
    }

    boolean set(int height) {
        if (height != 0 && height != 1080 && height != 2160) return false;
        preferences.edit().putInt(KEY, height).apply();
        apply();
        return true;
    }

    double scale() {
        return surface.getScaleX();
    }

    private void apply() {
        int height = preferences.getInt(KEY, 0);
        boolean automatic = height != 1080 && height != 2160;
        int width = height * 16 / 9;
        int layoutWidth = automatic ? FrameLayout.LayoutParams.MATCH_PARENT : width;
        int layoutHeight = automatic ? FrameLayout.LayoutParams.MATCH_PARENT : height;
        FrameLayout.LayoutParams existing = (FrameLayout.LayoutParams) surface.getLayoutParams();
        if (existing.width != layoutWidth || existing.height != layoutHeight) {
            surface.setLayoutParams(new FrameLayout.LayoutParams(
                    layoutWidth, layoutHeight, Gravity.TOP | Gravity.LEFT));
        }

        // Flutter renders at the selected size. Android composites that surface into the
        // real window and maps pointer input back through the inverse transform.
        int windowWidth = viewport.getWidth();
        int windowHeight = viewport.getHeight();
        boolean fit = !automatic && windowWidth > 0 && windowHeight > 0;
        float scale = fit ? Math.min((float) windowWidth / width, (float) windowHeight / height) : 1;
        boolean changed = scale != surface.getScaleX();
        surface.setScaleX(scale);
        surface.setScaleY(scale);
        surface.setTranslationX(fit ? (windowWidth - width * scale) / 2 : 0);
        surface.setTranslationY(fit ? (windowHeight - height * scale) / 2 : 0);
        if (changed) onScaleChanged.accept(scale);
    }
}
