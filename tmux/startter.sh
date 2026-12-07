#!/usr/bin/env bash
#
# hacking
# Launches (or attaches to) a tmux session named "Hacking" with 5 windows,
# each starting in a specific working directory.
#
#   1. scanning      -> ~/RepoH/zprivate/plunders
#   2. plunders      -> ~/RepoH/zprivate/plunders
#   3. exploitation  -> ~/RepoH/zprivate/exploit
#   4. server        -> ~/RepoH/zprivate/exploit/server
#   5. vpn           -> ~/RepoH/zprivate/vpn
#
# Usage:
#   hacking            # launch/attach, no git
#   hacking start      # same as above, explicit
#   hacking sync       # git pull, then launch/attach
#   hacking push       # git add . / commit (timestamp) / push -u origin main, session left running
#   hacking stop       # git add . / commit (timestamp) / push -u origin main, then kill session (only if push succeeds)
#   hacking help       # show this help

SESSION="Hacking"
BASE="$HOME/RepoH/zprivate"

PLUNDERS="$BASE/plunders"
EXPLOIT="$BASE/exploit"
SERVER="$BASE/exploit/server"
VPN="$BASE/vpn"

ACTION="${1:-start}"

# --- colors ---
RED="\033[0;31m"
GREEN="\033[0;32m"
YELLOW="\033[0;33m"
CYAN="\033[0;36m"
BOLD="\033[1m"
RESET="\033[0m"

info()    { echo -e "${CYAN}[*]${RESET} $1"; }
success() { echo -e "${GREEN}[+]${RESET} $1"; }
warn()    { echo -e "${YELLOW}[!]${RESET} $1"; }
error()   { echo -e "${RED}[-]${RESET} $1"; }

print_help() {
    echo -e "${BOLD}${CYAN}hacking${RESET} - manage the \"Hacking\" tmux pentest session"
    echo
    echo -e "${BOLD}Usage:${RESET}"
    echo -e "  ${GREEN}hacking${RESET}            Launch or attach to the session (no git action)"
    echo -e "  ${GREEN}hacking start${RESET}      Same as above, explicit"
    echo -e "  ${GREEN}hacking sync${RESET}       git pull, then launch/attach to the session"
    echo -e "  ${GREEN}hacking push${RESET}       git add . + commit (timestamp) + push -u origin main, session left running"
    echo -e "  ${GREEN}hacking stop${RESET}       git add . + commit (timestamp) + push -u origin main, then kill the session"
    echo -e "                      (session is only killed if the push succeeds)"
    echo -e "  ${GREEN}hacking help${RESET}       Show this help message"
    echo
    echo -e "${BOLD}Windows created on start/sync:${RESET}"
    echo -e "  1. scanning      -> $PLUNDERS"
    echo -e "  2. plunders      -> $PLUNDERS"
    echo -e "  3. exploitation  -> $EXPLOIT"
    echo -e "  4. server        -> $SERVER"
    echo -e "  5. vpn           -> $VPN"
}

git_pull() {
    if [ -d "$BASE/.git" ]; then
        info "git pull in $BASE ..."
        if git -C "$BASE" pull; then
            success "pull complete"
        else
            error "git pull failed"
        fi
    else
        warn "$BASE is not a git repo, skipping pull"
    fi
}

git_push_with_timestamp() {
    if [ ! -d "$BASE/.git" ]; then
        warn "$BASE is not a git repo, skipping push"
        return 1
    fi

    local msg
    msg="$(date '+%Y-%m-%d %H:%M:%S')"

    info "git add . in $BASE ..."
    if ! git -C "$BASE" add .; then
        error "git add failed"
        return 1
    fi

    info "git commit -m \"$msg\" ..."
    if git -C "$BASE" commit -m "$msg"; then
        success "commit created"
    else
        warn "nothing to commit (working tree clean)"
    fi

    info "git push -u origin main ..."
    if ! git -C "$BASE" push -u origin main; then
        error "git push failed"
        return 1
    fi

    success "push complete"
    return 0
}

launch_or_attach() {
    # If the session is already running, just attach to it.
    if tmux has-session -t "$SESSION" 2>/dev/null; then
        info "session \"$SESSION\" already running, attaching..."
        tmux attach-session -t "$SESSION"
        exit 0
    fi

    info "creating new session \"$SESSION\"..."

    # Window 1: scanning
    tmux new-session -d -s "$SESSION" -c "$PLUNDERS"

    # Window 2: plunders
    tmux new-window -t "$SESSION" -c "$PLUNDERS"

    # Window 3: exploitation
    tmux new-window -t "$SESSION" -c "$EXPLOIT"

    # Window 4: server
    tmux new-window -t "$SESSION" -c "$SERVER"

    # Window 5: vpn
    tmux new-window -t "$SESSION" -c "$VPN"

    # Land on the first window before attaching
    tmux select-window -t "$SESSION:0"
    success "session ready, attaching..."
    tmux attach-session -t "$SESSION"
}

stop_session() {
    if git_push_with_timestamp; then
        success "push succeeded, proceeding to close session"
    else
        error "push failed — session left running so you don't lose work."
        warn "fix git and retry 'hacking stop'"
        return 1
    fi

    if tmux has-session -t "$SESSION" 2>/dev/null; then
        info "killing tmux session \"$SESSION\""
        tmux kill-session -t "$SESSION"
        success "session closed"
    else
        warn "no running session \"$SESSION\" to kill"
    fi
}

case "$ACTION" in
    start)
        launch_or_attach
        ;;
    sync)
        git_pull
        launch_or_attach
        ;;
    push)
        git_push_with_timestamp
        ;;
    stop)
        stop_session
        ;;
    help|-h|--help)
        print_help
        ;;
    *)
        error "Unknown command: $ACTION"
        echo
        print_help
        exit 1
        ;;
esac
