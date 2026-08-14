#!/usr/bin/env bash
# window-manager.sh — robust window management for nuc-tv-shell.
# Commands:
#   list [ws]                 — output JSON list of windows on workspace (default current/6)
#   focus <address>           — focus window by address
#   close <address> [pid]     — close window gracefully via Hyprland + SIGTERM fallback
#   toggle <address>          — toggle focus / float
#   minimize <address>        — toggle minimize/special workspace or float

ACTION="${1:-list}"
TARGET="${2:-}"
EXTRA="${3:-}"

case "$ACTION" in
    list)
        WS="${TARGET:-6}"
        python3 -c "
import json, subprocess, sys
ws_target = sys.argv[1]
try:
    clients = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j']))
    active = json.loads(subprocess.check_output(['hyprctl', 'activewindow', '-j']))
    active_addr = active.get('address', '')
    res = []
    for c in clients:
        ws_id = str(c.get('workspace', {}).get('id', ''))
        if ws_target != 'all' and ws_id != ws_target:
            continue
        addr = c.get('address', '')
        if not addr.startswith('0x'):
            addr = '0x' + addr
        res.append({
            'address': addr,
            'title': c.get('title', '') or c.get('class', '') or 'App',
            'appClass': c.get('class', ''),
            'pid': c.get('pid', 0),
            'tileX': c.get('at', [999999])[0],
            'floating': c.get('floating', False),
            'isFocused': (addr.lower() == active_addr.lower())
        })
    res.sort(key=lambda x: x['tileX'])
    print(json.dumps(res))
except Exception as e:
    print('[]')
" "$WS"
        ;;

    focus)
        if [ -n "$TARGET" ]; then
            ADDR="$TARGET"
            [[ "$ADDR" != 0x* ]] && ADDR="0x$ADDR"
            hyprctl dispatch "hl.dsp.focus({ window = 'address:$ADDR' })" >/dev/null 2>&1 || true
        fi
        ;;

    close)
        if [ -n "$TARGET" ]; then
            ADDR="$TARGET"
            [[ "$ADDR" != 0x* ]] && ADDR="0x$ADDR"
            # 1. Try Hyprland close dispatcher
            hyprctl dispatch "hl.dsp.window.close({ address = '$ADDR' })" >/dev/null 2>&1 || true
            # 2. Try closing by PID if provided
            if [ -n "$EXTRA" ] && [ "$EXTRA" -gt 0 ] 2>/dev/null; then
                kill -15 "$EXTRA" 2>/dev/null || true
            fi
            # 3. Query PID from clients if not provided
            python3 -c "
import json, subprocess, os, signal, sys
target_addr = sys.argv[1].lower()
try:
    clients = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j']))
    for c in clients:
        addr = c.get('address', '').lower()
        if addr == target_addr or ('0x' + addr) == target_addr:
            pid = c.get('pid', 0)
            if pid > 0:
                os.kill(pid, signal.SIGTERM)
except Exception:
    pass
" "$ADDR" >/dev/null 2>&1 || true
        fi
        ;;

    toggle|minimize)
        if [ -n "$TARGET" ]; then
            ADDR="$TARGET"
            [[ "$ADDR" != 0x* ]] && ADDR="0x$ADDR"
            hyprctl dispatch "hl.dsp.focus({ window = 'address:$ADDR' })" >/dev/null 2>&1 || true
            hyprctl dispatch "hl.dsp.window.toggle_floating({ address = '$ADDR' })" >/dev/null 2>&1 || true
        fi
        ;;

    *)
        echo "Usage: window-manager.sh [list|focus|close|toggle|minimize] [target] [extra]"
        ;;
esac
