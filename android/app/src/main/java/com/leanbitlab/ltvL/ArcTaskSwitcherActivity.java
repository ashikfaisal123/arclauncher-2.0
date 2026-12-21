package com.omeda.arc;

import android.app.Activity;
import android.app.ActivityManager;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.BaseAdapter;
import android.widget.Button;
import android.widget.GridView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.List;
import java.util.concurrent.Executors;

/** TV app switcher for the remote's Menu hold shortcut. */
public final class ArcTaskSwitcherActivity extends Activity {
    private final java.util.concurrent.ExecutorService worker = Executors.newSingleThreadExecutor();
    private List<ArcRecentTasks.Task> tasks = List.of();
    private TextView status;
    private Button closeAll;
    private GridView grid;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        var content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setBackgroundColor(0xFF10141C);
        content.setPadding(dp(32), dp(22), dp(32), dp(22));

        var title = new TextView(this);
        title.setText("Running apps");
        title.setTextColor(Color.WHITE);
        title.setTextSize(27);
        content.addView(title);

        status = new TextView(this);
        status.setTextColor(0xFFC9D3E3);
        status.setTextSize(15);
        status.setPadding(0, dp(6), 0, dp(8));
        content.addView(status);

        grid = new GridView(this);
        grid.setNumColumns(GridView.AUTO_FIT);
        grid.setColumnWidth(dp(170));
        grid.setHorizontalSpacing(dp(12));
        grid.setVerticalSpacing(dp(12));
        grid.setStretchMode(GridView.STRETCH_COLUMN_WIDTH);
        grid.setDrawSelectorOnTop(true);
        var focus = new GradientDrawable();
        focus.setColor(Color.TRANSPARENT);
        focus.setCornerRadius(dp(16));
        focus.setStroke(dp(2), 0xFFA7D9F7);
        grid.setSelector(focus);
        grid.setAdapter(new TaskAdapter());
        grid.setOnItemClickListener((parent, view, index, id) -> resumeTask(tasks.get(index)));
        content.addView(grid, new LinearLayout.LayoutParams(-1, 0, 1));

        closeAll = new Button(this);
        closeAll.setAllCaps(false);
        closeAll.setText("Force close all apps");
        closeAll.setOnClickListener(view -> forceClose());
        var footer = new LinearLayout.LayoutParams(-2, -2);
        footer.topMargin = dp(14);
        footer.gravity = Gravity.CENTER_HORIZONTAL;
        content.addView(closeAll, footer);
        setContentView(content);
        var insets = getWindow().getDecorView().getWindowInsetsController();
        if (insets != null) insets.hide(WindowInsets.Type.systemBars());
        loadTasks();
    }

    private int dp(int value) {
        return Math.round(TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP, value, getResources().getDisplayMetrics()));
    }

    private void loadTasks() {
        status.setText("Loading running apps…");
        closeAll.setEnabled(false);
        worker.execute(() -> {
            try {
                var available = ArcRecentTasks.load(getPackageName());
                runOnUiThread(() -> {
                    if (isDestroyed()) return;
                    tasks = available;
                    ((BaseAdapter) grid.getAdapter()).notifyDataSetChanged();
                    status.setText(tasks.isEmpty() ? "No running app windows" : "");
                    closeAll.setEnabled(true);
                    if (tasks.isEmpty()) closeAll.requestFocus();
                    else grid.requestFocus();
                });
            } catch (Exception failure) {
                runOnUiThread(() -> {
                    if (!isDestroyed()) status.setText("Running apps unavailable. Root access is required.");
                });
            }
        });
    }

    private void resumeTask(ArcRecentTasks.Task task) {
        try {
            getSystemService(ActivityManager.class).moveTaskToFront(task.id(), 0);
            finish();
        } catch (RuntimeException unavailable) {
            status.setText("Could not reopen this app.");
        }
    }

    private void forceClose() {
        closeAll.setEnabled(false);
        status.setText("Closing apps…");
        worker.execute(() -> {
            try {
                int total = RunningAppsCleanup.close();
                runOnUiThread(() -> {
                    if (isDestroyed()) return;
                    tasks = List.of();
                    ((BaseAdapter) grid.getAdapter()).notifyDataSetChanged();
                    status.setText(total == 1 ? "Closed 1 app" : "Closed " + total + " apps");
                });
            } catch (Exception failure) {
                runOnUiThread(() -> {
                    if (isDestroyed()) return;
                    status.setText("Could not force close apps. Check Arc's root access.");
                    closeAll.setEnabled(true);
                    closeAll.requestFocus();
                });
            }
        });
    }

    @Override protected void onDestroy() {
        worker.shutdownNow();
        super.onDestroy();
    }

    private final class TaskAdapter extends BaseAdapter {
        @Override public int getCount() { return tasks.size(); }
        @Override public ArcRecentTasks.Task getItem(int index) { return tasks.get(index); }
        @Override public long getItemId(int index) { return getItem(index).id(); }

        @Override
        public View getView(int index, View recycled, ViewGroup parent) {
            var card = new LinearLayout(ArcTaskSwitcherActivity.this);
            card.setOrientation(LinearLayout.VERTICAL);
            card.setGravity(Gravity.CENTER);
            card.setPadding(dp(10), dp(12), dp(10), dp(12));
            var background = new GradientDrawable();
            background.setColor(0xFF222B39);
            background.setCornerRadius(dp(16));
            card.setBackground(background);
            var task = getItem(index);
            var icon = new ImageView(ArcTaskSwitcherActivity.this);
            var label = new TextView(ArcTaskSwitcherActivity.this);
            label.setTextColor(Color.WHITE);
            label.setTextSize(15);
            label.setGravity(Gravity.CENTER);
            label.setPadding(0, dp(8), 0, 0);
            try {
                var packages = getPackageManager();
                var app = packages.getApplicationInfo(task.component().getPackageName(), 0);
                icon.setImageDrawable(packages.getApplicationIcon(app));
                label.setText(packages.getApplicationLabel(app));
            } catch (PackageManager.NameNotFoundException missing) {
                icon.setImageResource(android.R.drawable.ic_menu_view);
                label.setText(task.component().getPackageName());
            }
            card.addView(icon, new LinearLayout.LayoutParams(dp(46), dp(46)));
            card.addView(label);
            return card;
        }
    }
}
