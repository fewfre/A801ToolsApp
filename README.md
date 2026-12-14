# Fewfre's A801 Tools
Very simplified AIR app that loads in an external `tools.swf` from a [seperate project](https://github.com/fewfre/A801ToolsLauncher). This allows this app to (in theory) never need updating, as any updates would be done in the external swf.

## Building
1. Compile `bin/Fewfre's A801 Tools.swf` with the VS Code AS3 extension (`asconfig.json`), using the same AIR SDK as `FLEX_SDK` in step 2 (51.5 or newer, to match `application.xml`). Pick it with "ActionScript: Select Workspace SDK", which saves it to `.vscode/settings.json` (gitignored):
	- `Ctrl+Shift+B` - debug build
	- `F5` - debug build, then run it in the AIR Debug Launcher with breakpoints and `trace` output in the Debug Console ("Build and Debug AIR App"; there's also an "Android simulation" config that runs it at phone size). Only this wrapper is debuggable - `tools.swf` is still loaded from the server.
2. Copy `scripts/setup.example.sh` to `scripts/setup.local.sh` (gitignored) and fill in your SDK path and certificate.
3. Package with `scripts/package.sh` (on Windows, `build.bat` runs it through Git Bash), or the VS Code "Package" task (Tasks: Run Task), which does a release build first. Running the script directly packages whatever is in `bin/`, so do a release build first ("ActionScript: compile release") rather than shipping a debug one:
	- `scripts/package.sh` - build `.air`, native bundle and `.apk` into `air/` (on a Mac: `.air`, native bundle and `.dmg`, though the `.dmg` only happens once `MAC_SIGN_IDENTITY` is set)
	- `scripts/package.sh package air apk` - only the listed targets (`air`, `bundle`, `dmg`, `apk`)
	- `scripts/package.sh cert` - create a new self-signed certificate (only needed once)

The native bundle is always for the OS you package on, so Mac builds have to be packaged on a Mac.

### Mac dmg
The `dmg` target code-signs the `.app` and wraps it in a `.dmg` with a drag-to-Applications layout (background image in `scripts/mac/`, GIMP source alongside). It needs:
- `create-dmg` - `brew install create-dmg`
- `MAC_SIGN_IDENTITY` set in `scripts/setup.local.sh`: either `-` to sign without a certificate (ad-hoc), or the SHA-1 hash of a code-signing identity in your keychain ([setup guide](https://www.simplified.guide/macos/keychain-cert-code-signing-create)). Without a paid Apple developer account, neither gets past Gatekeeper, so people still open the app the first time with right-click › Open
- Permission to control Finder (macOS asks on the first run; otherwise see System Settings › Privacy & Security › Automation)