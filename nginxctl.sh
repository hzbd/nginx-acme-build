#!/usr/bin/env bash

# ==============================================================================
# NGINX Portable Instance Control Script (Linux & macOS)
#
# Description: Manage a self-contained NGINX + ACME instance across Linux
#              (Debian, Ubuntu) and macOS without editing paths manually.
# ==============================================================================

set -euo pipefail

# --- Resolve Portable Installation Directory ---
# Follows symlinks portably on both Linux (GNU) and macOS (BSD/Bash 3.2+).
resolve_script_dir() {
    local source="${BASH_SOURCE[0]}"
    local dir
    while [ -L "$source" ]; do
        dir="$(cd -P "$(dirname "$source")" && pwd)"
        source="$(readlink "$source")"
        case "$source" in
            /*) ;;
            *) source="$dir/$source" ;;
        esac
    done
    cd -P "$(dirname "$source")" && pwd
}

# Defaults to the directory containing this script.
# Override via environment variables if needed (e.g., NGINX_HOME=/opt/nginx_acme).
NGINX_HOME="${NGINX_HOME:-$(resolve_script_dir)}"
NGINX_HOME="${NGINX_HOME%/}"
[ -n "$NGINX_HOME" ] || NGINX_HOME="/"

NGINX_BIN="${NGINX_BIN:-$NGINX_HOME/sbin/nginx}"
NGINX_CONF="${NGINX_CONF:-nginx.conf}"
PID_FILE="${PID_FILE:-$NGINX_HOME/run/nginx.pid}"

OS_TYPE="$(uname -s)"

# --- Validation ---
if [ ! -d "$NGINX_HOME" ]; then
    echo "Error: NGINX home directory not found at '$NGINX_HOME'" >&2
    exit 1
fi

cd "$NGINX_HOME"

if [ ! -x "$NGINX_BIN" ]; then
    echo "Error: NGINX binary not found or not executable at '$NGINX_BIN'" >&2
    exit 1
fi

# --- Helper Functions ---
usage() {
    cat <<EOF
Usage: $0 {start|stop|quit|reload|restart|reopen|test|status|version}
Commands:
  start   - Start NGINX (tests config first)
  stop    - Stop NGINX immediately (fast shutdown)
  quit    - Stop NGINX gracefully
  reload  - Reload configuration (tests config first)
  restart - Restart NGINX gracefully (tests config first)
  reopen  - Reopen log files
  test    - Test NGINX configuration
  status  - Show NGINX process status
  version - Show NGINX version and compile-time modules

Environment overrides:
  NGINX_HOME  Installation root (default: script directory)
  NGINX_CONF  Config path relative to NGINX_HOME or absolute (default: nginx.conf)
  PID_FILE    PID file path (default: \$NGINX_HOME/run/nginx.pid)
EOF
    exit 1
}

ensure_runtime_dirs() {
    mkdir -p \
        "$NGINX_HOME/logs" \
        "$NGINX_HOME/run" \
        "$NGINX_HOME/acme" \
        "$NGINX_HOME/temp/body" \
        "$NGINX_HOME/temp/proxy" \
        "$NGINX_HOME/temp/fastcgi" \
        "$NGINX_HOME/temp/scgi" \
        "$NGINX_HOME/temp/uwsgi"
}

print_macos_hint() {
    if [ "$OS_TYPE" = "Darwin" ]; then
        echo "Hint (macOS): Ensure Homebrew runtime libraries are installed: brew install openssl@3 pcre2" >&2
    fi
}

read_pid() {
    if [ ! -f "$PID_FILE" ]; then
        return 1
    fi
    local pid
    pid="$(tr -d '[:space:]' < "$PID_FILE" 2>/dev/null || true)"
    case "$pid" in
        ''|*[!0-9]*)
            return 1
            ;;
        *)
            printf '%s\n' "$pid"
            return 0
            ;;
    esac
}

is_pid_running() {
    local pid="$1"
    ps -p "$pid" >/dev/null 2>&1
}

get_running_pid() {
    local pid
    if pid="$(read_pid)" && is_pid_running "$pid"; then
        printf '%s\n' "$pid"
        return 0
    fi
    return 1
}

wait_for_exit() {
    local pid="$1"
    local timeout="${2:-10}"
    local elapsed=0
    while is_pid_running "$pid"; do
        if [ "$elapsed" -ge "$timeout" ]; then
            return 1
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    return 0
}

test_config() {
    ensure_runtime_dirs
    echo "Testing NGINX configuration..."
    if ! "$NGINX_BIN" -p "$NGINX_HOME" -t -c "$NGINX_CONF"; then
        print_macos_hint
        return 1
    fi
    return 0
}

do_start() {
    local pid
    if pid="$(get_running_pid)"; then
        echo "NGINX is already running (PID: $pid)."
        return 0
    fi

    if ! test_config; then
        echo "Error: Configuration test failed. NGINX not started." >&2
        exit 1
    fi

    echo "Configuration is OK. Starting NGINX..."
    if ! "$NGINX_BIN" -p "$NGINX_HOME" -c "$NGINX_CONF"; then
        print_macos_hint
        exit 1
    fi
    echo "NGINX started."
}

do_stop() {
    local signal="$1"
    local label="$2"
    local timeout="$3"
    local pid

    if ! pid="$(get_running_pid)"; then
        echo "NGINX is not running."
        return 0
    fi

    echo "Stopping NGINX ($label, PID: $pid)..."
    "$NGINX_BIN" -p "$NGINX_HOME" -c "$NGINX_CONF" -s "$signal"

    if wait_for_exit "$pid" "$timeout"; then
        echo "NGINX stopped."
    else
        echo "Warning: NGINX (PID: $pid) did not exit within ${timeout}s." >&2
        return 1
    fi
}

do_reload() {
    local pid
    if ! pid="$(get_running_pid)"; then
        echo "Error: NGINX is not running." >&2
        exit 1
    fi

    if ! test_config; then
        echo "Error: Configuration test failed. NGINX not reloaded." >&2
        exit 1
    fi

    echo "Configuration is OK. Reloading NGINX (PID: $pid)..."
    "$NGINX_BIN" -p "$NGINX_HOME" -c "$NGINX_CONF" -s reload
    echo "NGINX reloaded."
}

do_reopen() {
    local pid
    if ! pid="$(get_running_pid)"; then
        echo "Error: NGINX is not running." >&2
        exit 1
    fi

    echo "Reopening NGINX log files (PID: $pid)..."
    "$NGINX_BIN" -p "$NGINX_HOME" -c "$NGINX_CONF" -s reopen
    echo "NGINX log files reopened."
}

do_status() {
    local pid
    if pid="$(get_running_pid)"; then
        echo "NGINX is running (master PID: $pid, OS: $OS_TYPE, home: $NGINX_HOME)"
        ps -axo pid=,ppid=,user=,etime=,args= | awk -v m="$pid" '
            BEGIN {
                printf "%-8s %-8s %-12s %-12s %s\n", "PID", "PPID", "USER", "ELAPSED", "COMMAND"
            }
            $1 == m || $2 == m {
                p = $1; pp = $2; u = $3; e = $4
                $1 = $2 = $3 = $4 = ""
                sub(/^[[:space:]]+/, "")
                printf "%-8s %-8s %-12s %-12s %s\n", p, pp, u, e, $0
            }
        '
        return 0
    fi

    if pid="$(read_pid)"; then
        echo "NGINX is not running (stale PID file: $PID_FILE, PID: $pid)."
    else
        echo "NGINX is not running."
    fi
    return 1
}

# --- Main Control Logic ---
if [ "$#" -lt 1 ]; then
    usage
fi

case "$1" in
    start)
        do_start
        ;;
    stop)
        do_stop stop "fast shutdown" 10
        ;;
    quit)
        do_stop quit "graceful shutdown" 30
        ;;
    reload)
        do_reload
        ;;
    restart)
        if ! test_config; then
            echo "Error: Configuration test failed. NGINX not restarted." >&2
            exit 1
        fi
        if get_running_pid >/dev/null; then
            do_stop quit "graceful shutdown" 30 || do_stop stop "fast shutdown" 10
        fi
        do_start
        ;;
    reopen)
        do_reopen
        ;;
    test)
        test_config
        ;;
    status)
        do_status
        ;;
    version)
        if ! "$NGINX_BIN" -V; then
            print_macos_hint
            exit 1
        fi
        ;;
    *)
        usage
        ;;
esac

exit 0
