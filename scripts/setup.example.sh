# Machine-specific settings for scripts/package.sh
# Copy this file to scripts/setup.local.sh (gitignored) and fill it in.
# Use forward slashes. On Windows write paths as C:/... (not /c/...).

# AIR SDK folder (the one containing bin/adt)
FLEX_SDK="C:/path/to/AIRSDK"

# Signing certificate (.p12)
CERT_FILE="C:/path/to/your-cert.p12"

# Certificate password. Leave empty to be asked once each time you package.
# On Windows it can't start with / or contain ^ & | < > % or " (Git Bash / cmd.exe would change it).
CERT_PASS=""

# Mac only: code-signing identity for the dmg target (skipped by default if empty). Use "-" to sign
# without a certificate (ad-hoc), or a keychain identity's SHA-1 hash from
# `security find-identity -p codesigning` - a name like "Fewfre" also matches "Fewfre CA".
MAC_SIGN_IDENTITY=""
