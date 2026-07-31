# Repository Guide

## Scope

QuickCorner is a Delphi FireMonkey desktop launcher. Windows 64-bit is the
current working baseline. macOS support is planned and must be introduced
without regressing the Windows behavior.

## Build Commands

On Windows, use the repository build script. It locates RAD Studio through the
Embarcadero registry keys and calls `rsvars.bat` before MSBuild:

```bat
build.cmd Debug Win64
build.cmd Release Win64
scripts\run-checks.cmd all
```

From macOS, use `ssh-cmd` for a Windows build host or `pd-cmd` for a local
Parallels VM. Local connection settings belong in the ignored
`ssh-cmd.local` file. See `scripts/README.md` for details.

macOS builds require a configured Mac, PAServer, and the matching macOS SDK.
Do not claim a macOS target works until it has been compiled and smoke tested on
the target architecture.

## Architecture Rules

- Architecture clarity, maintainability, and code quality take priority over
  preserving legacy internal APIs, class shapes, global access patterns, or
  implementation details.
- Breaking internal changes are acceptable when all call sites are migrated.
  Do not add compatibility wrappers solely to keep obsolete code paths alive.
- Compatibility obligations apply to user data and verified user-facing
  Windows behavior. Preserve those through explicit migrations and regression
  checks, not by retaining poor internal structure.
- Keep forms and business data independent of native platform APIs.
- Keep small desktop integrations in focused utility units or components with
  explicit `MSWINDOWS` and `MACOS` implementations.
- Do not introduce platform interfaces, factories, adapters, or capability
  registries unless runtime polymorphism is genuinely required.
- Keep `Winapi`, `Vcl`, `Macapi`, and native FMX dependencies out of forms and
  business-data units.
- Preserve Windows behavior while adding macOS behavior.
- Keep the JSON configuration readable across versions. Introduce migrations
  for schema changes instead of silently discarding old data.
- Avoid process-wide work in unit initialization. Lifecycle and single-instance
  behavior should be explicit.

## Editing Conventions

- Preserve the existing Pascal formatting in files being changed.
- Preserve CRLF line endings for Delphi source and form files.
- Use UTF-8 for new documentation.
- Do not mass-format `.pas`, `.fmx`, or `.dproj` files.
- Keep generated build output and IDE-local files out of Git.
- Add comments only where platform behavior or ownership is not obvious.

## Shared Components

- If a separate shared-utilities working copy is available locally, check it
  before creating or replacing a reusable Delphi component.
- Copy shared components into the repository; do not reference the external
  working copy from project files.
- Fix component defects at their source, increment or add the component version,
  verify the project copy, and synchronize the final file back to the shared
  utilities working copy.
- Keep project-specific policy and business behavior outside shared components.

## Verification

There is no automated test suite yet. For a normal Windows change, verify:

1. Debug and Release Win64 builds complete.
2. The first launch creates and loads `config.json`.
3. A second launch activates or notifies the existing instance.
4. The tray icon opens the main window and its menu commands work.
5. Corner activation shows the launcher on the expected display.
6. Auto-hide works after focus is lost.
7. Groups can be added, edited, reordered, and deleted; shortcuts can also be
   copied.
8. Applications launch with arguments and working directories.
9. Configuration import and export round-trip successfully.
10. Window size and theme survive restart.

For platform work, test at least one multi-display setup and one high-DPI or
Retina display.

## Known Technical Debt

- Native Windows operations are mixed into `utils/common.pas`.
- macOS signing, notarization, and ARM64 deployment remain incomplete.
- Global application state and initialization side effects complicate startup.
- `fmGroupEdit.pas` uses a different legacy text encoding.
- No automated tests currently cover configuration or desktop integration.
