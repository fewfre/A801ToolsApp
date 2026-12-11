#!/usr/bin/env bash
# Build / package script for Windows (Git Bash) and Mac.
#
# Usage:
#   scripts/package.sh [package] [air] [bundle] [apk] [dmg]
#                                                       Package (default: air, bundle and apk, plus dmg
#                                                       on a Mac once MAC_SIGN_IDENTITY is set)
#   scripts/package.sh run                              Run the app with the AIR Debug Launcher
#   scripts/package.sh cert                             Create a new self-signed certificate
#
# Machine-specific values (SDK path, cert, password) live in scripts/setup.local.sh,
# which is gitignored. Copy scripts/setup.example.sh to create it.
#
# Set PAUSE_ON_EXIT=1 to wait for enter before closing (build.bat does this, so a
# double-clicked window stays open long enough to read errors).

# -E so the ERR trap below also fires inside functions
set -Eeuo pipefail

ROOT="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

########################################
# Helpers
########################################

pause_if_needed() {
	if [ "${PAUSE_ON_EXIT:-0}" = "1" ]; then
		read -r -p "Press enter to close..." _ || true
	fi
}

fail() {
	echo >&2
	echo "ERROR: $*" >&2
	echo >&2
	pause_if_needed
	exit 1
}

# Any command that fails (including adt) stops the script here
# (names the file too, since the dmg steps live in scripts/mac/dmg.sh)
trap 'echo >&2; echo "FAILED (${BASH_SOURCE[0]:-$0} line $LINENO)." >&2; pause_if_needed' ERR

########################################
# Project config (same on every machine)
########################################

CERT_NAME="Fewfre's A801 Tools"
APP_XML="application.xml"
APP_XML_FOR_APK="application-android-window-content.xml"
APP_DIR="bin"
APP_SWF="bin/Fewfre's A801 Tools.swf"
AIR_PATH="air"
AIR_NAME="A801Tools"

# Mac-only dmg target (dmg_check / dmg_build)
. scripts/mac/dmg.sh

########################################
# Machine config (scripts/setup.local.sh)
########################################

SETUP_FILE="scripts/setup.local.sh"
[ -f "$SETUP_FILE" ] || fail "Missing $SETUP_FILE - copy scripts/setup.example.sh to $SETUP_FILE and fill it in."

FLEX_SDK=""
CERT_FILE=""
CERT_PASS=""
MAC_SIGN_IDENTITY=""
# Strip \r so a copy saved with CRLF line endings still loads cleanly
# (eval rather than `source <(...)`, which doesn't work in the Mac's bash 3.2)
eval "$(tr -d '\r' < "$SETUP_FILE")"

# These feed `rm -rf` paths below, so make sure the setup file didn't blank them
[ -n "$AIR_PATH" ] && [ -n "$AIR_NAME" ] || fail "AIR_PATH and AIR_NAME must not be empty"

# Use FlashDevelop's SDK path if run from FD
if [ -n "${FD_CUR_SDK:-}" ] && [ -d "$FD_CUR_SDK" ]; then
	FLEX_SDK="$FD_CUR_SDK"
fi

[ -n "$FLEX_SDK" ] || fail "FLEX_SDK is not set in $SETUP_FILE"
[ -d "$FLEX_SDK/bin" ] || fail "Incorrect SDK path in $SETUP_FILE - looking for: $FLEX_SDK/bin"

IS_WINDOWS=0
IS_MAC=0
case "$(uname -s)" in
	MINGW*|MSYS*|CYGWIN*) IS_WINDOWS=1 ;;
	Darwin) IS_MAC=1 ;;
esac

if [ "$IS_WINDOWS" = "1" ]; then
	ADT="$FLEX_SDK/bin/adt.bat"
	ADL="$FLEX_SDK/bin/adl.exe"
else
	ADT="$FLEX_SDK/bin/adt"
	ADL="$FLEX_SDK/bin/adl"
fi

BUNDLE_PATH="$AIR_PATH/$AIR_NAME"
if [ "$IS_MAC" = "1" ]; then
	# adt makes a Mac .app bundle when the output name ends in .app
	BUNDLE_PATH="$AIR_PATH/$AIR_NAME.app"
fi
[ -f "$ADT" ] || fail "adt not found at: $ADT"
if [ "$IS_WINDOWS" = "0" ]; then
	# SDK zips extracted on Mac often lose the executable bit
	[ -x "$ADT" ] || chmod +x "$ADT"
	if [ -f "$ADL" ] && [ ! -x "$ADL" ]; then chmod +x "$ADL"; fi
fi

# Ask for the password once, if it isn't stored in the setup file
require_pass() {
	if [ -z "$CERT_PASS" ]; then
		read -r -s -p "Certificate password: " CERT_PASS || true
		echo
		[ -n "$CERT_PASS" ] || fail "No certificate password given"
	fi
}

########################################
# Commands
########################################

check_app_ids() {
	local main_id apk_id
	# `|| true` so a missing id reaches the checks below instead of tripping pipefail
	main_id="$(grep -o '<id>[^<]*</id>' "$APP_XML" | head -n 1 || true)"
	apk_id="$(grep -o '<id>[^<]*</id>' "$APP_XML_FOR_APK" | head -n 1 || true)"
	[ -n "$main_id" ] || fail "No <id> found in $APP_XML"
	[ "$main_id" = "$apk_id" ] || fail "App id in $APP_XML ($main_id) doesn't match $APP_XML_FOR_APK ($apk_id)"
}

package_targets() {
	local do_air=0 do_bundle=0 do_dmg=0 do_apk=0 target
	if [ "$#" -eq 0 ]; then
		do_air=1; do_bundle=1; do_apk=1
		# The dmg needs a signing identity, so only include it by default once one is set up
		if [ "$IS_MAC" = "1" ]; then
			if [ -n "$MAC_SIGN_IDENTITY" ]; then
				do_dmg=1
			else
				echo "Note: skipping the dmg target - set MAC_SIGN_IDENTITY in $SETUP_FILE to include it."
			fi
		fi
	fi
	for target in "$@"; do
		case "$target" in
			air) do_air=1 ;;
			bundle) do_bundle=1 ;;
			dmg) do_dmg=1 ;;
			apk) do_apk=1 ;;
			*) fail "Unknown package target: $target (expected air, bundle, dmg or apk)" ;;
		esac
	done

	local air_file="$AIR_PATH/$AIR_NAME.air"
	[ -f "$APP_SWF" ] || fail "$APP_SWF not found - compile the project first"
	check_app_ids

	# Bundling on its own reuses the existing .air, so make sure it isn't older than the swf
	if [ "$do_bundle" = "1" ] && [ "$do_air" = "0" ]; then
		[ -f "$air_file" ] || fail "$air_file not found - run: scripts/package.sh package air bundle"
		[ ! "$APP_SWF" -nt "$air_file" ] || fail "$air_file is older than $APP_SWF - run: scripts/package.sh package air bundle"
	fi

	# Check everything the dmg step needs up front, so it doesn't fail after the other targets are built
	if [ "$do_dmg" = "1" ]; then
		[ "$IS_MAC" = "1" ] || fail "The dmg target only works on a Mac"
		dmg_check "$do_bundle"
	fi

	# Only air and apk are signed; bundle just wraps the already-signed .air
	local signing_args=()
	if [ "$do_air" = "1" ] || [ "$do_apk" = "1" ]; then
		[ -f "$CERT_FILE" ] || fail "Certificate not found: $CERT_FILE - create one with: scripts/package.sh cert"
		signing_args=(-storetype pkcs12 -keystore "$CERT_FILE")
		# With no stored password, adt asks for it itself, so it never shows up in the process list
		if [ -n "$CERT_PASS" ]; then signing_args+=(-storepass "$CERT_PASS"); fi
	fi

	# Java (adt) can't read a password from Git Bash's own terminal (mintty), so run it through
	# winpty there when adt has to ask. build.bat runs in a normal console and doesn't need it.
	local adt_cmd=("$ADT")
	if [ -z "$CERT_PASS" ] && [ "$IS_WINDOWS" = "1" ] && [ "${TERM_PROGRAM:-}" = "mintty" ] && [ -t 0 ] && command -v winpty >/dev/null; then
		adt_cmd=(winpty "$ADT")
	fi
	mkdir -p "$AIR_PATH"

	if [ "$do_air" = "1" ]; then
		echo
		echo "Packaging $air_file using certificate $CERT_FILE..."
		"${adt_cmd[@]}" -package -tsa none "${signing_args[@]}" "$air_file" "$APP_XML" -C "$APP_DIR" .
	fi

	if [ "$do_bundle" = "1" ]; then
		# Native bundle for the current OS - https://help.adobe.com/en_US/air/build/WS789ea67d3e73a8b22388411123785d839c-8000.html
		echo
		echo "Packaging bundle $BUNDLE_PATH..."
		# Clear the previous bundle (build output) so adt doesn't fail on an existing folder
		rm -rf "${BUNDLE_PATH:?}"
		"$ADT" -package -target bundle "$BUNDLE_PATH" "$air_file"
	fi

	if [ "$do_apk" = "1" ]; then
		# The apk descriptor needs an explicit bin/ in front of the swf path
		echo
		echo "Packaging $AIR_PATH/$AIR_NAME.apk..."
		"${adt_cmd[@]}" -package -target apk "${signing_args[@]}" "$AIR_PATH/$AIR_NAME.apk" "$APP_XML_FOR_APK" "$APP_SWF" meta
	fi

	# Last, so a Mac-only signing problem can't stop the other targets from being built
	if [ "$do_dmg" = "1" ]; then
		dmg_build
	fi

	echo
	echo "Done."
}

run_app() {
	[ -f "$ADL" ] || fail "adl not found at: $ADL"
	echo
	echo "Starting AIR Debug Launcher..."
	"$ADL" "$APP_XML" "$APP_DIR"
}

create_cert() {
	[ -n "$CERT_FILE" ] || fail "CERT_FILE is not set in $SETUP_FILE"
	# Never overwrite the publishing cert - apps signed with it couldn't be updated anymore
	[ ! -e "$CERT_FILE" ] || fail "$CERT_FILE already exists - delete or move it yourself if you really want a new one"
	require_pass
	echo
	echo "Generating a self-signed certificate..."
	"$ADT" -certificate -cn "$CERT_NAME" 2048-RSA "$CERT_FILE" "$CERT_PASS"
	echo
	echo "Certificate created: $CERT_FILE"
	echo "You only need to generate this once. Wait a minute before using it to package."
}

########################################
# Main
########################################

cmd="${1:-package}"
if [ "$#" -gt 0 ]; then shift; fi

case "$cmd" in
	package) package_targets "$@" ;;
	# No pause after a normal run - failures still pause through the ERR trap / fail
	run) run_app; exit 0 ;;
	cert) create_cert ;;
	*) fail "Unknown command: $cmd (expected package, run or cert)" ;;
esac

pause_if_needed
