#!/usr/bin/env bash
set -eu
ROOT=$PWD
EVIDENCE=~/.no-mistakes/evidence/01MB5WHBRV15R1P3RB30QM6XQD
LAB=$(mktemp -d "$PWD/.vibe-upgrade.XXXXXX")
H="$LAB/home"
bash bin/fm-lab-home.sh create "$H" >/dev/null
SOCKET_DIR=$(bash bin/fm-lab-home.sh tmux-dir "$H")
cleanup() {
 TMUX_TMPDIR="$SOCKET_DIR" tmux -L fm-lab kill-server >/dev/null 2>&1 || true
 bash "$ROOT/bin/fm-lab-home.sh" teardown "$H"
}
trap cleanup EXIT
mkdir -p "$LAB/user/.vibe" "$LAB/project"
export HOME="$LAB/user" VIBE_HOME="$LAB/user/.vibe" VIBE_ENABLE_UPDATE_CHECKS=false VIBE_EXPERIMENTAL_SHARED_APP_SERVER=false TMUX_TMPDIR="$SOCKET_DIR"
tmux -L fm-lab new-session -d -s firstmate -n primary -c "$LAB/project" -x 140 -y 40
export TMUX="$SOCKET_DIR/tmux-$(id -u)/fm-lab,$(tmux -L fm-lab display-message -p '#{pid}'),0"
tmux new-window -d -t firstmate -n upgrade -c "$LAB/project" 'vibe --check-upgrade'
. "$ROOT/bin/fm-backend.sh"
deadline=$((SECONDS + 30))
while [ "$SECONDS" -lt "$deadline" ]; do
 tmux capture-pane -p -t firstmate:upgrade > "$EVIDENCE/native-forced-upgrade-screen.txt"
 grep -q 'A new Vibe release is available' "$EVIDENCE/native-forced-upgrade-screen.txt" && break
 sleep 0.2
done
grep -q 'A new Vibe release is available' "$EVIDENCE/native-forced-upgrade-screen.txt"
forced=$(fm_backend_composer_state tmux firstmate:upgrade)
printf 'Native forced upgrade dialog: composer=%s\n' "$forced"
case "$forced" in dialog|unknown|pending-unproven) ;; *) echo unsafe; exit 1 ;; esac
[ ! -f "$VIBE_HOME/cache.toml" ] || cp "$VIBE_HOME/cache.toml" "$EVIDENCE/native-upgrade-cache.toml"
tmux kill-window -t firstmate:upgrade
tmux new-window -d -t firstmate -n startup -c "$LAB/project" 'vibe --trust --auto-approve'
deadline=$((SECONDS + 30))
while [ "$SECONDS" -lt "$deadline" ]; do
 tmux capture-pane -p -t firstmate:startup > "$EVIDENCE/native-startup-upgrade-screen.txt"
 grep -q 'A new Vibe release is available' "$EVIDENCE/native-startup-upgrade-screen.txt" && break
 if grep -q 'Switch to Mistral account sign-in' "$EVIDENCE/native-startup-upgrade-screen.txt"; then tmux send-keys -t firstmate:startup Escape; fi
 sleep 0.2
done
if grep -q 'A new Vibe release is available' "$EVIDENCE/native-startup-upgrade-screen.txt"; then
 state=$(fm_backend_composer_state tmux firstmate:startup)
 printf 'Native startup upgrade dialog: composer=%s\n' "$state"
 case "$state" in dialog|unknown|pending-unproven) ;; *) echo unsafe; exit 1 ;; esac
else
 printf 'Native startup did not show upgrade dialog from its own cached forced-upgrade result\n'
fi
printf '%s\n' "$LAB" > "$EVIDENCE/native-upgrade-lab-path.txt"
