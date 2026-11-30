;;; swap-time.el --- what one swap of agda2-mode costs, in batch  -*- lexical-binding: t; -*-

;; File: docs/measurements/emacs-2026-11-29/swap-time.el
;;
;; Usage: emacs --batch -Q -l swap-time.el FIRST DIR...
;;
;; Loads the agda2-mode in FIRST (as Emacs would at startup), then, for each
;; DIR in turn, the files agda-for-project.el loads for a swap, in its
;; order, and prints the seconds each swap took.  Also reports, after the
;; last, whether `agda2-highlight-load-and-delete-action' is byte-code
;; (compiled) or interpreted, since a swap loads source.

(require 'subr-x)
(let ((first (pop command-line-args-left)))
  (add-to-list 'load-path first)
  (require 'agda2-mode))
(dolist (dir (prog1 command-line-args-left (setq command-line-args-left nil)))
  (let ((t0 (float-time)))
    (dolist (name '("eri" "annotation" "agda2-queue" "agda-input" "agda2"
                    "agda2-highlight" "agda2-abbrevs" "agda2-mode"))
      (let ((file (locate-file name (list dir) (get-load-suffixes))))
        (when file (load file nil t t))))
    (message "swap to %s: %.3f s" dir (- (float-time) t0))))
(message "agda2-highlight-load-and-delete-action compiled: %s"
         (byte-code-function-p (indirect-function 'agda2-highlight-load-and-delete-action)))

;;; swap-time.el ends here
