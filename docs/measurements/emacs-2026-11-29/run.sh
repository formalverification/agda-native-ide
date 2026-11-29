#!/usr/bin/env bash
# run.sh NAME CONFIG_UNDER_TEST FILE...: one harness session, logged to runs/NAME.log
set -u
SCR=$(cd "$(dirname "$0")" && pwd)
name=$1; cut=$2; shift 2
H=$HOME/.claude/skills/testing-agda-mode-in-batch-emacs/agda-mode-harness.el
probe=${PROBE:-$HOME/git/formalverification/agda-native-ide/worktrees/110-m9-4-emacs-each-agdas-own-agda2-mode/emacs/test/batch-probe.el}
log=$SCR/runs/$name.log
{
  echo "# run $name, started $(date -Iseconds)"
  echo "# CONFIG=$probe"
  echo "# CONFIG_UNDER_TEST=$cut"
  echo "# AGDA_MODE_DIR=${AGDA_MODE_DIR:-(the harness default: the straight build of Doom)}"
  echo "# AGDA_DIR unset, as in the Emacs of the user"
  echo "# files: $*"
} > "$log"
s=$(date +%s.%N)
env -u AGDA_DIR AGDA_FOR_PROJECT=$HOME/.nix-profile/bin/agda-for-project \
CONFIG=$probe CONFIG_UNDER_TEST=$cut \
  emacs --batch -Q -l "$H" "$@" < /dev/null >> "$log" 2>&1
status=$?
e=$(date +%s.%N)
printf '# exit %s, wall %.1f s\n' "$status" "$(echo "$e - $s" | bc)" >> "$log"
grep -E '^[^ #]|verdict|All Done|Error\*|highlighted|probe: (agda2-mode|real|load)|error in process filter|^# exit|agda2-mode:|agda-for-project:' "$log" | cut -c1-220
