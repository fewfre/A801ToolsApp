# Fewfre's A801 Tools
Very simplified AIR app that loads in an external `tools.swf` from a [seperate project](https://github.com/fewfre/A801ToolsLauncher). This allows this app to (in theory) never need updating, as any updates would be done in the external swf.

## Building
1. Compile `bin/Fewfre's A801 Tools.swf` (VS Code AS3 extension / FlashDevelop).
2. Copy `scripts/setup.example.sh` to `scripts/setup.local.sh` (gitignored) and fill in your SDK path and certificate.
3. Package with `scripts/package.sh` (on Windows, `build.bat` runs it through Git Bash):
	- `scripts/package.sh` - build `.air`, native bundle, `.dmg` (Mac only, once `MAC_SIGN_IDENTITY` is set) and `.apk` into `air/`
	- `scripts/package.sh package air apk` - only the listed targets (`air`, `bundle`, `dmg`, `apk`)
	- `scripts/package.sh run` - run the app with the AIR Debug Launcher
	- `scripts/package.sh cert` - create a new self-signed certificate (only needed once)

The native bundle is always for the OS you package on, so Mac builds have to be packaged on a Mac.

### Mac dmg
The `dmg` target code-signs the `.app` and wraps it in a `.dmg` with a drag-to-Applications layout (background image in `scripts/mac/`, GIMP source alongside). It needs:
- `create-dmg` - `brew install create-dmg`
- `codesign` - Xcode command line tools (`xcode-select --install`)
- A code-signing identity in your keychain ([setup guide](https://www.simplified.guide/macos/keychain-cert-code-signing-create)), with its name or SHA-1 hash set as `MAC_SIGN_IDENTITY` in `scripts/setup.local.sh` (the hash avoids ambiguous names - see `scripts/setup.example.sh`)
- Permission for your terminal (or IDE) to control Finder, which `create-dmg` uses to lay out the window. macOS asks on the first run; if it was denied, allow it under System Settings › Privacy & Security › Automation. Where nobody can answer the prompt, `create-dmg --skip-jenkins` skips the layout step.