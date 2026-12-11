#!/usr/bin/env bash
# Build / package script for Windows (Git Bash) and Mac.
#
# Usage:
#   scripts/package.sh [package] [air] [bundle] [apk]   Package (default: all three targets)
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

_pauseIfNeeded() {
	if [ "${PAUSE_ON_EXIT:-0}" = "1" ]; then
		read -r -p "Press enter to close..." _ || true
	fi
}

_fail() {
	echo >&2
	echo "ERROR: $*" >&2
	echo >&2
	_pauseIfNeeded
	exit 1
}

# Any command that fails (including adt) stops the script here
trap 'echo >&2; echo "FAILED (line $LINENO)." >&2; _pauseIfNeeded' ERR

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

########################################
# Machine config (scripts/setup.local.sh)
########################################

SETUP_FILE="scripts/setup.local.sh"
[ -f "$SETUP_FILE" ] || _fail "Missing $SETUP_FILE - copy scripts/setup.example.sh to $SETUP_FILE and fill it in."

FLEX_SDK=""
CERT_FILE=""
CERT_PASS=""
# shellcheck source=setup.example.sh
. "$SETUP_FILE"

# Use FlashDevelop's SDK path if run from FD
if [ -n "${FD_CUR_SDK:-}" ] && [ -d "$FD_CUR_SDK" ]; then
	FLEX_SDK="$FD_CUR_SDK"
fi

[ -n "$FLEX_SDK" ] || _fail "FLEX_SDK is not set in $SETUP_FILE"
[ -d "$FLEX_SDK/bin" ] || _fail "Incorrect SDK path in $SETUP_FILE - looking for: $FLEX_SDK/bin"

case "$(uname -s)" in
	MINGW*|MSYS*|CYGWIN*) IS_WINDOWS=1 ;;
	*) IS_WINDOWS=0 ;;
esac

if [ "$IS_WINDOWS" = "1" ]; then
	ADT="$FLEX_SDK/bin/adt.bat"
	ADL="$FLEX_SDK/bin/adl.exe"
else
	ADT="$FLEX_SDK/bin/adt"
	ADL="$FLEX_SDK/bin/adl"
fi
[ -f "$ADT" ] || _fail "adt not found at: $ADT"
if [ "$IS_WINDOWS" = "0" ]; then
	# SDK zips extracted on Mac often lose the executable bit
	[ -x "$ADT" ] || chmod +x "$ADT"
	if [ -f "$ADL" ] && [ ! -x "$ADL" ]; then chmod +x "$ADL"; fi
fi

# Ask for the password once, if it isn't stored in the setup file
_requirePass() {
	if [ -z "$CERT_PASS" ]; then
		read -r -s -p "Certificate password: " CERT_PASS || true
		echo
		[ -n "$CERT_PASS" ] || _fail "No certificate password given"
	fi
}

########################################
# Commands
########################################

_checkAppIds() {
	local tIdMain tIdApk
	# `|| true` so a missing id reaches the checks below instead of tripping pipefail
	tIdMain="$(grep -o '<id>[^<]*</id>' "$APP_XML" | head -n 1 || true)"
	tIdApk="$(grep -o '<id>[^<]*</id>' "$APP_XML_FOR_APK" | head -n 1 || true)"
	[ -n "$tIdMain" ] || _fail "No <id> found in $APP_XML"
	[ "$tIdMain" = "$tIdApk" ] || _fail "App id in $APP_XML ($tIdMain) doesn't match $APP_XML_FOR_APK ($tIdApk)"
}

_package() {
	local tDoAir=0 tDoBundle=0 tDoApk=0 tTarget
	if [ "$#" -eq 0 ]; then
		tDoAir=1; tDoBundle=1; tDoApk=1
	fi
	for tTarget in "$@"; do
		case "$tTarget" in
			air) tDoAir=1 ;;
			bundle) tDoBundle=1 ;;
			apk) tDoApk=1 ;;
			*) _fail "Unknown package target: $tTarget (expected air, bundle or apk)" ;;
		esac
	done

	local tAirFile="$AIR_PATH/$AIR_NAME.air"
	[ -f "$APP_SWF" ] || _fail "$APP_SWF not found - compile the project first"
	_checkAppIds

	# Bundling on its own reuses the existing .air, so make sure it isn't older than the swf
	if [ "$tDoBundle" = "1" ] && [ "$tDoAir" = "0" ]; then
		[ -f "$tAirFile" ] || _fail "$tAirFile not found - run: scripts/package.sh package air bundle"
		[ ! "$APP_SWF" -nt "$tAirFile" ] || _fail "$tAirFile is older than $APP_SWF - run: scripts/package.sh package air bundle"
	fi

	# Only air and apk are signed; bundle just wraps the already-signed .air
	local tSigning=()
	if [ "$tDoAir" = "1" ] || [ "$tDoApk" = "1" ]; then
		[ -f "$CERT_FILE" ] || _fail "Certificate not found: $CERT_FILE - create one with: scripts/package.sh cert"
		tSigning=(-storetype pkcs12 -keystore "$CERT_FILE")
		# With no stored password, adt asks for it itself, so it never shows up in the process list
		if [ -n "$CERT_PASS" ]; then tSigning+=(-storepass "$CERT_PASS"); fi
	fi
	mkdir -p "$AIR_PATH"

	if [ "$tDoAir" = "1" ]; then
		echo
		echo "Packaging $tAirFile using certificate $CERT_FILE..."
		"$ADT" -package -tsa none "${tSigning[@]}" "$tAirFile" "$APP_XML" -C "$APP_DIR" .
	fi

	if [ "$tDoBundle" = "1" ]; then
		# Native bundle for the current OS - https://help.adobe.com/en_US/air/build/WS789ea67d3e73a8b22388411123785d839c-8000.html
		echo
		echo "Packaging bundle $AIR_PATH/$AIR_NAME..."
		# Clear the previous bundle (build output) so adt doesn't fail on an existing folder
		rm -rf "${AIR_PATH:?}/${AIR_NAME:?}"
		"$ADT" -package -target bundle "$AIR_PATH/$AIR_NAME" "$tAirFile"
	fi

	if [ "$tDoApk" = "1" ]; then
		# The apk descriptor needs an explicit bin/ in front of the swf path
		echo
		echo "Packaging $AIR_PATH/$AIR_NAME.apk..."
		"$ADT" -package -target apk "${tSigning[@]}" "$AIR_PATH/$AIR_NAME.apk" "$APP_XML_FOR_APK" "$APP_SWF" meta
	fi

	echo
	echo "Done."
}

_run() {
	[ -f "$ADL" ] || _fail "adl not found at: $ADL"
	echo
	echo "Starting AIR Debug Launcher..."
	"$ADL" "$APP_XML" "$APP_DIR"
}

_createCert() {
	[ -n "$CERT_FILE" ] || _fail "CERT_FILE is not set in $SETUP_FILE"
	# Never overwrite the publishing cert - apps signed with it couldn't be updated anymore
	[ ! -e "$CERT_FILE" ] || _fail "$CERT_FILE already exists - delete or move it yourself if you really want a new one"
	_requirePass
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

tCommand="${1:-package}"
if [ "$#" -gt 0 ]; then shift; fi

case "$tCommand" in
	package) _package "$@" ;;
	# No pause after a normal run - failures still pause through the ERR trap / _fail
	run) _run; exit 0 ;;
	cert) _createCert ;;
	*) _fail "Unknown command: $tCommand (expected package, run or cert)" ;;
esac

_pauseIfNeeded
