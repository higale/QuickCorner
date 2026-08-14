# Architecture

## Overview

QuickCorner is a single-process FireMonkey desktop application. A hidden owner
form manages application lifetime and system integration. The main form displays
groups and shortcut items backed by a JSON configuration file.

## Current Runtime Flow

```text
QuickCorner.dpr
  -> Create TPub and acquire the single-instance guard
  -> TFormGod
       -> tray icon and application menu
       -> mouse or timer activation
       -> TFormMain
            -> group list
            -> shortcut item list
            -> item and group editors
       -> TPub
            -> JSON configuration
```

## Main Units

| Unit | Responsibility |
| --- | --- |
| `QuickCorner.dpr` | Application initialization |
| `fmGod.pas` | Lifetime, tray menu, single instance callback, corner detection |
| `fmMain.pas` | Launcher UI, groups, layout, drag-and-drop import |
| `frmShortcutItem.pas` | Shortcut rendering, editing, and execution |
| `pub.pas` | Shared state, configuration path, theme, persistence |
| `utils/rjson.pas` | JSON value wrapper and persistence |
| `utils/common.pas` | Portable string, Base64, and bitmap helpers |
| `utils/FMXTrayIcon.pas` | Cross-platform tray or status icon and FMX menu mapping |
| `utils/WinSizeUtil.pas` | Borderless form resizing |
| `utils/DesktopUtils.pas` | Small desktop integrations selected by conditional compilation |

## Configuration Model

The configuration is stored as JSON. The important logical sections are:

- Application metadata
- UI theme, auto-hide, group-list layout, and window size
- Selected group
- Groups with caption, remark, icon, and shortcut items
- Shortcut caption, target, arguments, working directory, icon, elevation, and
  macOS new-instance preference

Both Windows and macOS store the configuration at
`~/.galeQuickCorner/config.json`.

Paths and launch semantics are currently Windows-oriented. Cross-platform
configuration should preserve shared presentation data while allowing a target
to be platform-specific.

## Desktop Integration

Native operations are regular functions with compile-time implementations:

```text
UI and configuration
        |
        v
DesktopUtils / FMXTrayIcon / WinSizeUtil
        +-- MSWINDOWS implementation
        +-- MACOS implementation
```

The desktop utilities cover:

- Single-instance coordination
- Main-window activation
- Target launch with arguments and working directory
- Reveal in Explorer or Finder
- Environment and home-path expansion
- Application icon extraction

On macOS, a shortcut may explicitly request a new application instance.
Application arguments also imply a new instance because the workspace launch
configuration only delivers argument arrays to a newly launched application.

Both desktop platforms use the same timer polling path. On Windows, hot-corner
hit testing uses physical mouse and display bounds, and placement uses the
physical work area, avoiding ambiguous FireMonkey logical coordinates in
offset multi-display layouts. Other platforms retain FireMonkey coordinates.
Users may enable any combination of the four corners, with bottom-right as the
default. The launcher moves to the matching work-area corner before it is
shown. Window coordinates are not persisted.

On macOS, an advisory file lock owns the single-instance decision and a
CoreFoundation distributed notification asks the existing process to activate.
`TFormGod` directly owns `TFMXTrayIcon`, which owns the native tray or status
item on both desktop platforms.
On macOS its menu is rebuilt from the FMX menu before each display so nested
items, actions, visibility, enabled state, and checked state remain
authoritative in one place. Single-instance coordination remains an explicit
desktop-resource lifecycle and is not owned by the icon component.

## Engineering Priorities

The target architecture is authoritative. Existing internal APIs and ownership
patterns are migration inputs, not compatibility contracts. Refactoring may
replace classes, constructors, globals, unit boundaries, and call sequences when
doing so produces a clearer and more maintainable design.

Do not introduce adapters, duplicate paths, or permanent conditional branches
only to preserve obsolete internal code. Update callers together and remove the
superseded implementation. Compatibility work should focus on configuration
data and verified user-visible Windows behavior; use explicit data migrations
and regression checks to protect them.

## Design Constraints

- Keep one shared FMX UI unless a verified platform limitation requires a split.
- Windows behavior is the compatibility baseline.
- Unsupported features must be reported explicitly in the UI rather than
  failing silently.
- Platform-specific configuration values must not make the complete
  configuration unreadable on another platform.
- Native object ownership and callback lifetimes must be explicit.

## Startup Ownership

Startup and shutdown are explicit in `QuickCorner.dpr`; desktop utility units
do not perform process-wide work during unit initialization:

1. Initialize paths and load configuration.
2. Acquire the single-instance guard.
3. Create the application owner form.
4. Create the main launcher and available tray or status resources.
5. Start timer-based corner activation.
6. Free application state and desktop resources in reverse ownership order.
