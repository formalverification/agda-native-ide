#!/usr/bin/env bash
SCR=$(cd "$(dirname "$0")" && pwd)
WT=$HOME/git/formalverification/agda-native-ide/worktrees/110-m9-4-emacs-each-agdas-own-agda2-mode
PKG=$WT/emacs/test/batch-config.el
FLS=$HOME/git/IO/fls/master/src/EssentialAgda.lagda.md
GRP=$HOME/git/ualib/agda-groups/main/src/Groups.lagda.md
LAT=$HOME/git/ualib/agda-lattices/main/src/Lattices/Dual.lagda.md
AA=$SCR/agda-algebras/src/Setoid/Operations.lagda.md
. $SCR/modes.env
pre=${PRE:-pkg}; cut=${CUT:-$PKG}
r() { echo "=== $1"; "$SCR/run.sh" "$@"; }
r $pre-groups-twice $cut $GRP $GRP
r $pre-groups-fls-groups $cut $GRP $FLS $GRP
r $pre-fls-groups-fls $cut $FLS $GRP $FLS
r $pre-groups-lattices-groups $cut $GRP $LAT $GRP
r $pre-aa-twice $cut $AA $AA
r $pre-aa-fls-aa $cut $AA $FLS $AA
r $pre-fls-aa-fls $cut $FLS $AA $FLS
r $pre-aa-lattices-aa $cut $AA $LAT $AA
r $pre-all-four $cut $FLS $AA $LAT $GRP $FLS
