#!/usr/bin/env bash
# Build / package script for Windows (Git Bash) and Mac.
#
# Usage:
#   scripts/package.sh [package [air] [bundle] [apk] [dmg]]
#                                                       Package (default: air, bundle and apk on Windows;
#                                                       air, bundle and dmg on a Mac, the dmg once
#                                                       MAC_SIGN_IDENTITY is set)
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
	exit 1
}

# Any command that fails (including adt) stops the script here. Shows the command as written in
# the script, so variables like the password aren't expanded. The line can point at the start of
# the function on macOS's bash 3.2, so the command is the more reliable part.
trap 'echo >&2; echo "FAILED (${BASH_SOURCE[0]##*/} line $LINENO): $BASH_COMMAND" >&2' ERR

# Pause on every failed exit, including errors that skip the ERR trap (like an unset variable),
# but not after Ctrl+C (exit status 130), which is already a deliberate stop
trap 'exit_status=$?; if [ "$exit_status" -ne 0 ] && [ "$exit_status" -ne 130 ]; then pause_if_needed; fi' EXIT

########################################
# Project config (same on every machine)
########################################

CERT_NAME="Fewfre's A801 Tools"
APP_XML="application.xml"
APP_DIR="bin"
APP_SWF="$APP_DIR/Fewfre's A801 Tools.swf"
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
else
	ADT="$FLEX_SDK/bin/adt"
fi

BUNDLE_PATH="$AIR_PATH/$AIR_NAME"
if [ "$IS_MAC" = "1" ]; then
	# adt makes a Mac .app bundle when the output name ends in .app
	BUNDLE_PATH="$AIR_PATH/$AIR_NAME.app"
fi
[ -f "$ADT" ] || fail "adt not found at: $ADT"

# Ask for the password once, if it isn't stored in the setup file
require_pass() {
	if [ -z "$CERT_PASS" ]; then
		read -r -s -p "Certificate password: " CERT_PASS || true
		echo
		[ -n "$CERT_PASS" ] || fail "No certificate password given"
	fi
	# On Windows adt.bat hands the password to cmd.exe, which changes or splits it at these characters
	# (e.g. "ab^cd" becomes "abcd", and "ab&cd" becomes "ab" and runs "cd" as a separate command),
	# and Git Bash rewrites one starting with / as a path ("/abc" becomes "C:/Program Files/Git/abc")
	if [ "$IS_WINDOWS" = "1" ] && { [[ "$CERT_PASS" == *[\^\&\|\<\>%\"]* ]] || [[ "$CERT_PASS" == /* ]]; }; then
		fail "On Windows the certificate password can't start with / or contain any of these characters: ^ & | < > % \""
	fi
}

########################################
# Commands
########################################

package_targets() {
	local do_air=0 do_bundle=0 do_dmg=0 do_apk=0 target
	if [ "$#" -eq 0 ]; then
		do_air=1; do_bundle=1; do_apk=1
		if [ "$IS_MAC" = "1" ]; then
			# The apk is built on Windows; ask for it by name to build it on a Mac
			do_apk=0
			# The dmg needs a signing identity, so only include it by default once one is set up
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

	# Everything in $APP_DIR except a copy of the descriptor: the VS Code AS3 extension writes one next to the swf
	# when it compiles, and it would otherwise be packed in as a stray file
	local app_files=() entry
	for entry in "$APP_DIR"/*; do
		entry="${entry##*/}"
		[ "$entry" = "${APP_XML##*/}" ] || app_files+=("$entry")
	done

	# Quick dmg checks before anything is built
	if [ "$do_dmg" = "1" ]; then
		[ "$IS_MAC" = "1" ] || fail "The dmg target only works on a Mac"
		dmg_check "$do_bundle"
	fi

	# Only the dmg skips this; it signs with the Mac identity instead
	local signing_args=()
	if [ "$do_air" = "1" ] || [ "$do_bundle" = "1" ] || [ "$do_apk" = "1" ]; then
		[ -f "$CERT_FILE" ] || fail "Certificate not found: $CERT_FILE - create one with: scripts/package.sh cert"
		require_pass
		signing_args=(-storetype pkcs12 -keystore "$CERT_FILE" -storepass "$CERT_PASS")
	fi
	mkdir -p "$AIR_PATH"

	if [ "$do_air" = "1" ]; then
		echo
		echo "Packaging $air_file using certificate $CERT_FILE..."
		"$ADT" -package -tsa none "${signing_args[@]}" "$air_file" "$APP_XML" -C "$APP_DIR" "${app_files[@]}"
	fi

	if [ "$do_bundle" = "1" ]; then
		# Native bundle for the current OS - https://help.adobe.com/en_US/air/build/WS789ea67d3e73a8b22388411123785d839c-8000.html
		echo
		echo "Packaging bundle $BUNDLE_PATH..."
		# Clear the previous bundle (build output) so adt doesn't fail on an existing folder
		rm -rf "${BUNDLE_PATH:?}"
		# Built from the app files rather than the .air: AIR SDK 51.5.1 crashes bundling an .air
		# on Windows (NullPointerException in WinBundlePackager)
		"$ADT" -package -tsa none "${signing_args[@]}" -target bundle "$BUNDLE_PATH" "$APP_XML" -C "$APP_DIR" "${app_files[@]}"
	fi

	if [ "$do_apk" = "1" ]; then
		# Only the swf and its icons: unlike the .air and bundle, bin/'s Windows readme files are left out.
		# 64-bit (armv8): without -arch adt builds 32-bit only, which newer 64-bit-only phones can't install
		# (adt can't put both in one apk: it refuses -arch all and comma lists for an apk)
		echo
		echo "Packaging $AIR_PATH/$AIR_NAME.apk..."
		"$ADT" -package -target apk -arch armv8 "${signing_args[@]}" "$AIR_PATH/$AIR_NAME.apk" "$APP_XML" -C "$APP_DIR" "${APP_SWF##*/}" meta
	fi

	# Last, so a Mac-only signing problem can't stop the other targets from being built
	if [ "$do_dmg" = "1" ]; then
		dmg_build
	fi

	echo
	echo "Done."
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
	cert) create_cert ;;
	*) fail "Unknown command: $cmd (expected package or cert)" ;;
esac

pause_if_needed
