;;; stopgap.el --- lines 172 to 229 of ~/.config/doom/config.el, 2026-11-29  -*- lexical-binding: t; -*-
;; Each Agda talks to its own agda2-mode (2026-11-27).  Agda's Emacs protocol
;; changes between versions: 2.9.0 names the target buffer in its
;; highlighting replies, and the agda2-mode Doom installs (a snapshot of
;; Agda's development branch from before that change) refuses them ("More
;; arguments than expected for `agda2-highlight-load-and-delete-action'"),
;; losing the rest of each reply.  So when agda-for-project starts an Agda,
;; load that Agda's own agda2-mode, from `--emacs-mode locate', if another
;; is loaded; advice survives the reload.
;;
;; Agda 2.9.0's agda2-restart also waits for Agda's first prompt, and older
;; ones (2.8.0's, Doom's snapshot's) return before it is read; a command
;; sent then is taken as finished when the prompt arrives, and its
;; highlighting is dropped.  agda-for-project restarts Agda just before a
;; load, and the restart that runs is the one loaded before the swap, so
;; wait for that prompt here when it is unread.
(defvar my/agda2-mode-dir
  (when-let* ((lib (locate-library "agda2-mode"))) (file-name-directory lib))
  "The directory of the agda2-mode elisp loaded now.")

(defun my/agda2-mode-dir-of (program)
  "The directory of PROGRAM's own agda2-mode, or nil."
  (with-temp-buffer
    (when (eql 0 (ignore-errors (call-process program nil t nil "--emacs-mode" "locate")))
      (let ((el (car (last (split-string (buffer-string) "\n" t)))))
        (and el (file-exists-p el) (file-name-directory el))))))

(defun my/agda2-mode-for-program (restart &rest args)
  "Around `agda2-restart', inside agda-for-project's advice.
Load the elisp of the Agda about to start, then wait for its first
prompt.  RESTART is the original function and ARGS its arguments."
  (let ((dir (and (stringp agda2-program-name)
                  (my/agda2-mode-dir-of agda2-program-name))))
    (when (and dir (not (equal (file-truename dir)
                               (and my/agda2-mode-dir (file-truename my/agda2-mode-dir)))))
      (dolist (f '("eri" "annotation" "agda2-queue" "agda-input"
                   "agda2-highlight" "agda2-abbrevs" "agda2-mode"))
        (load (expand-file-name f dir) nil t))
      (setq my/agda2-mode-dir dir)
      (message "agda2-mode: loaded the elisp of %s" agda2-program-name)))
  (prog1 (apply restart args)
    (when (and (boundp 'agda2-process) (process-live-p agda2-process)
               (not (process-get agda2-process 'my/agda2-prompted)))
      (setq agda2-in-progress 'busy)
      (while agda2-in-progress
        (unless (accept-process-output agda2-process 10 nil t)
          (setq agda2-in-progress nil)
          (error "Agda printed no prompt in 10 s"))))))

(defun my/agda2-note-prompt (proc chunk)
  "Before `agda2-output-filter': note that PROC has printed its prompt.
CHUNK is the output; the first prompt arrives as a chunk of its own,
which the filter does not echo to *agda2*."
  (when (string-search agda2-output-prompt chunk)
    (process-put proc 'my/agda2-prompted t)))

(with-eval-after-load 'agda2-mode
  (advice-add 'agda2-restart :around #'my/agda2-mode-for-program '((depth . 90)))
  (advice-add 'agda2-output-filter :before #'my/agda2-note-prompt))
