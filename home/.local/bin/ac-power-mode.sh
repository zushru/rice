#!/bin/sh
# Switch between max-performance (AC) and powersave (battery) settings.
#
# Usage:
#   ac-power-mode.sh [ac|battery|auto]   apply once (auto = read AC adapter state)
#   ac-power-mode.sh --watch             apply now, then re-apply whenever the
#                                        AC adapter state changes
#
# AC:      PowerProfilesDaemon = performance (EPP performance, turbo untouched)
#          scx_lavd --performance --pinned-slice-us 500
# Battery: PowerProfilesDaemon = power-saver (EPP power)
#          scx_lavd --powersave --pinned-slice-us 500
#
# PowerProfilesDaemon switches scx_loader itself when the profile changes
# (performance -> Gaming, power-saver -> PowerSave), so the normal path is:
# set the profile, then verify/wait for the scheduler to follow. If PPD does
# not do it (integration disabled, profile already set, scheduler changed
# manually), the script falls back to stopping/starting scx_lavd directly.
#
# Manual profile/scheduler changes are left alone: the watcher only acts when
# the AC adapter state changes (or when the script is run explicitly).
#
# Exit codes: 0 = applied / already in desired state, 1 = failed, 2 = usage or AC read error.

set -u
PATH=/usr/bin:/bin

AC=/sys/class/power_supply/ADP1/online
SCHED_STATE=/sys/kernel/sched_ext/state
SCHED=scx_lavd
LOADER_DEST=org.scx.Loader
LOADER_OBJ=/org/scx/Loader
LOADER_IFACE=org.scx.Loader

AC_PROFILE=performance
BAT_PROFILE=power-saver
AC_ARGS='--performance --pinned-slice-us 500'
BAT_ARGS='--powersave --pinned-slice-us 500'

LOCK="${XDG_RUNTIME_DIR:-/tmp}/ac-power-mode-$(id -u).lock"
WATCH_INTERVAL=1     # seconds between AC state polls
APPLY_ATTEMPTS=3     # attempts per transition before giving up
RETRY_DELAY=30       # seconds before a failed transition is retried
SCHED_WAIT_STEPS=40  # x 0.5 s = max time to wait for a scheduler to become ready

log() {
    printf 'ac-power-mode: %s\n' "$*"
}

read_ac() {
    # Prints 1 (AC online), 0 (on battery), or nothing if unreadable/invalid.
    _state=
    read -r _state < "$AC" 2>/dev/null || :
    case "$_state" in
        0|1) printf '%s\n' "$_state" ;;
    esac
}

sched_cmdline() {
    # Prints the full command line if exactly one scx_lavd process is running.
    set -- $(pgrep -x "$SCHED" 2>/dev/null || :)
    [ "$#" -eq 1 ] || return 1
    _cmd=$(tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null) || return 1
    printf '%s\n' "${_cmd% }"
}

sched_matches() {
    # $1 = expected scheduler arguments; true only if scx_lavd is running with
    # those arguments AND sched_ext is actually enabled (not still loading).
    [ "$(sched_cmdline)" = "$SCHED $1" ] || return 1
    [ "$(cat "$SCHED_STATE" 2>/dev/null)" = enabled ]
}

wait_sched() {
    # $1 = expected scheduler arguments
    # $2 = optional expected AC online state; abort early if it changes
    _tries=0
    while [ "$_tries" -lt "$SCHED_WAIT_STEPS" ]; do
        if [ -n "${2:-}" ] && [ "$(read_ac)" != "$2" ]; then
            return 2
        fi
        sched_matches "$1" && return 0
        sleep 0.5
        _tries=$((_tries + 1))
    done
    return 1
}

switch_sched() {
    # $1 = argument count, rest = scx_lavd arguments
    #
    # Fallback path: stop the running scheduler, wait until it has detached,
    # then start scx_lavd with explicit arguments. SwitchSchedulerWithArgs is
    # not used: scx_loader performs a mode-based switch first and an
    # arguments-based switch second, restarting the scheduler twice.
    busctl --system call "$LOADER_DEST" "$LOADER_OBJ" "$LOADER_IFACE" \
        StopScheduler >/dev/null 2>&1 || true

    _i=0
    while [ "$_i" -lt 50 ]; do
        [ "$(cat "$SCHED_STATE" 2>/dev/null)" = disabled ] && break
        sleep 0.1
        _i=$((_i + 1))
    done
    sleep 0.2   # give scx_loader time to finish its stop bookkeeping

    busctl --system call "$LOADER_DEST" "$LOADER_OBJ" "$LOADER_IFACE" \
        StartSchedulerWithArgs sas "$SCHED" "$@" >/dev/null 2>&1
}

ensure_profile() {
    # $1 = desired PowerProfilesDaemon profile
    [ "$(powerprofilesctl get 2>/dev/null)" = "$1" ] && return 0
    powerprofilesctl set "$1" >/dev/null 2>&1 || return 1
    [ "$(powerprofilesctl get 2>/dev/null)" = "$1" ]
}

apply_state() {
    # $1 = ac | battery
    # $2 = optional AC online state expected to stay stable during the apply
    _target=$1
    _expect=${2:-}
    if [ "$_target" = ac ]; then
        _profile=$AC_PROFILE
        _args=$AC_ARGS
        _label=AC
    else
        _profile=$BAT_PROFILE
        _args=$BAT_ARGS
        _label=battery
    fi

    # Serialize concurrent applies (watcher + manual invocation).
    (
        if ! flock -w 30 9; then
            log "error: timed out waiting for another apply to finish"
            exit 1
        fi

        _attempt=1
        while [ "$_attempt" -le "$APPLY_ATTEMPTS" ]; do
            _ok=1
            _profile_just_set=0

            if [ "$(powerprofilesctl get 2>/dev/null)" != "$_profile" ]; then
                if ensure_profile "$_profile"; then
                    _profile_just_set=1
                else
                    log "warning: failed to set profile '$_profile' (attempt $_attempt/$APPLY_ATTEMPTS)"
                    _ok=0
                fi
            fi

            if ! sched_matches "$_args"; then
                _sched_ok=0

                # Normal path: PPD switches scx_loader when the profile changes.
                if [ "$_profile_just_set" -eq 1 ]; then
                    wait_sched "$_args" "$_expect"
                    _wrc=$?
                    if [ "$_wrc" -eq 2 ]; then
                        log "$_label: AC state changed during scheduler switch, aborting"
                        exit 1
                    elif [ "$_wrc" -eq 0 ]; then
                        _sched_ok=1
                    fi
                fi

                # Fallback: PPD did not switch it (integration off, wrong
                # mode args, profile already set, or manual scheduler change).
                if [ "$_sched_ok" -eq 0 ]; then
                    # Word splitting of $_args is intentional.
                    # shellcheck disable=SC2086
                    set -- $_args
                    if switch_sched "$#" -- "$@"; then
                        wait_sched "$_args" "$_expect"
                        _wrc=$?
                        if [ "$_wrc" -eq 2 ]; then
                            log "$_label: AC state changed during scheduler switch, aborting"
                            exit 1
                        elif [ "$_wrc" -eq 0 ]; then
                            _sched_ok=1
                        fi
                    fi
                fi

                if [ "$_sched_ok" -eq 0 ]; then
                    log "warning: $SCHED did not reach '$_args' (attempt $_attempt/$APPLY_ATTEMPTS)"
                    _ok=0
                fi
            fi

            if [ "$_ok" -eq 1 ]; then
                log "$_label: profile=$_profile, $SCHED $_args"
                exit 0
            fi

            _attempt=$((_attempt + 1))
            [ "$_attempt" -le "$APPLY_ATTEMPTS" ] && sleep 2
        done

        log "error: could not apply $_target state after $APPLY_ATTEMPTS attempts"
        exit 1
    ) 9>"$LOCK"
}

watch() {
    trap 'exit 0' INT TERM
    _applied=     # last AC state successfully applied by this process
    _fail_state=  # AC state whose last apply failed (for backoff)
    _next_try=0   # epoch time before which retrying _fail_state is skipped

    while :; do
        _cur=$(read_ac)
        if [ -n "$_cur" ] && [ "$_cur" != "$_applied" ]; then
            if [ "$_cur" = "$_fail_state" ] && [ "$(date +%s)" -lt "$_next_try" ]; then
                : # still backing off from a failed apply of this state
            else
                if [ "$_cur" = 1 ]; then
                    _target=ac
                else
                    _target=battery
                fi
                if apply_state "$_target" "$_cur"; then
                    _applied=$_cur
                    _fail_state=
                else
                    # Force re-evaluation on the next tick: the apply may have
                    # been aborted midway (e.g. AC flipped during the switch)
                    # or failed partway (profile set, scheduler not).
                    _applied=
                    if [ "$(read_ac)" = "$_cur" ]; then
                        _fail_state=$_cur
                        _next_try=$(($(date +%s) + RETRY_DELAY))
                    else
                        _fail_state=   # state changed; retry immediately
                    fi
                fi
            fi
        fi
        sleep "$WATCH_INTERVAL"
    done
}

case "${1:-auto}" in
    --watch)
        watch
        ;;
    ac|battery)
        apply_state "$1"
        ;;
    auto)
        case "$(read_ac)" in
            1) apply_state ac 1 ;;
            0) apply_state battery 0 ;;
            *) log "error: cannot read AC adapter state from $AC"; exit 2 ;;
        esac
        ;;
    *)
        echo "usage: $0 [ac|battery|auto|--watch]" >&2
        exit 2
        ;;
esac
