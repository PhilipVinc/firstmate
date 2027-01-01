#!/bin/bash
set -eu
. tests/fixtures.sh
H="$PWD/.vibe-validation/scope-home"
bin/fm-lab-home.sh create "$H" >/dev/null
fm_test_spawn_home "$H" vibe
PROJ="$PWD/.vibe-validation/scope-project"
fm_git_init_commit "$PROJ"
export FM_HOME="$H" VIBE_HOME="$PWD/.vibe-validation/native/home" FM_SPAWN_NO_GUARD=1
for scenario in secondmate raw-launch backend; do
 id="scope-$scenario"
 fm_test_spawn_brief "$H" "$id"
 set +e
 case "$scenario" in
 secondmate) out=$(bin/fm-spawn.sh "$id" "$PROJ" --secondmate --harness vibe --backend tmux 2>&1); rc=$?; expected='crewmate/scout adapter only';;
 raw-launch) out=$(bin/fm-spawn.sh "$id" "$PROJ" --scout --harness 'vibe --trust --auto-approve' --backend tmux 2>&1); rc=$?; expected='verified launch template';;
 backend) out=$(bin/fm-spawn.sh "$id" "$PROJ" --scout --harness vibe --backend zellij 2>&1); rc=$?; expected='tmux, herdr, and rex backends only';;
 esac
 set -e
 printf '%s exit=%s\n%s\n' "$scenario" "$rc" "$out"
 [ "$rc" != 0 ] && [[ "$out" == *"$expected"* ]]
done
set +e
out=$(FM_SUPERVISION_ACTOR=branch FM_SUPERVISION_PRIMARY_HARNESS=vibe bin/fm-harness.sh 2>&1); rc=$?
set -e
printf 'primary pin exit=%s\n%s\n' "$rc" "$out"
[ "$rc" = 2 ]
