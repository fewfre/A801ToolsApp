# Mac dmg target for scripts/package.sh - sourced by it, not run on its own.
# Uses package.sh's helpers (fail, ERR trap) and config (AIR_PATH, AIR_NAME, BUNDLE_PATH,
# APP_SWF, SETUP_FILE, MAC_SIGN_IDENTITY).
#
# Signs the .app bundle and wraps it in a .dmg with a drag-to-Applications layout.
# Steps come from the old manual air/_MAC/package-app.sh.

DMG_BACKGROUND="scripts/mac/background.png"

# Check everything the dmg step needs up front, so it doesn't fail after the other targets are built.
# $1: 1 if the bundle target is also being built in this run
dmg_check() {
	local building_bundle="$1"

	# Homebrew tools (create-dmg) aren't on PATH when run from an IDE task or other non-login shell
	local brew_bin
	for brew_bin in /opt/homebrew/bin /usr/local/bin; do
		if [ -d "$brew_bin" ]; then PATH="$PATH:$brew_bin"; fi
	done

	[ -n "$MAC_SIGN_IDENTITY" ] || fail "MAC_SIGN_IDENTITY is not set in $SETUP_FILE (needed for the dmg target)"
	command -v codesign >/dev/null || fail "codesign not found - install the Xcode command line tools: xcode-select --install"
	dmg_check_identity
	command -v create-dmg >/dev/null || fail "create-dmg not found - install it with: brew install create-dmg"
	[ -f "$DMG_BACKGROUND" ] || fail "DMG background not found: $DMG_BACKGROUND"

	# A dmg on its own reuses the existing bundle, so make sure it isn't older than the swf
	if [ "$building_bundle" = "0" ]; then
		[ -d "$BUNDLE_PATH" ] || fail "$BUNDLE_PATH not found - run: scripts/package.sh package air bundle dmg"
		[ ! "$APP_SWF" -nt "$BUNDLE_PATH" ] || fail "$BUNDLE_PATH is older than $APP_SWF - run: scripts/package.sh package air bundle dmg"
	fi
}

# Make sure MAC_SIGN_IDENTITY picks exactly the identity meant, the way codesign will read it:
# codesign matches a name as a substring, so "Fewfre" would also hit "Fewfre CA".
dmg_check_identity() {
	# No -v: a self-made identity whose CA isn't trusted is listed as invalid but still signs fine.
	local identities result count exact
	identities="$(security find-identity -p codesigning 2>/dev/null || true)"
	# Only the first ("Matching identities") section; the "Valid identities only" one repeats entries.
	# Lines look like:  1) 0123ABCD...  "Name" (optional status)
	result="$(awk -v id="$MAC_SIGN_IDENTITY" '
		/Valid identities only/ { exit }
		/^[[:space:]]*[0-9]+\)/ {
			hash = $2
			name = $0; sub(/^[^"]*"/, "", name); sub(/".*$/, "", name)
			is_hash = (toupper(hash) == toupper(id))
			if (is_hash || index(name, id) > 0) {
				count++
				if (is_hash || name == id) exact++
			}
		}
		END { print count + 0, exact + 0 }
	' <<< "$identities")"
	count="${result% *}"
	exact="${result#* }"

	local list_hint="list them with: security find-identity -p codesigning"
	[ "$count" -gt 0 ] || fail "Signing identity \"$MAC_SIGN_IDENTITY\" not found in the keychain - $list_hint"
	[ "$count" -eq 1 ] || fail "Signing identity \"$MAC_SIGN_IDENTITY\" matches $count identities - set MAC_SIGN_IDENTITY to the SHA-1 hash instead ($list_hint)"
	[ "$exact" -eq 1 ] || fail "Signing identity \"$MAC_SIGN_IDENTITY\" only partly matches another identity's name - use its full name or SHA-1 hash ($list_hint)"
}

dmg_build() {
	local dmg_file="$AIR_PATH/$AIR_NAME.dmg"
	local stage_dir="$AIR_PATH/dmg-stage"

	echo
	echo "Signing $BUNDLE_PATH as \"$MAC_SIGN_IDENTITY\"..."
	codesign --deep --force --verify --verbose --sign "$MAC_SIGN_IDENTITY" "$BUNDLE_PATH"

	echo
	echo "Creating $dmg_file..."
	# An already-mounted volume with the same name (the last dmg left open in Finder, or a failed
	# run's working image) makes the new one mount as "A801Tools 1" and get the wrong layout
	hdiutil detach "/Volumes/$AIR_NAME" -force >/dev/null 2>&1 || true
	# create-dmg won't overwrite an existing dmg, and a failed run leaves its rw.*.dmg working copy
	rm -f "$dmg_file" "$AIR_PATH"/rw.*"$AIR_NAME".dmg
	# create-dmg copies the *contents* of its source folder, so give it a folder holding the .app
	rm -rf "${stage_dir:?}"
	# ditto keeps the signed bundle's symlinks and metadata intact
	ditto "$BUNDLE_PATH" "$stage_dir/$AIR_NAME.app"
	create-dmg \
		--volname "$AIR_NAME" \
		--background "$DMG_BACKGROUND" \
		--window-pos 200 120 \
		--window-size 500 360 \
		--icon-size 80 \
		--icon "$AIR_NAME.app" 125 175 \
		--hide-extension "$AIR_NAME.app" \
		--app-drop-link 375 175 \
		"$dmg_file" \
		"$stage_dir"
	rm -rf "${stage_dir:?}"
}
