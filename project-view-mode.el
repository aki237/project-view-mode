;;; project-view-mode.el --- Right-side panel for open project.el projects -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Aki

;; Author: Aki
;; Version: 0.2.0
;; Package-Requires: ((emacs "29.1") (project "0.9.8"))
;; Keywords: project, convenience, tools
;; URL: https://github.com/your-username/project-view-mode

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; `project-view-mode' displays a minimal side window listing all
;; `project.el' projects that currently have open buffers.
;;
;; Selecting a project or buffer (via RET or left-click) switches the
;; main editing window to it and optionally re-roots Speedbar if open.

;;; Code:

(require 'project)
(require 'seq)
(require 'subr-x)

(defgroup project-view nil
  "Minimal side panel listing open `project.el' projects."
  :group 'project
  :prefix "project-view-")

(defcustom project-view-buffer-name "*Project View*"
  "Buffer name used by `project-view-mode'."
  :type 'string
  :group 'project-view)

(defcustom project-view-window-width 28
  "Width in columns of the `project-view-mode' side window."
  :type 'integer
  :group 'project-view)

(defcustom project-view-side 'right
  "Side of the frame where `project-view-mode' opens."
  :type '(choice (const :tag "Left" left)
                 (const :tag "Right" right))
  :group 'project-view)

(defcustom project-view-sync-speedbar t
  "When non-nil, re-root Speedbar when switching projects if it is open."
  :type 'boolean
  :group 'project-view)

(defcustom project-view-show-count t
  "When non-nil, show the open buffer count next to each project.
Includes a `*' suffix if any buffer in the project is modified."
  :type 'boolean
  :group 'project-view)

(defcustom project-view-show-buffers nil
  "When non-nil, display a tree of open buffers under each project."
  :type 'boolean
  :group 'project-view)

(defcustom project-view-buffer-predicate #'project-view-default-buffer-p
  "Predicate called with a buffer to decide if it belongs to an open project."
  :type 'function
  :group 'project-view)

(defcustom project-view-mouse-highlight nil
  "When non-nil, highlight rows with `mouse-face' on hover.
Disabled by default because `mouse-face' repaints can feel laggy on PGTK/Wayland."
  :type 'boolean
  :group 'project-view)

(defface project-view-heading
  '((t (:inherit shadow :weight bold :height 0.85)))
  "Face used for the heading line in `project-view-mode'."
  :group 'project-view)

(defface project-view-active-project
  '((t (:inherit success :weight bold)))
  "Face used for the currently active project in `project-view-mode'."
  :group 'project-view)

(defface project-view-inactive-project
  '((t (:inherit default)))
  "Face used for inactive projects in `project-view-mode'."
  :group 'project-view)

(defface project-view-count
  '((t (:inherit shadow)))
  "Face used for the buffer count suffix in `project-view-mode'."
  :group 'project-view)

(defface project-view-buffer
  '((t (:inherit default)))
  "Face used for buffer entries in `project-view-mode'."
  :group 'project-view)

(defface project-view-active-buffer
  '((t (:inherit font-lock-keyword-face :weight bold)))
  "Face used for the currently active buffer in `project-view-mode'."
  :group 'project-view)

(defvar project-view-after-switch-hook nil
  "Hook run after switching to a project from `project-view-mode'.
Each function is called with one argument, the project ROOT directory.")

(defvar project-view--last-buffers (make-hash-table :test 'equal)
  "Hash table mapping project ROOT to its last active buffer.")

(defun project-view--record-last-buffer (buf)
  "Record BUF as the last active buffer for its project."
  (when (and (buffer-live-p buf)
             (funcall project-view-buffer-predicate buf))
    (let ((root (car (project-view--buffer-project-info buf))))
      (puthash root buf project-view--last-buffers))))

(defun project-view-default-buffer-p (buffer)
  "Return non-nil if BUFFER should count toward an open project."
  (and (buffer-live-p buffer)
       (buffer-file-name buffer)))

(defun project-view--buffer-project-info (buf)
  "Return (ROOT . NAME) for BUF, or (unknown . \"Unknown\") if none."
  (if-let* ((proj (with-current-buffer buf (project-current)))
            (root (expand-file-name (project-root proj)))
            (name (file-name-nondirectory (directory-file-name root))))
      (cons root name)
    (cons 'unknown "Unknown")))

(defun project-view--open-projects ()
  "Return a sorted list of (ROOT NAME BUFS) for open projects.
Buffers without a `project.el' root are grouped under \"Unknown\" at the end."
  (let ((table (make-hash-table :test 'equal))
        result)
    (dolist (buf (buffer-list))
      (when (funcall project-view-buffer-predicate buf)
        (let* ((info (project-view--buffer-project-info buf))
               (root (car info))
               (name (cdr info))
               (entry (gethash root table)))
          (if entry
              (setcdr (cdr entry) (cons buf (cddr entry)))
            (puthash root (list root name buf) table)))))
    (maphash (lambda (_root entry)
               ;; Keep buffers in alphabetical order
               (let ((bufs (sort (cddr entry)
                                 (lambda (a b)
                                   (string< (buffer-name a) (buffer-name b))))))
                 (push (list (car entry) (cadr entry) bufs) result)))
             table)
    (sort result
          (lambda (a b)
            (cond
             ((eq (car a) 'unknown) nil)
             ((eq (car b) 'unknown) t)
             (t (string< (cadr a) (cadr b))))))))

(defun project-view--main-window ()
  "Return the primary editing window, skipping sidebars and dedicated windows."
  (let ((sb-win (and (boundp 'speedbar-buffer)
                     (buffer-live-p speedbar-buffer)
                     (get-buffer-window speedbar-buffer)))
        (pv-win (get-buffer-window project-view-buffer-name)))
    (or (seq-find (lambda (w)
                    (and (not (eq w sb-win))
                         (not (eq w pv-win))
                         (not (window-dedicated-p w))))
                  (window-list))
        (next-window))))

(defun project-view--sync-speedbar (root)
  "If Speedbar is open and syncing is enabled, update its directory to ROOT."
  (when (and project-view-sync-speedbar
             (stringp root)
             (boundp 'speedbar-buffer)
             (buffer-live-p speedbar-buffer)
             (get-buffer-window speedbar-buffer))
    (let ((default-directory root))
      (with-current-buffer speedbar-buffer
        (when (fboundp 'speedbar-update-contents)
          (speedbar-update-contents))))))

;;;###autoload
(defun project-view-switch ()
  "Switch the main window to the project or buffer at point."
  (interactive)
  (let* ((bol (line-beginning-position))
         (eol (line-end-position))
         (pos (or (and (get-text-property (point) 'project-view-buf) (point))
                  (text-property-not-all bol eol 'project-view-buf nil)))
         (buf (and pos (get-text-property pos 'project-view-buf)))
         (root (and pos (get-text-property pos 'project-view-root)))
         (target (project-view--main-window)))
    (when (and buf (buffer-live-p buf))
      (when (window-live-p target)
        (project-view--record-last-buffer (window-buffer target))
        (select-window target))
      (switch-to-buffer buf)
      (project-view--record-last-buffer buf)
      (project-view--sync-speedbar root)
      (run-hook-with-args 'project-view-after-switch-hook root)
      (project-view-refresh))))

(defun project-view-mouse-click (event)
  "Move point to the clicked line from EVENT and switch to that project/buffer."
  (interactive "e")
  (mouse-set-point event)
  (project-view-switch))

(defvar-keymap project-view-mode-map
  :doc "Keymap for `project-view-mode'."
  :parent special-mode-map
  "RET"       #'project-view-switch
  "<mouse-1>" #'project-view-mouse-click
  "g"         #'project-view-refresh
  "q"         #'project-view-toggle)

;;;###autoload
(define-derived-mode project-view-mode special-mode "Project-View"
  "Major mode for displaying open `project.el' projects in a side pane."
  :group 'project-view
  (setq-local mode-line-format nil
              tab-line-format nil
              truncate-lines t
              window-size-fixed 'width
	      mouse-highlight (and project-view-mouse-highlight 1)
	      ))

;;;###autoload
(defun project-view-refresh (&rest _)
  "Refresh the contents of the `project-view-mode' buffer while preserving point."
  (interactive)
  (when-let* ((buf (get-buffer project-view-buffer-name)))
    (let* ((main-win (project-view--main-window))
           (cur-buf (if (window-live-p main-win)
                        (window-buffer main-win)
                      (current-buffer)))
           (_ (project-view--record-last-buffer cur-buf))
           (cur-root (car (project-view--buffer-project-info cur-buf)))
           (projects (project-view--open-projects))
           (hover-props (when project-view-mouse-highlight
                          '(mouse-face highlight)))
           (pv-win (get-buffer-window buf))
           (saved-line (with-current-buffer buf
                         (line-number-at-pos (if (window-live-p pv-win)
                                                 (window-point pv-win)
                                               (point)))))
           (saved-col (with-current-buffer buf
                        (save-excursion
                          (goto-char (if (window-live-p pv-win)
                                         (window-point pv-win)
                                       (point)))
                          (current-column))))
           (target-pos nil))
      (with-current-buffer buf
        (let ((inhibit-read-only t))
          (erase-buffer)
          (unless (derived-mode-p 'project-view-mode)
            (project-view-mode))
          (insert (propertize " OPEN PROJECTS" 'face 'project-view-heading) "\n")
          (if (null projects)
              (insert (propertize "  (none)" 'face 'shadow) "\n")
            (dolist (entry projects)
              (let* ((root (nth 0 entry))
                     (name (nth 1 entry))
                     (bufs (nth 2 entry))
                     (last-buf (gethash root project-view--last-buffers))
                     (project-target (if (and last-buf (memq last-buf bufs))
                                         last-buf
                                       (car bufs)))
                     (active-p (equal root cur-root))
                     (modified-p (seq-some (lambda (b)
                                             (and (buffer-file-name b)
                                                  (buffer-modified-p b)))
                                           bufs))
                     (count-str (if project-view-show-count
                                    (propertize
                                     (format " (%d%s)"
                                             (length bufs)
                                             (if modified-p "*" ""))
                                     'face 'project-view-count)
                                  ""))
                     (line-text (format " %s %s" (if active-p "▸" " ") name))
                     (line-start (point)))
                (when (and active-p (null target-pos))
                  (setq target-pos line-start))
                (insert (apply #'propertize
                               (concat line-text count-str)
                               'face (if active-p
                                         'project-view-active-project
                                       'project-view-inactive-project)
                               'project-view-root root
                               'project-view-buf project-target
                               hover-props)
                        "\n")
                (when project-view-show-buffers
                  (let ((last-in-list (car (last bufs))))
                    (dolist (b bufs)
                      (let* ((is-cur (eq b cur-buf))
                             (is-last (eq b last-in-list))
                             (branch (if is-last "   └─ " "   ├─ "))
                             (mod (if (and (buffer-file-name b)
                                           (buffer-modified-p b))
                                      "*"
                                    ""))
                             (b-start (point)))
                        (when is-cur
                          (setq target-pos b-start))
                        (insert (apply #'propertize
                                       (concat branch (buffer-name b) mod)
                                       'face (if is-cur
                                                 'project-view-active-buffer
                                               'project-view-buffer)
                                       'project-view-root root
                                       'project-view-buf b
                                       hover-props)
                                "\n"))))))))
          ;; Prefer the active project/buffer line; fall back to saved line/col
          (let ((final-pos (or target-pos
                               (save-excursion
                                 (goto-char (point-min))
                                 (forward-line (1- saved-line))
                                 (move-to-column saved-col)
                                 (point)))))
            (goto-char final-pos)
            (when (window-live-p pv-win)
              (set-window-point pv-win final-pos))))))))

;;;###autoload
(defun project-view-toggle ()
  "Toggle the `project-view-mode' side pane and focus it when opening."
  (interactive)
  (if-let* ((win (get-buffer-window project-view-buffer-name)))
      (progn
        (delete-window win)
        (remove-hook 'window-buffer-change-functions #'project-view-refresh)
        (remove-hook 'kill-buffer-hook #'project-view-refresh))
    (let ((buf (get-buffer-create project-view-buffer-name)))
      (with-current-buffer buf
        (unless (derived-mode-p 'project-view-mode)
          (project-view-mode)))
      (project-view-refresh)
      (when-let* ((win (display-buffer-in-side-window
                        buf
                        `((side . ,project-view-side)
                          (slot . 0)
                          (window-width . ,project-view-window-width)
                          (dedicated . t)
                          (window-parameters . ((no-delete-other-windows . t)))))))
        (select-window win))
      (add-hook 'window-buffer-change-functions #'project-view-refresh)
      (add-hook 'kill-buffer-hook #'project-view-refresh))))

(provide 'project-view-mode)

;;; project-view-mode.el ends here
