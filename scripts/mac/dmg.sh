# Mac dmg target for scripts/package.sh - sourced by it, not run on its own.
# Uses package.sh's helpers (fail, ERR trap) and config (AIR_PATH, AIR_NAME, BUNDLE_PATH,
# APP_SWF, SETUP_FILE, MAC_SIGN_IDENTITY).
#
# Signs the .app bundle and wraps it in a .dmg with a drag-to-Applications layout.
# Steps come from the old manual air/_MAC/package-app.sh.

DMG_BACKGROUND="scripts/mac/background.png"

# Quick checks before anything is built.
# $1: 1 if the bundle target is also being built in this run
dmg_check() {
	local building_bundle="$1"

	[ -n "$MAC_SIGN_IDENTITY" ] || fail "MAC_SIGN_IDENTITY is not set in $SETUP_FILE (needed for the dmg target)"
	command -v create-dmg >/dev/null || fail "create-dmg not found - install it with: brew install create-dmg"
	[ -f "$DMG_BACKGROUND" ] || fail "DMG background not found: $DMG_BACKGROUND"

	# A dmg on its own reuses the existing bundle, so make sure it isn't older than the swf
	if [ "$building_bundle" = "0" ]; then
		[ -d "$BUNDLE_PATH" ] || fail "$BUNDLE_PATH not found - run: scripts/package.sh package air bundle dmg"
		[ ! "$APP_SWF" -nt "$BUNDLE_PATH" ] || fail "$BUNDLE_PATH is older than $APP_SWF - run: scripts/package.sh package air bundle dmg"
	fi
}

dmg_build() {
	local dmg_file="$AIR_PATH/$AIR_NAME.dmg"
	local stage_dir="$AIR_PATH/dmg-stage"

	echo
	echo "Signing $BUNDLE_PATH as \"$MAC_SIGN_IDENTITY\"..."
	codesign --deep --force --verify --verbose --sign "$MAC_SIGN_IDENTITY" "$BUNDLE_PATH"

	echo
	echo "Creating $dmg_file..."
	# create-dmg won't overwrite an existing dmg
	rm -f "$dmg_file"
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
