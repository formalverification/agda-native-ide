;;; steps.el --- agda2-mode commands in turn, in batch, buffers kept open  -*- lexical-binding: t; -*-

;; File: docs/measurements/emacs-2026-11-29/steps.el
;;
;; Usage:
;;
;;   CONFIG_UNDER_TEST=<elisp> emacs --batch -Q -l steps.el STEP...
;;
;; Optional environment: AGDA_MODE_DIR, the agda2-mode loaded first
;; (default: Doom's straight build), as in the testing-agda-mode-in-batch-emacs
;; skill's harness.
;;
;; Each STEP is COMMAND:FILE, where COMMAND is one of the following:
;;
;;   load         `agda2-load' (C-c C-l)
;;   give         `agda2-give' (C-c C-SPC) in the first goal of FILE
;;   constraints  `agda2-show-constraints' (C-c C-=), called interactively
;;
;; A file is opened once, at its first step, and its buffer is kept: a later
;; step in it runs in a buffer that agda2-mode set up earlier, perhaps under
;; another Agda's agda2-mode.  After each step the script prints Agda's info
;; lines, whether the buffer is highlighted, the directory of the agda2-mode
;; loaded (the file that defined `agda2-mode' last), the seconds the step
;; took, and for a give whether the goal is gone.  A reply the loaded mode
;; refuses ends the run with exit status 255, as in the harness.

(require 'subr-x)

(let ((dir (or (getenv "AGDA_MODE_DIR")
               (car (file-expand-wildcards
                     (expand-file-name "~/.config/emacs/.local/straight/build-*/agda2-mode"))))))
  (add-to-list 'load-path dir))
(require 'agda2-mode)
(add-to-list 'auto-mode-alist '("\\.lagda\\.md\\'" . agda2-mode))
(setq agda2-version (or (getenv "AGDA2_VERSION") "2.8.0"))
(load (expand-file-name (getenv "CONFIG_UNDER_TEST")) nil t)

(defun steps/settle ()
  "Wait until no command is in flight and Agda is silent for 2 s."
  (let ((n 0))
    (while (and agda2-in-progress (< n 900))
      (accept-process-output nil 1)
      (setq n (1+ n))))
  (while (accept-process-output nil 2)))

(defun steps/wait (regexp timeout)
  "Wait up to TIMEOUT seconds for REGEXP in the *agda2* buffer."
  (let ((start (float-time)) seen)
    (while (and (not seen) (< (- (float-time) start) timeout))
      (setq seen (and (get-buffer "*agda2*")
                      (with-current-buffer "*agda2*"
                        (save-excursion (goto-char (point-min))
                                        (re-search-forward regexp nil t)))))
      (unless seen (accept-process-output nil 0.5)))
    seen))

(defun steps/info ()
  "The info and error lines of the *agda2* buffer."
  (with-current-buffer "*agda2*"
    (let (out)
      (goto-char (point-min))
      (while (re-search-forward
              "(agda2-info-action \"\\([^\"]*\\)\" \"\\([^\"]\\{0,160\\}\\)\\|\\(cannot read.\\{0,120\\}\\)" nil t)
        (push (if (match-string 3) (match-string 3)
                (format "%s %s" (match-string 1)
                        (replace-regexp-in-string "\\\\n" " " (match-string 2))))
              out))
      (nreverse out))))

(defun steps/mode-dir ()
  "The directory of the agda2-mode loaded last."
  (let ((file (symbol-file 'agda2-mode 'defun)))
    (if file (file-truename (file-name-directory file)) "(unknown)")))

(dolist (step (prog1 command-line-args-left (setq command-line-args-left nil)))
  (let* ((colon (string-search ":" step))
         (command (substring step 0 colon))
         (file (expand-file-name (substring step (1+ colon))))
         (buffer (or (get-file-buffer file) (find-file-noselect file)))
         (t0 nil))
    (with-current-buffer buffer
      (unless (eq major-mode 'agda2-mode) (agda2-mode))
      (steps/settle)
      (when (get-buffer "*agda2*")
        (with-current-buffer "*agda2*" (erase-buffer)))
      (setq t0 (float-time))
      (condition-case err
          (pcase command
            ("load" (agda2-load)
             (steps/wait "(agda2-info-action \"\\*\\(All [^\"]*\\|Error\\)\\*" 600))
            ("give" (goto-char (point-min))
             (search-forward "{!")
             (agda2-give)
             (steps/wait "(agda2-info-action \"\\*\\(All [^\"]*\\|Error\\)\\*\\|cannot read" 120))
            ("constraints" (call-interactively #'agda2-show-constraints)
             (steps/wait "(agda2-info-action \"\\*\\(Constraints\\|All [^\"]*\\|Error\\)\\*\\|cannot read" 120))
            (_ (error "Unknown step %s" command)))
        (error (message "  %s signaled: %S" command err)))
      (let ((seconds (- (float-time) t0)))
        (steps/settle)
        (message "%s %s\n  agda: %s\n  %s\n  highlighted: %s\n  agda2-mode %s\n  seconds %.1f%s"
                 command file
                 (if (process-live-p agda2-process)
                     (string-join (process-command agda2-process) " ")
                   "no Agda process")
                 (string-join (or (steps/info) '("(no info line)")) "\n  ")
                 (if (text-property-not-all (point-min) (point-max) 'annotation-faces nil) "yes" "NO")
                 (steps/mode-dir)
                 seconds
                 (if (equal command "give")
                     (format "\n  goal gone: %s" (if (save-excursion (goto-char (point-min))
                                                                     (search-forward "{!" nil t))
                                                    "NO" "yes"))
                   ""))))))

(ignore-errors (agda2-term))

;;; steps.el ends here
