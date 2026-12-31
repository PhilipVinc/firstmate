#!/usr/bin/env bash
# Credentialed Vibe 3.2.4 worker guard. FM_VIBE_SIGNALS_LIVE=1 opts in.
# FM_VIBE_MODEL selects a configured alias; default mistral-5-flash.
# FM_VIBE_EFFORT selects a supported thinking level; default low.
# FM_VIBE_BACKEND selects tmux (default) or rex (private isolated server).
set -eu
# shellcheck source=tests/fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/fixtures.sh"
BACKEND=${FM_VIBE_BACKEND:-tmux}
case "$BACKEND" in
  tmux) fm_live_gate opt-in FM_VIBE_SIGNALS_LIVE vibe tmux jq python3 ;;
  rex) fm_live_gate opt-in FM_VIBE_SIGNALS_LIVE vibe rex jq python3 ;;
  *) echo "not ok - unsupported FM_VIBE_BACKEND=$BACKEND (expected tmux or rex)" >&2; exit 1 ;;
esac
VERSION=$(vibe --version)
fail() {
  printf 'not ok - %s (%s): %s\n' "$VERSION" "$BACKEND" "$1" >&2
  if [ -n "${TARGET:-}" ]; then
    fm_backend_capture "$BACKEND" "$TARGET" 40 >&2 || true
  fi
  exit 1
}
[ "$VERSION" = 'vibe 3.2.4' ] || fail 'refresh adapter verification before using this version'
VIBE_BIN=$(command -v vibe)
export VIBE_HOME=${VIBE_HOME:-$HOME/.vibe}
MODEL=${FM_VIBE_MODEL:-mistral-5-flash}
EFFORT=${FM_VIBE_EFFORT:-low}
LAB=$(mktemp -d "${TMPDIR:-/tmp}/vibe-guard.XXXXXX")
LAB=$(cd "$LAB" && pwd -P)
H="$LAB/home"
"$ROOT/bin/fm-lab-home.sh" create "$H" >/dev/null
unset NO_MISTAKES_GATE FM_GATE_REFUSE_BYPASS

SOCKET_DIR=
REX_SRV_PID=
snapshot() {
  local stage=$1
  fm_backend_capture "$BACKEND" "$TARGET" 40 > "$FM_VIBE_EVIDENCE/$BACKEND-$stage.txt" 2>/dev/null || true
  if [ "$BACKEND" = rex ]; then
    fm_backend_rex_parse_target "$TARGET" || return 0
    rex --autostart=false capture -s "$FM_BACKEND_REX_SESSION" -b "$FM_BACKEND_REX_BLOCK" --format html > "$FM_VIBE_EVIDENCE/$BACKEND-$stage.html" 2>/dev/null || true
  fi
}
cleanup() {
  if [ -n "${TARGET:-}" ]; then snapshot final; fi
  for log in "$LAB"/*.log; do
    [ ! -f "$log" ] || cp "$log" "$FM_VIBE_EVIDENCE/$BACKEND-$(basename "$log")"
  done
  [ ! -f "$H/state/$ID.meta" ] || cp "$H/state/$ID.meta" "$FM_VIBE_EVIDENCE/$BACKEND-worker.meta"
  if [ -d "$H/state/$ID.vibe-sessions" ]; then cp -R "$H/state/$ID.vibe-sessions" "$FM_VIBE_EVIDENCE/$BACKEND-journals"; fi

  if [ "$BACKEND" = tmux ] && [ -n "$SOCKET_DIR" ]; then
    TMUX_TMPDIR="$SOCKET_DIR" tmux kill-server >/dev/null 2>&1 || true
    "$ROOT/bin/fm-lab-home.sh" teardown "$H"
  fi
  if [ -n "$REX_SRV_PID" ]; then
    kill "$REX_SRV_PID" >/dev/null 2>&1 || true
    wait "$REX_SRV_PID" >/dev/null 2>&1 || true
  fi
  if [ "$BACKEND" = rex ]; then "$ROOT/bin/fm-lab-home.sh" teardown "$H"; fi
  # Vibe caches read-only plugin packages beneath its task session directory.
  chmod -R u+w "$LAB" 2>/dev/null || true
  rm -rf "$LAB"
}
trap cleanup EXIT

ID=vibe-live
WT="$LAB/worker-project"
PROJ="$LAB/source-project"
fm_git_init_commit "$PROJ"
fm_git_add_origin "$PROJ" "$LAB/origin.git"
fm_git_init_commit "$WT"
git -C "$WT" remote add origin "$LAB/origin.git"

# shellcheck source=bin/fm-backend.sh
. "$ROOT/bin/fm-backend.sh"
# shellcheck source=bin/fm-busy-lib.sh
. "$ROOT/bin/fm-busy-lib.sh"

if [ "$BACKEND" = tmux ]; then
  SOCKET_DIR=$("$ROOT/bin/fm-lab-home.sh" tmux-dir "$H")
  export TMUX_TMPDIR="$SOCKET_DIR"
  unset TMUX
  fm_test_spawn_home "$H" vibe
  fm_test_spawn_brief "$H" "$ID" "Runtime verification only. Run '$ROOT/bin/fm-harness.sh' and write its output to harness.txt, then reply VIBE_GUARD_READY. Do not edit other project files, run git, or delegate. On a steering doorbell read numbered messages in '$H/state/$ID.inbox' and acknowledge by moving to handled/."
  export FM_HOME="$H" TREEHOUSE_ROOT="$LAB/treehouse-pool"
  mkdir -p "$TREEHOUSE_ROOT"
  git -C "$PROJ" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  tmux -L fm-lab new-session -d -s firstmate -n primary -c "$PROJ" -x 140 -y 40
  export TMUX="$SOCKET_DIR/tmux-$(id -u)/fm-lab,$(tmux -L fm-lab display-message -p '#{pid}'),0"
  FM_SPAWN_NO_GUARD=1 "$ROOT/bin/fm-spawn.sh" "$ID" "$PROJ" --scout --harness vibe --model "$MODEL" --effort "$EFFORT" --backend tmux > "$LAB/spawn.log" 2>&1 || fail "spawn refused: $(cat "$LAB/spawn.log")"
  TARGET=$(fm_meta_get "$H/state/$ID.meta" window)
  WT=$(fm_meta_get "$H/state/$ID.meta" worktree)

else
  # Private isolated Rex server under $LAB; never touches the operator's live server.
  fm_test_spawn_home "$H" vibe
  fm_test_spawn_brief "$H" "$ID" "Runtime verification only. Run '$ROOT/bin/fm-harness.sh' and write its output to harness.txt, then reply VIBE_GUARD_READY. Do not edit other project files, run git, or delegate. On a steering doorbell read numbered messages in '$H/state/$ID.inbox' and acknowledge by moving to handled/."
  unset REX_SESSION REX_BLOCK REX_SERVER
  export TERM_PROGRAM=fm-test
  mkdir -p "$LAB/rex-srv"
  : > "$LAB/rex.lua"
  REX_SOCKET_DIR=$("$ROOT/bin/fm-lab-home.sh" tmux-dir "$H")
  REX_SOCK="unix://$REX_SOCKET_DIR/rex.sock"
  export REX_SERVER="$REX_SOCK"
  rex --autostart=false server run --allow-anonymous --restore=false --listen "$REX_SOCK" --state-dir "$LAB/rex-srv" --config "$LAB/rex.lua" --exit-empty >"$LAB/rex-srv.log" 2>&1 &
  REX_SRV_PID=$!
  for _ in $(seq 1 50); do
    rex --autostart=false -S "$REX_SOCK" api call server.status >/dev/null 2>&1 && break
    sleep 0.1
  done
  export FM_HOME="$H"
  export TREEHOUSE_ROOT="$LAB/treehouse-pool"
  mkdir -p "$TREEHOUSE_ROOT"
  unset HERDR_SOCKET_PATH HERDR_PANE_ID HERDR_TAB_ID HERDR_WORKSPACE_ID FM_ROOT_OVERRIDE FM_STATE_OVERRIDE FM_DATA_OVERRIDE FM_CONFIG_OVERRIDE FM_PROJECTS_OVERRIDE
  git -C "$PROJ" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  FM_SPAWN_NO_GUARD=1 \
    "$ROOT/bin/fm-spawn.sh" "$ID" "$PROJ" --scout --harness vibe --model "$MODEL" --effort "$EFFORT" --backend rex > "$LAB/spawn.log" 2>&1 \
    || fail "rex spawn refused: $(cat "$LAB/spawn.log")"
  TARGET=$(fm_meta_get "$H/state/$ID.meta" window)
  WT=$(fm_meta_get "$H/state/$ID.meta" worktree)
fi

classify() { fm_busy_classify "$BACKEND" "$TARGET" vibe "$ID" "$H/state"; }
screen_text() { fm_backend_capture "$BACKEND" "$TARGET" 40; }
wait_for() { # <function> <expected> [argument]
  local function=$1 expected=$2 argument=${3:-} deadline=$((SECONDS + 90)) value=
  while [ "$SECONDS" -lt "$deadline" ]; do
    value=$("$function" "$argument" 2>/dev/null) || value=
    [ "$value" = "$expected" ] && { printf '%s(%s) -> %s\n' "$function" "$argument" "$value"; return 0; }
    sleep 0.2
  done
  fail "$function expected $expected, got $value"
}
reply_seen() { screen_text | grep -Eq "^[[:space:]]*$1([[:space:]]+[█▓▒░│┃]?)?[[:space:]]*$" && printf yes; }
composer() { fm_backend_composer_state "$BACKEND" "$TARGET"; }
agent() { fm_backend_agent_state "$BACKEND" "$TARGET"; }
harness_written() { [ -s "$WT/harness.txt" ] && printf yes; }

wait_for classify 'busy vibe-session'
wait_for harness_written yes
wait_for reply_seen yes VIBE_GUARD_READY
wait_for classify 'idle vibe-session'
[ "$(tr -d '[:space:]' < "$WT/harness.txt")" = vibe ] || fail 'real tool ancestry was not vibe'
wait_for agent alive
wait_for composer empty
snapshot ready
# Draft proof uses raw input, never a lifecycle command through fm-send.
if [ "$BACKEND" = tmux ]; then
  tmux send-keys -t "$TARGET" -l 'unsent draft'
else
  fm_backend_source rex
  fm_backend_rex_send_literal "$TARGET" 'unsent draft'
fi
wait_for composer pending
snapshot pending-draft
fm_backend_send_key "$BACKEND" "$TARGET" C-u
wait_for composer empty
"$ROOT/bin/fm-send.sh" "$ID" 'Reply exactly VIBE_GUARD_STEER_OK; acknowledge this message in handled/ and do no other work.' > "$LAB/steer.log" 2>&1 || fail "steer failed: $(cat "$LAB/steer.log")"
wait_for reply_seen yes VIBE_GUARD_STEER_OK
snapshot steer
wait_for classify 'idle vibe-session'
find "$H/state/$ID.inbox/handled" -name '*.msg' | grep -q . || fail 'steer was not acknowledged'
"$ROOT/bin/fm-control.sh" "$ID" interrupt > "$LAB/interrupt.log" 2>&1 || fail "interrupt failed: $(cat "$LAB/interrupt.log")"
wait_for agent alive
"$ROOT/bin/fm-control.sh" "$ID" exit > "$LAB/exit.log" 2>&1 || fail "exit failed: $(cat "$LAB/exit.log")"
wait_for agent dead
old_gen=$(fm_meta_get "$H/state/$ID.meta" spawn_gen)
"$ROOT/bin/fm-control.sh" "$ID" relaunch --note 'Runtime verification only: reply VIBE_GUARD_RELAUNCH_OK and do no other work.' > "$LAB/relaunch.log" 2>&1 || fail "relaunch failed: $(cat "$LAB/relaunch.log")"
[ "$(fm_meta_get "$H/state/$ID.meta" spawn_gen)" != "$old_gen" ] || fail 'relaunch reused session generation'
wait_for reply_seen yes VIBE_GUARD_RELAUNCH_OK
snapshot relaunch
wait_for classify 'idle vibe-session'
"$ROOT/bin/fm-control.sh" "$ID" exit > "$LAB/final-exit.log" 2>&1 || fail "final exit failed: $(cat "$LAB/final-exit.log")"
wait_for agent dead
printf 'ok - %s (%s): real spawn, ancestry, busy/idle, draft, steer, interrupt, exit and replacement reply (model %s; effort %s)\n' "$VERSION" "$BACKEND" "$MODEL" "$EFFORT"
