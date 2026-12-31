#!/usr/bin/env bash
set -eu
ROOT=$PWD
EVIDENCE=~/.no-mistakes/evidence/01MB5WHBRV15R1P3RB30QM6XQD
LAB=$(mktemp -d "$PWD/.test-lab-tmp/cache.XXXXXX")
H="$LAB/home"
bash bin/fm-lab-home.sh create "$H" >/dev/null
SOCKET_DIR=$(bash bin/fm-lab-home.sh tmux-dir "$H")
cleanup() {
 TMUX_TMPDIR="$SOCKET_DIR" tmux -L fm-lab kill-server >/dev/null 2>&1 || true
 bash "$ROOT/bin/fm-lab-home.sh" teardown "$H"
 rm -rf "$LAB"
}
trap cleanup EXIT
mkdir -p "$LAB/user" "$LAB/vibe" "$LAB/project" "$H/data/update-blocked"
git -C "$LAB/project" init -q -b main
printf '# Disposable update guard project\n' > "$LAB/project/README.md"
git -C "$LAB/project" add README.md
git -C "$LAB/project" -c user.name=Test -c user.email=test@example.invalid commit -qm initial
cat > "$H/data/update-blocked/brief.md" <<'BRIEF'
# Task
## Captain's intent
Verify that a cached update refuses unattended launch.

## Firstmate spec
Reply READY.
BRIEF
printf '[update_cache]\nlatest_version = "3.2.9"\ndismissed_version = "3.2.7"\n' > "$LAB/vibe/cache.toml"
export HOME="$LAB/user" VIBE_HOME="$LAB/vibe" VIBE_ENABLE_UPDATE_CHECKS=false TMUX_TMPDIR="$SOCKET_DIR" FM_HOME="$H"
unset NO_MISTAKES_GATE FM_GATE_REFUSE_BYPASS FM_ROOT_OVERRIDE FM_STATE_OVERRIDE FM_DATA_OVERRIDE FM_CONFIG_OVERRIDE FM_PROJECTS_OVERRIDE REX_BLOCK REX_SESSION
if python3 bin/fm-vibe-config.py --check-update-modal 3.2.4 > "$EVIDENCE/update-preflight.txt" 2>&1; then exit 1; fi
cat "$EVIDENCE/update-preflight.txt"
tmux -L fm-lab new-session -d -s firstmate -n primary -c "$LAB/project" -x 140 -y 40
export TMUX="$SOCKET_DIR/tmux-$(id -u)/fm-lab,$(tmux -L fm-lab display-message -p '#{pid}'),0"
if FM_SPAWN_NO_GUARD=1 "$ROOT/bin/fm-spawn.sh" update-blocked "$LAB/project" --scout --harness vibe --backend tmux > "$EVIDENCE/update-blocked-spawn.log" 2>&1; then echo 'spawn accepted blocking update'; exit 1; fi
cat "$EVIDENCE/update-blocked-spawn.log"
grep -q 'cached update prompt' "$EVIDENCE/update-blocked-spawn.log"
[ ! -f "$H/state/update-blocked.meta" ]
[ "$(tmux list-windows -t firstmate -F '#{window_name}')" = primary ]
printf 'Undismissed cached update: worker spawn refused; no worker metadata or window created\n'
printf '[update_cache]\nlatest_version = "3.2.9"\ndismissed_version = "3.2.9"\n' > "$LAB/vibe/cache.toml"
python3 "$ROOT/bin/fm-vibe-config.py" --check-update-modal 3.2.4
printf 'Dismissed cached version: preflight accepted\n'
