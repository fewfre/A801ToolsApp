# Machine-specific settings for scripts/package.sh
# Copy this file to scripts/setup.local.sh (gitignored) and fill it in.
# Use forward slashes. On Windows write paths as C:/... (not /c/...).

# AIR SDK folder (the one containing bin/adt)
FLEX_SDK="C:/path/to/AIRSDK"

# Signing certificate (.p12)
CERT_FILE="C:/path/to/your-cert.p12"

# Certificate password. Leave empty to have adt ask for it at each signing step (air and apk).
CERT_PASS=""
