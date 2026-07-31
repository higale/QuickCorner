# macOS Porting Plan

## Goal

Deliver a signed and notarized QuickCorner application for macOS Intel 64-bit
and ARM64 while retaining the existing Windows 64-bit behavior.

The first macOS release targets direct Developer ID distribution. Mac App Store
distribution is not an initial goal because sandboxing may conflict with
launching arbitrary user-selected applications and files.

## Decision Principles

- Prefer the target architecture and clean ownership over compatibility with
  legacy internal APIs or implementation details.
- Make breaking internal changes when necessary and migrate all callers in the
  same phase. Do not carry obsolete code through compatibility wrappers.
- Preserve configuration data with explicit schema migrations.
- Preserve verified Windows user-facing behavior through builds and smoke
  tests, without requiring the Windows implementation structure to remain.
- Remove superseded paths after each migration phase so there is one supported
  implementation per desktop feature.

## Initial Feature Scope

| Windows behavior | macOS behavior |
| --- | --- |
| Notification-area icon | Menu-bar status item |
| Hide taskbar entry | Accessory activation policy |
| FMX timer corner detection | Shared FMX timer corner detection |
| ShellExecute launch | NSWorkspace or process service |
| Explorer reveal | Finder reveal |
| EXE icon extraction | Workspace file icon |
| Windows environment variables | Home and POSIX environment expansion |
| Run as administrator | Not included in the first release |

## Verified Bootstrap

As of 2026-07-20:

- Debug OSX64 compiles and links with Delphi compiler 36.0 and the configured
  macOS SDK.
- The Intel 64-bit executable starts on macOS, creates
  `~/.galeQuickCorner/config.json`, presents its FMX windows, remains stable
  during the smoke test, and exits cleanly through Command-Q.
- A native menu-bar status item presents the recursive FMX application menu,
  including current enabled and checked states, while the application runs
  with accessory activation policy. On the tested multi-display setup, the
  menu opens from the status item on the display whose menu bar was clicked.
- A non-blocking file lock prevents duplicate processes. A repeated launch
  exits cleanly and sends a CoreFoundation distributed activation notification
  to the running instance.
- Win64 Debug and Release builds pass after the desktop-integration migration.
- Native desktop dependencies are confined to focused utility units and
  reusable components; shared forms call ordinary cross-platform functions.

The Intel development build now implements target launch, Finder operations,
file icons, POSIX-style path expansion, and live Dock-aware display positioning.
The direct executable is not yet a signed and notarized distribution build, and
the complete runtime matrix still requires release smoke testing.

## Work Phases

### Phase 0: Baseline

- Keep QuickCorner naming consistent across source and platform metadata.
- Confirm clean Debug and Release Win64 builds.
- Record a Windows smoke-test result.
- Add macOS Intel and ARM64 targets without claiming runtime support.

### Phase 1: Desktop Integration

- Separate portable helpers from Windows native operations.
- Introduce focused utilities for launch, reveal, icon extraction, activation,
  and single-instance coordination.
- Keep conditional compilation inside desktop utilities and components.
- Preserve the current Windows behavior in the Windows implementation.

### Phase 2: Menu-Bar Integration

- Create and remove an `NSStatusItem` safely.
- Use the status-item button API for image, tooltip, target, and action.
- Recursively map FMX menu items and separators.
- Execute both direct `OnClick` handlers and action-backed items.
- Synchronize enabled, visible, checked, and radio states before display.
- Define a consistent click behavior for showing the main window and opening
  the menu.
- Implement explicit single-instance coordination.

`FMXTrayIcon.pas` v0.7 now owns the Windows notification-area icon and macOS
status item. It implements explicit visibility and cleanup, dynamic recursive
FMX menu mapping, click callbacks, hints, and icon updates. Single-instance
coordination remains separate in `DesktopUtils`.

### Phase 3: Targets and Files

- Launch `.app` bundles, documents, URLs, and executable files.
- Pass arguments where the selected launch mechanism supports them.
- Handle working directories for command-line targets.
- Reveal targets in Finder.
- Read application and file icons through AppKit.
- Support home-directory and POSIX environment expansion.
- Add a platform field or target variants to the configuration schema.

The desktop integration items above are implemented for OSX64. Platform-specific
configuration variants remain optional because existing Windows paths are kept
readable and invalid targets are reported instead of discarded.

Existing Windows paths and `.lnk` entries are not expected to run on macOS.
Shared captions, groups, remarks, and embedded icons should remain reusable.

### Phase 4: Window and Corner Behavior

- Verify transparent and always-on-top FMX forms.
- Verify activation from an accessory application.
- Test auto-hide and focus transitions.
- Test corner geometry on multiple displays.
- Test Retina scaling, negative display coordinates, Dock positions, and
  full-screen Spaces.

### Phase 5: Distribution

- Add macOS artwork and a stable bundle identifier.
- Build Intel 64-bit and ARM64 targets.
- Produce a Universal Binary if supported by the selected Delphi version.
- Configure Developer ID signing and Hardened Runtime.
- Notarize and staple the release artifact.
- Test first launch on a clean Mac user account.

## Acceptance Criteria

The first macOS release is complete when:

1. The application builds for both supported architectures.
2. Only one instance runs and a repeated launch reveals the existing window.
3. The menu-bar item and every menu command work.
4. Corner activation works across tested display layouts.
5. Applications, files, URLs, arguments, and working directories behave as
   documented.
6. Groups, shortcuts, icons, theme, and layout persist across restart.
7. Import and export preserve valid macOS configuration.
8. The application passes signing and notarization checks.
9. Windows Debug and Release smoke tests still pass.

## Estimate

A production-ready first port is expected to require roughly 10 to 16 person
days for a developer familiar with Delphi and macOS APIs. Secure privileged
execution and Mac App Store support are separate projects.
