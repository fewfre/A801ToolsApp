# Fewfre's A801 Tools
Very simplified AIR app that loads in an external `tools.swf` from a [seperate project](https://github.com/fewfre/A801ToolsLauncher). This allows this app to (in theory) never need updating, as any updates would be done in the external swf.

## Building
1. Compile `bin/Fewfre's A801 Tools.swf` (VS Code AS3 extension / FlashDevelop).
2. Copy `scripts/setup.example.sh` to `scripts/setup.local.sh` (gitignored) and fill in your SDK path and certificate.
3. Package with `scripts/package.sh` (on Windows, `build.bat` runs it through Git Bash):
	- `scripts/package.sh` - build `.air`, native bundle and `.apk` into `air/`
	- `scripts/package.sh package air apk` - only the listed targets
	- `scripts/package.sh run` - run the app with the AIR Debug Launcher
	- `scripts/package.sh cert` - create a new self-signed certificate (only needed once)

The native bundle is always for the OS you package on, so Mac builds have to be packaged on a Mac.