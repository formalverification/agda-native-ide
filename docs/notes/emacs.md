<!-- File: docs/notes/emacs.md -->

# Emacs: each project's own Agda

This note explains `agda-for-project.el`, the Emacs package in `emacs/`
that makes agda2-mode check each buffer with its own project's Agda and
libraries ([#98]), and read each Agda's replies with that Agda's own
agda2-mode ([#110]).  It is the Emacs side of `agda-for-project`, the
resolver that decides "which Agda, with which libraries, for this file"
for every host; [the resolver's note][project-agda] explains how it
decides, and [ADR 0004][adr-0004] records why.

## The problem

agda2-mode runs one Agda process for every buffer: the program
`agda2-program-name` names, read only when `agda2-restart` starts the
process.  The process then keeps the libraries of the project it was
started for, and a file of another project is checked against them.  Two
errors, both met on 2026-11-07, read as broken code rather than as the
wrong Agda:

+  A file of formal-ledger-specifications, opened while Emacs ran
   agda-algebras' Agda 2.9.0:

        error: [LibraryError] Library 'standard-library-classes' not found.

+  The same file, with a hand-built Agda 2.8.0 for formal-ledger-specifications
   whose libraries predate the checkout's lock:

        Extra.agda:127.25-26: error: [NotInScope] Not in scope: ∥

## What the package does

`agda-for-project-mode`, a global minor mode, puts advice around two
agda2-mode functions (and a small one before its output filter, below),
as follows:

+  **Around `agda2-restart`** (every start of Agda, including the one
   agda2-mode makes when a file is opened), it asks the resolver which
   Agda the buffer's project pins, with `agda-for-project --explain --json
   --no-build FILE`, and binds `agda2-program-name`, `agda2-program-args`
   and `process-environment` to the program, the arguments and the
   environment of the answer.  It also binds `agda2-version` to the
   version that program reports, since agda2-mode refuses to start an
   Agda whose version differs from its own; so Agda 2.8.0 and 2.9.0 both
   start, whichever agda2-mode you loaded.  Everything is bound before
   anything runs the program, so agda2-mode's own version check, its dry
   run of the arguments and the process all run the same program the same
   way.  Then each Agda is read by its own agda2-mode, and the start waits
   for Agda's first prompt ("Each Agda's own agda2-mode", below).
+  **Around `agda2-load`** (`C-c C-l`), it restarts Agda first when the
   buffer's project differs from the one the running process was started
   for, when the project's flake has changed since it started (one has
   appeared or gone, or its `flake.nix` or `flake.lock` has changed, after
   `nix flake update`, say), or when no process runs.  The project's
   flake is found by the resolver's rule: the nearest `flake.nix` at or
   above the root, no higher than its git checkout.

The buffer's project is its **root**: the directory of the nearest
`.agda-lib` at or above the file, or the file's own directory when there
is none.  That is the resolver's rule, and the rule Agda uses to find a
file's library; the package computes it itself, from the file's
truename (which it also gives the resolver), so that a load never waits
on Nix to learn whether to restart.  A file with no `.agda-lib` gets a
root of its own directory because Agda reads such a file in the project
of its working directory: a restart keyed only by repository would check
it in whatever project came before.

The package names no project.  Every file goes to the resolver, which
answers in one of four ways, as follows:

+  **An Agda, already built**: it starts.  A warm answer took 0.16 s on
   the machine measured.
+  **An Agda not built yet**: the echo area says that a build is starting
   and that Emacs waits for it; then the resolver builds it (once per
   change of the flake's inputs) and it starts.
+  **Nothing decided, and a choice would settle it** (a flake you have not
   trusted, a flake with several Agda environments and no default, a
   flake with no Agda at all): the package offers the resolver's
   candidates through `completing-read`, remembers the pick with the
   resolver's `--choose` (for every worktree of the project), and starts
   it.  For a flake you have not trusted, the candidates include trusting
   its repository, when that would decide ("Trusting your checkouts",
   below).  A dev shell is offered with the words "entering it runs the
   project's shell hook", because choosing one is consent to run that
   project's code as you.
+  **A failure** (an evaluation or a build that failed, a flake with no
   lock): the package shows the resolver's one line and starts no Agda.
   It never runs some other Agda instead: an Agda still running for
   another project is stopped first, as agda2-mode's own restart does.

A file in no project with a flake, and with no choice remembered, gets
`agda-for-project-fallback`: by default `agda2-program-name` as you set
it, which is what agda2-mode would run without the package.

## Each Agda's own agda2-mode

(See also [#110], and [the record of 2026-11-29][record-11-29].)

Passing the version check is all that binding `agda2-version` does.  The
elisp that sends commands and reads Agda's replies is whichever agda2-mode
is loaded, and Agda's protocol changes under one version number.  The
released Agda 2.9.0 changed four replies, as follows:

+  `agda2-highlight-load-and-delete-action` and
   `agda2-highlight-add-annotations` name the buffer to paint.
+  `agda2-verbose` takes more arguments.
+  `agda2-solve-action` is new.

An earlier build that also reports `Agda version 2.9.0` (built with GHC
9.10.3, where the release's Nix build uses 9.12.2) speaks the older
protocol, and so does the agda2-mode Doom installs (agda/agda commit
`0d52fa2`, of 2025-12-07).  Under that agda2-mode the release's first
highlighting reply fails, and the rest of that output is dropped:

    error in process filter: More arguments than expected for
    ‘agda2-highlight-load-and-delete-action’ (nil, got
    (agda2-highlight-load-and-delete-action "/tmp/agda2-mode<pid>-0" nil))

So each start does two more things, as follows:

+  **It loads the started Agda's own agda2-mode**, when
   `agda-for-project-load-agda-mode` is on (the default).  It asks the
   program where its mode is, with `PROGRAM --emacs-mode locate` under the
   start's environment (8 to 13 ms for each kind of program the resolver
   returns: a package, a dev shell's wrapper), and compares that directory
   with the loaded mode's, which is the directory of the file that defined
   `agda2-mode` last.  When they differ it loads `eri`, `annotation`,
   `agda2-queue`, `agda-input`, `agda2`, `agda2-highlight`,
   `agda2-abbrevs` and `agda2-mode` from it, in that order, before Agda
   starts: 13 to 36 ms.  A start with the mode already loaded loads
   nothing.  `agda2` is among the files because it declares the types of
   the replies that agda2-mode from Agda 2.9.0 on checks, and Agda 2.8.0's
   `agda2.el` declares none: a later mode loaded over 2.8.0's without its
   own `agda2` refuses every reply ("The function ‘agda2-status-action’ is
   not a valid Agda command").
+  **It waits for Agda's first prompt.**  Agda 2.9.0's `agda2-restart`
   marks Agda busy and waits for that prompt; older ones (2.8.0's, Doom's)
   return before it is read.  The package restarts Agda just before a
   load, so under an older restart the load is sent first, the startup
   prompt is then taken as the load's end, and the load's highlighting is
   dropped with no error shown.  The restart that runs just after a swap
   is the one loaded before it (the advice holds that definition), so a
   switch from a 2.8.0 project to a 2.9.0 one meets the race too.  The
   package therefore marks Agda busy itself after every start, unless the
   prompt has been read already, and waits until agda2-mode's output
   filter clears the mark.  A small advice before the filter notes the
   prompt; searching the `*agda2*` buffer for it does not work, since the
   first prompt arrives as a chunk of its own, which the filter does not
   echo there.  The wait allows `agda2-restart-timeout` seconds for each
   piece of output (5 when the loaded mode has no such option); on a
   timeout it clears the mark before it says so, since a stale mark
   refuses every other buffer's commands.

When the program does not say where its mode is (an Agda older than
`--emacs-mode`, a wrapper that refuses the flag, an Agda installed without
its data files), or names a directory without one of the eight files,
nothing is loaded: the loaded mode serves it, and the echo area says so
once for that program.  The start is not refused, since that Agda worked
under the package before this change.  When a file of the mode fails to
load, the start is refused with the file and the error, and the next
start loads its mode's files again even if that mode looks loaded, since
the files loaded before the failure are mixed with the old mode's.

**What a reload keeps.**  `load` redefines every function and every
reply's declared types, and keeps every variable that already has a
value.  Read from the four modes' forms (2.8.0's, Doom's, the early
build's and the release's) and tested in the runs below, as follows:

+  **The keymap** is the first mode's, with your bindings and Doom's.  For
   every command the release's command table binds, the older tables bind
   the same key; 2.8.0's and Doom's also bind `M-.` and `M-,`, which the
   release leaves to xref, and every mode defines both commands.
+  **Your settings** stay, as do the input method's translations
   (`agda-input-translations`, whose default the release changed): the
   input method keeps those of the first `agda-input` loaded.
+  **`agda2-version`** keeps the first mode's value, and the package binds
   it at every start; the syntax table is a constant from Agda 2.9.0 on,
   reset when such a mode loads.
+  **`with-eval-after-load 'agda2-mode`** bodies run again at each swap
   (Doom's `after!` expands to one), since each load provides the feature
   again: key bindings and advice are idempotent, but a body that pushes
   onto a list or toggles a setting runs once per swap.
+  **A buffer set up by one mode is served by another** in most switches:
   opening a file runs the loaded mode's setup, and the load that follows
   swaps.  Every run of the record does this, and loads, highlights,
   gives and shows constraints in such buffers.
+  **The swapped mode runs from source**, since the Nix data directories
   hold `.el` files only: on agda-lattices' largest module (71 KB) a warm
   load took 0.5 to 0.6 s under the early build's mode from source and
   0.4 s under Doom's byte-compiled mode, which speaks the same protocol.

## Installing

The package needs the resolver on `exec-path`, or named by
`agda-for-project-program`.  With Nix (before Nix 2.30, the command is
`nix profile install`):

    nix profile add github:formalverification/agda-native-ide#agda-for-project

or, to keep it as a gc root at a fixed path (which works whatever PATH
Emacs inherited):

    nix build github:formalverification/agda-native-ide#agda-for-project \
      -o ~/.cache/agda-for-project-bin

and then `(setq agda-for-project-program
(expand-file-name "~/.cache/agda-for-project-bin/bin/agda-for-project"))`.

**Plain Emacs**, from a checkout of this repository:

```elisp
(use-package agda-for-project
  :load-path "~/git/formalverification/agda-native-ide/main/emacs"
  :config (agda-for-project-mode 1))
```

or, with Emacs 30's `:vc`, straight from GitHub:

```elisp
(use-package agda-for-project
  :vc (:url "https://github.com/formalverification/agda-native-ide"
       :lisp-dir "emacs" :rev :newest)
  :config (agda-for-project-mode 1))
```

**Doom Emacs**: in `packages.el`,

```elisp
(package! agda-for-project
  :recipe (:host github :repo "formalverification/agda-native-ide"
           :files ("emacs/agda-for-project.el")))
```

and in `config.el`,

```elisp
(agda-for-project-mode 1)
```

then `doom sync` and restart Emacs.  The mode command is autoloaded, so
the call loads the package.

Both installs were tested on 2026-11-08, from [#98]'s branch, in scratch
Emacs directories under Emacs 29.3: the `:vc` specification through
`package-vc-install` (which Emacs 30's `use-package :vc` calls), and the
Doom recipe through Doom's own copy of straight.el, which `package!`
hands it to.  Enable the mode before the first Agda file is
opened, since agda2-mode starts Agda when it opens one.

A running Agda keeps the program it was started with; after installing,
restart Emacs, or Agda (`C-c C-x C-r`) in a buffer of the right project.

**If `doom sync` fails** with `couldn't find remote ref refs/heads/master`
from straight.el's clone of MELPA, the clone predates MELPA's move of its
default branch from `master` to `main`: straight.el fetches the branch the
clone names as its remote's HEAD, still `master` there.  Point the clone
at `main`, then run `doom sync` again (met and fixed in a Doom
configuration on 2026-11-09):

    cd ~/.config/emacs/.local/straight/repos/melpa
    git remote set-branches origin main
    git fetch origin
    git remote set-head origin main
    git branch -m master main
    git branch -u origin/main main
    git branch -r -d origin/master
    git merge --ff-only origin/main

## Trusting your checkouts

The resolver runs what it discovers in a flake (an Agda environment, or a
dev shell's own `agda`) only for a flake you trust, since running it runs
the flake's code as you ([the resolver's note][project-agda], "Trusting a
flake").  So the first `C-c C-l` in a repository you have not trusted
opens the chooser; pick the entry that begins "trust the repository",
which trusts it and every worktree git lists for it, now and later.  Or
trust every checkout under a directory once, from a shell:

    agda-for-project --choose trust:$HOME/git

Either writes one line in `~/.config/agda-for-project/trusted`, which
VS Code's companion and agda-mcp read too, since they run the same
resolver; delete the line to take the trust back.  Picking one of a
project's Agdas in the chooser instead is consent for that project alone.

## Commands

+  `agda-for-project-explain` shows how the resolver answers for the
   current buffer (the project, the flake, how the Agda was decided, the
   program, its version and libraries), which root the running Agda was
   started for, and the directory of the agda2-mode that reads its
   replies.  It only looks; with a prefix argument it builds first.
+  `agda-for-project-choose` offers the candidates for the buffer's
   project and remembers the pick, then restarts Agda if it runs for this
   project.  Use it to give a project another Agda than discovery finds:
   agda-algebras' dev shell, for one, instead of its package.
+  `agda-for-project-forget` forgets the project's choice.

The package binds no keys.  `C-c C-x C-t` is free in agda2-mode-map:

```elisp
(with-eval-after-load 'agda2-mode
  (define-key agda2-mode-map (kbd "C-c C-x C-t") #'agda-for-project-choose))
```

## Options

+  `agda-for-project-program`: the resolver, by name on `exec-path` (the
   default, `agda-for-project`) or as a path.
+  `agda-for-project-fallback`: the Agda for a file in no project with a
   flake, and with no choice: `nil` (the default) for
   `agda2-program-name` and `agda2-program-args`; a string for another
   program; or `ask`, to offer the candidates as for a project whose flake
   decides nothing, and remember the pick for that directory.
+  `agda-for-project-load-agda-mode`: whether each Agda started is read by
   its own agda2-mode (`t`, the default; "Each Agda's own agda2-mode",
   above), or every Agda by the agda2-mode you loaded (`nil`).

## A session

One Emacs, five files in turn, each loaded with `C-c C-l`, on
2026-11-08 (an Intel Core i9-12900H with 62 GiB, Linux, Nix 2.34.8, GNU
Emacs 29.3 with Doom's agda2-mode, which reports 2.9.0).  The resolver's
cache was already warm; "registry" is the libraries file the running Agda
was given, read from the process.

| File | Agda | Registry | Resolved | Load |
|---|---|---|---|---|
| fls `master`, `Axiom/Set/Map/Extra.agda` | 2.8.0 | `6qscaqml…-libraries` | 0.18 s | 9.0 s |
| fls worktree on the older lock, same file | 2.8.0 | `xza7nddh…-libraries` | 0.22 s | 9.4 s |
| agda-algebras, `Setoid/Operations.lagda.md` | 2.9.0 | `v81rfymb…-libraries` | 0.19 s | 1.0 s |
| agda-lattices, `Lattices/Bounded/Covers.lagda.md` | 2.9.0 | its dev shell's `.agda/libraries` | 0.07 s | 2.3 s |
| fls `master`, `Axiom/Set/Map/Extra.agda` again | 2.8.0 | `6qscaqml…-libraries` | 0.18 s | 9.8 s |

Every load ended `*All Done*`; the session took 42 s.  "Resolved" is the
resolver's answer for the start; "Load" runs from `C-c C-l` to Agda's
verdict and includes the restart (the first file's start came when it was
opened).  With an empty cache, the first resolution of each project took
2.4 to 4.7 s (linking a root, with every store path already present);
agda-lattices went through the chooser once, since its dev shell was not
trusted, and was remembered.  The same fls file under the configuration
this package replaced, which ran agda-algebras' Agda for every file of no
recognized checkout, fails at once: `Library 'standard-library-classes'
not found`.  Its Agda 2.9.0 was the build of 2026-11-08
(`1axa6adsvwbz…-Agda-2.9.0-bin`, GHC 9.10.3), from before the release
changed the protocol, whose replies Doom's agda2-mode reads; under the
released Agda 2.9.0 the same configuration fails ("Each Agda's own
agda2-mode", above).  The harness then reported Agda's verdict only, so
these runs say nothing of the highlighting.  A project whose Agda was
not in the store at all (a scratch flake on nixos-25.05, Agda 2.7.0.1)
waited 327 s for the resolver's download and build, then started and
checked.

To reproduce, with the resolver built (`nix build .#agda-for-project`)
and the paths changed to files of your own projects:

    H=~/.claude/skills/testing-agda-mode-in-batch-emacs/agda-mode-harness.el
    AGDA_FOR_PROJECT=$PWD/result/bin/agda-for-project \
    CONFIG=emacs/test/batch-probe.el CONFIG_UNDER_TEST=emacs/test/batch-config.el \
      emacs --batch -Q -l $H FILE...

The harness belongs to the testing-agda-mode-in-batch-emacs skill; it
opens each file, loads it through agda2-mode and prints Agda's verdict, and
`batch-probe.el` adds what the running process is and which agda2-mode
read its replies.  Leave `AGDA_DIR` as your Emacs has it: a wrapper that
sets `AGDA_DIR` only when it is unset (nixpkgs' `agdaWithPackages`) loses
its libraries to an `AGDA_DIR` the run sets.  The logs and the record of
every run are in [`docs/measurements/emacs-2026-11-08/`][runs] and [its
record][record].

## Sessions on the released Agda 2.9.0

On 2026-11-29 (the same machine, Nix 2.36.0, Emacs 29.3, starting from
Doom's agda2-mode), each order of [#110]'s table ran in one batch Emacs
per row, with four projects and three protocols, as follows:

+  formal-ledger-specifications (fls), `src/EssentialAgda.lagda.md`:
   Agda 2.8.0, read by 2.8.0's mode.
+  agda-groups, `src/Groups.lagda.md`, and agda-algebras at `66c324f8`,
   `src/Setoid/Operations.lagda.md`: the released Agda 2.9.0, read by its
   mode (`yzigqgsk…-Agda-2.9.0-data`).
+  agda-lattices, `src/Lattices/Dual.lagda.md`: the earlier build
   (`1axa6adsvwbz…-Agda-2.9.0-bin`), read by its mode
   (`95cx28xr…-Agda-2.9.0-data`).

| Files loaded in turn | Result |
|---|---|
| control: agda-groups, with the package as on `main` | exit 255 at the first load, with the error above |
| agda-groups twice; agda-algebras twice | each `*All Done*`, highlighted |
| agda-groups, fls, agda-groups; the same with agda-algebras | each `*All Done*`, highlighted |
| fls, agda-groups, fls; the same with agda-algebras | each `*All Done*`, highlighted |
| agda-groups, agda-lattices, agda-groups; the same with agda-algebras | each `*All Done*`, highlighted |
| fls, agda-algebras, agda-lattices, agda-groups, fls | each `*All Done*`, highlighted |

Each of the 27 loads ran under its own Agda and its own agda2-mode, with
no filter error and no warning.  Warm loads took 6.6 to 7.2 s for fls,
0.2 to 1.1 s for agda-algebras, 0.1 to 0.3 s for agda-groups and 1.9 to
2.0 s for agda-lattices; resolutions took 0.10 to 0.30 s.  The same nine
sessions with the stopgap that William's Doom configuration carried since
2026-11-27 loaded beside the package passed alike.  Two more checks, as
follows:

+  **Starting from Agda 2.8.0's own mode**, as a configuration that loads
   it at startup would: agda-groups, fls, agda-groups passed under the
   package (with or without the stopgap), and the stopgap alone failed at
   the first reply, since it reloads every file but `agda2`.
+  **A give in a buffer set up by another mode**: a scratch module of
   agda-algebras, opened under Doom's mode, and one of fls, opened under
   the release's, each loaded, given and shown its constraints after the
   other project's Agda had run: each give removed the goal and ended
   `*All Done*`.

The logs, the scripts and the record are in
[`docs/measurements/emacs-2026-11-29/`][runs-11-29] and [its
record][record-11-29].

## Limits

+  **One Agda per Emacs.**  agda2-mode keeps one process, so moving to a
   buffer of another project and loading it restarts Agda, and the first
   buffer needs `C-c C-l` again when you come back to it.
+  **A first build blocks Emacs.**  The resolver's build runs while
   agda2-mode waits for the program to start, and nothing but the echo
   area's line shows it: 327 s for a project whose Agda had to be
   downloaded.  A build that fails is tried again at every start, and each
   try costs its full time before the failure (about 9 minutes, in the
   case met).  Build a new lock's Agda from a shell first:
   `agda-for-project --explain FILE`.
+  **Every Agda is read by the mode you loaded** when
   `agda-for-project-load-agda-mode` is `nil`, or when the program does
   not say where its mode is.  Such a mode may refuse an Agda's replies,
   as Doom's refuses the released Agda 2.9.0's; and under a 2.9.0 mode,
   `C-c C-=` on Agda 2.8.0 sends `Cmd_constraints` with a normalization
   argument, which 2.8.0 does not read (`cannot read: IOTCM "…"
   NonInteractive Indirect ( Cmd_constraints Simplified )`).  With the
   option on, 2.8.0's own mode sends the form it reads, and `C-c C-=`
   answers (run of 2026-11-29).
+  **A swap keeps the first mode's variables** ("What a reload keeps",
   above): its keymap, its input translations, and the value of any
   variable a later mode defines with another default.  None of the four
   modes measured needs a value an older one set differently.
+  **Opening a file never asks.**  agda2-mode starts Agda when it opens a
   file, and a question or an error there would interrupt the open (a
   quit aborts `find-file`).  So a start made while a file opens only says
   what is missing, in the echo area, and starts nothing; the next
   `C-c C-l` asks, or fails with the resolver's line.
+  **A change to the flake beyond `flake.nix` and `flake.lock`** (a file
   the flake imports, an overlay) can change the project's Agda without a
   load noticing, since the package compares only those two files'
   times rather than ask the resolver on every load.  Restart Agda
   (`C-c C-x C-r`) after such a change.
+  **`C-c C-x C-s`** (agda2-mode's "switch to another version of Agda")
   sets `agda2-program-name`, which the mode now uses only for files in no
   project with a flake.

[#98]: https://github.com/formalverification/agda-native-ide/issues/98
[#110]: https://github.com/formalverification/agda-native-ide/issues/110
[adr-0004]: ../adr/0004-each-projects-own-agda.md
[project-agda]: project-agda.md
[record]: ../measurements/emacs-2026-11-08.json
[runs]: ../measurements/emacs-2026-11-08/
[record-11-29]: ../measurements/emacs-2026-11-29.json
[runs-11-29]: ../measurements/emacs-2026-11-29/
