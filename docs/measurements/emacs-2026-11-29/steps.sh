#!/usr/bin/env bash
# steps.sh NAME CONFIG_UNDER_TEST STEP...: one steps.el session, logged to runs/NAME.log
set -u
SCR=$(cd "$(dirname "$0")" && pwd)
name=$1; cut=$2; shift 2
log=$SCR/runs/$name.log
{
  echo "# run $name, started $(date -Iseconds)"
  echo "# script: steps.el"
  echo "# CONFIG_UNDER_TEST=$cut"
  echo "# AGDA_MODE_DIR=${AGDA_MODE_DIR:-(the default: the straight build of Doom)}"
  echo "# AGDA_DIR unset, as in the Emacs of the user"
  echo "# steps: $*"
} > "$log"
s=$(date +%s.%N)
env -u AGDA_DIR AGDA_FOR_PROJECT=$HOME/.nix-profile/bin/agda-for-project CONFIG_UNDER_TEST=$cut \
  emacs --batch -Q -l "$SCR/steps.el" "$@" < /dev/null >> "$log" 2>&1
status=$?
e=$(date +%s.%N)
printf '# exit %s, wall %.1f s\n' "$status" "$(echo "$e - $s" | bc)" >> "$log"
grep -vE '^Loading|^$|^  probe' "$log" | cut -c1-230
