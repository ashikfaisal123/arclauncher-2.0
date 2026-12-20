package com.omeda.arc;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.util.concurrent.TimeUnit;

final class RunningAppsCleanup {
    private static final String COMMAND = """
            [ "$(id -u)" = 0 ] || exit 1
            user=$(am get-current-user)
            case "$user" in ''|*[!0-9]*) exit 1;; esac
            ime=$(settings --user "$user" get secure default_input_method)
            home=$(cmd package resolve-activity --brief --user "$user" \
                -a android.intent.action.MAIN -c android.intent.category.HOME | tail -n 1)
            running=$(ps -A -o UID | awk '$1 ~ /^[0-9]+$/ {print $1}' | sort -u)
            packages=$(pm list packages -3 -U --user "$user") || exit 1
            recent=$(dumpsys activity recents)
            closed=0
            while read -r entry app_uid; do
                package=${entry#package:}
                case "$package" in
                    ''|local.minipc.arc|local.minipc.arc.*|"${ime%%/*}"|"${home%%/*}") continue;;
                esac
                if printf '%s\n' "$running" | grep -Fxq "${app_uid#uid:}"; then
                    if am force-stop --user "$user" "$package" >/dev/null 2>&1; then
                        closed=$((closed + 1))
                        tasks=$(printf '%s\n' "$recent" | awk \
                            -v affinity="A=${app_uid#uid:}:$package" '
                            /Recent #[0-9]+: Task/ {
                                for (i = 2; i + 2 <= NF; i++) {
                                    owner = $(i+2)
                                    sub(/}$/, "", owner)
                                    if ($i ~ /^#[0-9]+$/ && $(i+1) == "type=standard" &&
                                        owner == affinity) print substr($i, 2)
                                }
                            }')
                        for task in $tasks; do
                            am stack remove "$task" >/dev/null 2>&1
                        done
                    fi
                fi
            done <<EOF
            $packages
            EOF
            printf '%s\n' "$closed"
            """;

    private RunningAppsCleanup() {}

    static int close() throws IOException, InterruptedException {
        Process process = new ProcessBuilder("su", "-c", COMMAND)
                .redirectErrorStream(true).start();
        try {
            if (!process.waitFor(30, TimeUnit.SECONDS) || process.exitValue() != 0) {
                throw new IOException("App cleanup is unavailable");
            }
            try (var output = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String count = output.readLine();
                if (count == null || !count.matches("[0-9]+")) {
                    throw new IOException("App cleanup returned no count");
                }
                return Integer.parseInt(count);
            }
        } finally {
            if (process.isAlive()) process.destroyForcibly();
        }
    }
}
