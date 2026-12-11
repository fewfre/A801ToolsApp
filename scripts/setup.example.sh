# Machine-specific settings for scripts/package.sh
# Copy this file to scripts/setup.local.sh (gitignored) and fill it in.
# Use forward slashes. On Windows write paths as C:/... (not /c/...).

# AIR SDK folder (the one containing bin/adt)
FLEX_SDK="C:/path/to/AIRSDK"

# Signing certificate (.p12)
CERT_FILE="C:/path/to/your-cert.p12"

# Certificate password. Leave empty to have adt ask for it at each signing step (air and apk).
CERT_PASS=""

# Mac only: code-signing identity in your keychain, used by the dmg target (skipped by default if empty).
# A name is matched as a substring, so "Fewfre" also matches "Fewfre CA" and fails as ambiguous.
# The identity's SHA-1 hash is always unique - list them with: security find-identity -p codesigning
# (no -v: a self-made identity whose CA isn't trusted shows as invalid there, but still signs fine)
# Setup guide: https://www.simplified.guide/macos/keychain-cert-code-signing-create
MAC_SIGN_IDENTITY=""
