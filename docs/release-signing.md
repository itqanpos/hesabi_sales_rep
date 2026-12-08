# Release signing

The Android app is signed with one release key. Android treats a build signed
with a different key as a different app: it refuses to install it over the old
one ("App not installed") and it cannot be published to Play. Until this
change every build was signed with a throwaway debug key that the CI runner
generated fresh each time, so no build could update the one before it.

## Where the key lives

The keystore is **not** in this repository and must never be committed. It is
stored as base64 in the repository secrets and decoded into the runner's temp
directory on every build:

| Secret | What it holds |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | the `.jks` keystore, base64 (single line, no wrapping) |
| `ANDROID_STORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_PASSWORD` | the password of the `hesabi-rep` key inside it |

The key alias is `hesabi-rep` and it is hardcoded in the build step: the
keystore must contain a key with exactly that alias. Everything else comes
from the keystore itself: the store type is read from the file, so a JKS or a
PKCS12 keystore both work, and the certificate subject can be anything.

What the build does check is that the APK is **not** signed with the Android
debug key, and it prints the signer's subject and SHA-256 fingerprint on every
run so two builds can be compared by eye.

## Losing the key

If the keystore is lost, every installed copy of the app can never be updated
again: a new key means a new app identity, so each rep has to uninstall
(which also throws away anything still waiting in the offline queue) and
install again from scratch. Play Store uploads would start over as a new app.
Keep an offline copy of the keystore and both passwords somewhere you control
before you hand the APK to anyone.

## Rebuilding the signing setup

1. Generate a keystore (only if the current one is truly gone, see above):

   ```bash
   keytool -genkeypair -keystore hesabi-rep-release.jks \
     -alias hesabi-rep -keyalg RSA -keysize 2048 -validity 10000 \
     -storepass "$STORE_PASS" -keypass "$KEY_PASS" \
     -dname "CN=Hesabi Sales Rep, OU=Mobile, O=Itqanpos, L=Cairo, ST=Cairo, C=EG"
   base64 -w0 hesabi-rep-release.jks > keystore.b64
   ```

2. Put the contents of `keystore.b64` in `ANDROID_KEYSTORE_BASE64`, and the two
   passwords in `ANDROID_STORE_PASSWORD` and `ANDROID_KEY_PASSWORD`
   (Settings → Secrets and variables → Actions).

3. Push to `main` (or run the workflow manually). The build fails loudly if
   the secret is missing, and the verification step fails the run if the APK
   comes out signed with the Android debug key.
