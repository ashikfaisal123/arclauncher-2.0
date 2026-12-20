package com.omeda.arc;

import android.app.Activity;
import android.graphics.Point;
import android.util.Log;
import android.view.Display;

import java.io.IOException;
import java.util.Map;
import java.util.concurrent.TimeUnit;

final class LauncherResolution {
    private final Activity activity;

    LauncherResolution(Activity activity) {
        this.activity = activity;
    }

    @SuppressWarnings("deprecation")
    Map<String, Object> status() {
        Display display = activity.getWindowManager().getDefaultDisplay();
        Display.Mode output = display.getMode();
        Point logical = new Point();
        display.getRealSize(logical);
        return Map.of("width", output.getPhysicalWidth(), "height", output.getPhysicalHeight(),
                "renderWidth", logical.x, "renderHeight", logical.y);
    }

    // Called only for an explicit selection. Android owns the override and its lifetime.
    boolean set(int height) {
        String target = switch (height) {
            case 0 -> "reset";
            case 1080 -> "1920x1080";
            case 2160 -> "3840x2160";
            default -> null;
        };
        if (target == null) return false;
        String script = """
                wm=/system/bin/wm
                sizes=$("$wm" size) || exit 1
                densities=$("$wm" density) || exit 1
                previous_size=$(printf '%s\\n' "$sizes" | sed -n 's/^Override size: //p')
                previous_density=$(printf '%s\\n' "$densities" | sed -n 's/^Override density: //p')
                physical=$(printf '%s\\n' "$sizes" | sed -n 's/^Physical size: //p')
                base_density=$(printf '%s\\n' "$densities" | sed -n 's/^Physical density: //p')
                density=reset
                if [ "$1" != reset ]; then
                    base_height=${physical#*x}
                    case "$base_height:$base_density" in
                        *[!0-9:]*|:*|*:) exit 1 ;;
                    esac
                    [ "$base_height" -gt 0 ] && [ "$base_density" -gt 0 ] || exit 1
                    density=$(( (base_density * $2 + base_height / 2) / base_height ))
                fi
                "$wm" size "$1" || exit 1
                if "$wm" density "$density"; then
                    actual_size=$("$wm" size | sed -n 's/^Override size: //p')
                    actual_density=$("$wm" density | sed -n 's/^Override density: //p')
                    expected_size=$1
                    expected_density=$density
                    if [ "$1" = reset ]; then
                        expected_size=$physical
                        expected_density=$base_density
                    fi
                    if [ "${actual_size:-$physical}" = "$expected_size" ] &&
                       [ "${actual_density:-$base_density}" = "$expected_density" ]; then
                        exit 0
                    fi
                fi
                "$wm" size "${previous_size:-reset}"
                "$wm" density "${previous_density:-reset}"
                exit 1
                """;
        Process command = null;
        try {
            // The size and requested height above come from a fixed list, never from text input.
            String arguments = "set -- " + target + " " + height + "\n";
            command = new ProcessBuilder("su", "-c", arguments + script)
                    .redirectErrorStream(true)
                    .start();
            return command.waitFor(20, TimeUnit.SECONDS) && command.exitValue() == 0;
        } catch (IOException unavailable) {
            Log.w("ArcResolution", "Window manager override unavailable", unavailable);
            return false;
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            return false;
        } finally {
            if (command != null) command.destroy();
        }
    }
}
