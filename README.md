# project-view-mode

A minimal side window for Emacs that lists all `project.el` projects with currently open buffers.

## Features

- **Project Overview:** Displays open `project.el` projects in a dedicated side panel, grouping buffers without a project root under `Unknown`.
- **Smart Switching:** Remembers the last active buffer for each project and switches the main editing window to it.
- **Buffer Tree:** Optionally displays a nested tree of open buffers under each project.
- **Modified Indicators:** Shows open buffer counts with a `*` suffix if any file buffer in the project has unsaved changes.
- **Speedbar Sync:** Optionally re-roots Speedbar when switching projects if it is open.
- **Clean UI:** Hides the mode-line and tab-line, locks window width, and avoids `mouse-face` hover lag on PGTK/Wayland by default.

## Requirements

- Emacs 29.1 or later
- `project` 0.9.8 or later (built-in in Emacs 29+)

## Installation

### `use-package` (Emacs 29+ `:vc`)

```elisp
(use-package project-view-mode
  :vc (:url "[https://github.com/your-username/project-view-mode](https://github.com/your-username/project-view-mode)")
  :bind ("C-c p v" . project-view-toggle)
  :custom
  (project-view-side 'right)
  (project-view-window-width 28)
  (project-view-show-count t)
  (project-view-show-buffers nil)
  (project-view-sync-speedbar t)
  (project-view-mouse-highlight nil))

```

### Manual / Local `use-package`

Clone the repository or place `project-view-mode.el` in your `load-path`:

```elisp
(use-package project-view-mode
  :load-path "~/.emacs.d/lisp/project-view-mode"
  :bind ("C-c p v" . project-view-toggle))

```

## Keybindings

| Key | Command | Description |
| --- | --- | --- |
| `RET` / `<mouse-1>` | `project-view-switch` | Switch main window to the project or buffer at point |
| `g` | `project-view-refresh` | Refresh the project list |
| `q` | `project-view-toggle` | Close the side panel |

## Customization

| Variable | Default | Description |
| --- | --- | --- |
| `project-view-buffer-name` | `"*Project View*"` | Buffer name for the side panel |
| `project-view-window-width` | `28` | Width of the side window in columns |
| `project-view-side` | `'right` | Side of the frame (`'left` or `'right`) |
| `project-view-show-count` | `t` | Show open buffer count and modified indicator (`*`) |
| `project-view-show-buffers` | `nil` | Show a nested tree of open buffers under each project |
| `project-view-sync-speedbar` | `t` | Re-root Speedbar on project switch if it is open |
| `project-view-buffer-predicate` | `#'project-view-default-buffer-p` | Predicate to filter which buffers count toward open projects |
| `project-view-mouse-highlight` | `nil` | Highlight rows on hover (disabled by default for Wayland/PGTK performance) |

### Hooks

* `project-view-after-switch-hook`: Runs after switching projects. Each function receives the project `root` directory as its argument.

### Faces

* `project-view-heading`
* `project-view-active-project`
* `project-view-inactive-project`
* `project-view-count`
* `project-view-buffer`
* `project-view-active-buffer`

## License

GPL-3.0-or-later
