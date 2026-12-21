package com.omeda.arc;

import android.content.ComponentName;
import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Pattern;

final class ArcRecentTasks {
    record Task(int id, ComponentName component) {}
    private static final Pattern TASK = Pattern.compile("Recent #\\d+: Task\\{\\S+ #(\\d+) type=(standard|undefined)\\b");
    private static final Pattern COMPONENT = Pattern.compile("\\bcmp=([A-Za-z0-9_.$/]+)");
    private static final String LIST = """
            user=$(am get-current-user)
            case "$user" in ''|*[!0-9]*) exit 1;; esac
            echo "$user"
            timeout 8 dumpsys activity recents |
                grep -E 'Recent #[0-9]+: Task|^[[:space:]]+(userId=|intent=|mRootProcess=)' | head -n 500
            """;

    private ArcRecentTasks() {}

    static List<Task> load(String ownPackage) throws IOException {
        var process = new ProcessBuilder("su", "-c", LIST).redirectErrorStream(true).start();
        try (var reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String user = reader.readLine();
            if (user == null || !user.matches("[0-9]+")) throw new IOException("Task list unavailable");
            var results = new ArrayList<Task>();
            String line;
            int id = -1;
            boolean sameUser = false;
            ComponentName component = null;
            while ((line = reader.readLine()) != null) {
                if (line.contains("Recent #")) {
                    var match = TASK.matcher(line);
                    id = match.find() ? Integer.parseInt(match.group(1)) : -1;
                    sameUser = false;
                    component = null;
                } else if (id >= 0) {
                    String entry = line.stripLeading();
                    if (entry.startsWith("userId=")) {
                        sameUser = entry.startsWith("userId=" + user + " ");
                    } else if (sameUser && entry.startsWith("intent=")) {
                        var match = COMPONENT.matcher(entry);
                        if (match.find()) component = ComponentName.unflattenFromString(match.group(1));
                    } else if (sameUser && component != null && entry.startsWith("mRootProcess=ProcessRecord")
                            && !ownPackage.equals(component.getPackageName())) {
                        results.add(new Task(id, component));
                        if (results.size() >= 24) break;
                    }
                }
            }
            return results;
        } finally {
            process.destroy();
        }
    }
}
