## V1.2 - 13 Dec 2026
- Packaging script rewritten to be a single script for all platforms (currently windows and mac) - tremendous amount of AI help with this
	- `build.bat` still exists on root for windows, but non-windows users should run `scripts/package.sh` directly
	- Mac now has a built-in feature for creating the `.dmg` instead of it being manual
	- updated to AIR SDK 51.5.1
	- the `.air` package now needs AIR runtime 51.5 or newer (the native bundles and `.apk` include their own runtime)
	- the `.apk` is now 64-bit only, so phones running a 32-bit Android can't install it
- swf building step is now done through VSCode instead of FlashDevelop
- swf now keeps trying to reload continuously, instead of stopping after 11 tries
- swf is now cached as a local file when it successfully loads, so it can be used when having connection issues, or when an actual load error happens, and a button pops up offering to use the cached version
	- only the launcher is cached - tools are still downloaded from the server when opened, so they won't load while fully offline
- A download that stops responding now fails and gets retried instead of hanging
- Removed the "forced load" attempt
- Error messages wrap and are centered instead of running off the screen, and include the HTTP status when there is one

## V1.1 - 3 May 2025
- Added some error handling / messages
- Added some files to explain how to fix a common bug

## V1.0 - 31 December 2020
- Basic launcher