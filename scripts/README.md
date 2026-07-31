# Build Scripts

Run commands on Windows with RAD Studio installed:

```cmd
build.cmd
build.cmd Debug Win64
build.cmd Release Win64 Rebuild
scripts\run-checks.cmd
scripts\run-checks.cmd all
```

`build.cmd` locates the latest RAD Studio installation through the Embarcadero
registry keys. Set `BDS_ROOT` before running it to select a specific installation.
Its arguments are configuration, platform, and MSBuild target; defaults are
`Release`, `Win64`, and `Build`.

`scripts\run-checks.cmd` always verifies that every repository `.pas` file is
registered in both `QuickCorner.dpr` and `QuickCorner.dproj`. Pass `build`,
`debug`, or `all` to add the corresponding Win64 builds.

From macOS, use a Windows host over SSH:

```bash
cp ssh-cmd.local.example ssh-cmd.local
./ssh-cmd 'build.cmd' Debug Win64
./ssh-cmd 'build.cmd' Debug OSX64
./ssh-cmd 'scripts\run-checks.cmd' all
```

Set `SSH_TARGET`, optional `SSH_OPTS`, and `WIN_PROJECT_DIR` in
`ssh-cmd.local`. Environment variables with the same names override that file.

For a local Parallels Desktop VM:

```bash
./pd-cmd 'build.cmd' Release Win64
./pd-cmd 'scripts\run-checks.cmd' all
```

`pd-cmd` requires `WIN_PROJECT_DIR` and also accepts `PRLCTL` and `VM_NAME`
environment variables. The default VM name is `Win10`.

macOS targets require PAServer and a matching SDK. The OSX64 bootstrap is
buildable with `build.cmd`, but remains opt-in because most Windows build hosts
do not have those remote-toolchain prerequisites. `run-checks.cmd all` continues
to mean the portable unit check plus Win64 Release and Debug builds.
