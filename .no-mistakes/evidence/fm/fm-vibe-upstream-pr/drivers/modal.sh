#!/bin/bash
set -eu
ROOT="$PWD"
H="$PWD/.vibe-validation/modal-lab"
VH="$PWD/.vibe-validation/modal-vibe"
mkdir -p "$VH"
cp .vibe-validation/native/home/config.toml "$VH/config.toml"
cp .vibe-validation/native/home/.env "$VH/.env"
printf "MISTRAL_API_KEY=synthetic-dotenv\n" >> "$VH/.env"
printf '[update_cache]\nlatest_version="3.2.9"\ndismissed_version="3.2.7"\n' > "$VH/cache.toml"
bin/fm-lab-home.sh create "$H" >/dev/null
SOCKET_DIR=$(bin/fm-lab-home.sh tmux-dir "$H")
export TMUX_TMPDIR="$SOCKET_DIR"
unset TMUX
cleanup() { tmux -L fm-lab kill-server >/dev/null 2>&1 || true; "$ROOT/bin/fm-lab-home.sh" teardown "$H"; }
trap cleanup EXIT
set +e
VIBE_HOME="$VH" python3 bin/fm-vibe-config.py --check-update-modal 3.2.4
rc=$?
set -e
[ "$rc" = 1 ]
tmux -L fm-lab new-session -d -s modal -x 140 -y 40 -c "$PWD/.vibe-validation/native/worker" env HOME="$VH" VIBE_HOME="$VH" VIBE_ENABLE_UPDATE_CHECKS=false vibe --trust --auto-approve
for i in $(seq 1 100); do
 screen=$(tmux -L fm-lab capture-pane -p -t modal)
 [[ "$screen" != *'A new Vibe release is available'* ]] || break
 sleep 0.2
done
printf '%s\n' "$screen" > "$EVIDENCE_DIR/startup-dialog.txt"
. "$ROOT/bin/fm-composer-lib.sh"
export FM_COMPOSER_DIALOG_SINK="$VH/dialog"
result=$(fm_composer_classify_screen $'vibe=1' "$screen")
cat "$VH/dialog"
printf 'Real Vibe startup dialog composer => %s\n' "$result"
[ "$result" = unknown ]
[[ "$screen" == *"Switch to Mistral account sign-in"* || "$screen" == *"A new Vibe release is available"* ]]
printf "Cached upgrade was refused; native startup dialog cannot authorize input.\n"
