# GymMane permanent Android APK signing

This repository signs ARM64 release APKs with one long-lived upload key. The private key is **not stored in Git** and must never be committed, attached to a PR, or uploaded as a workflow artifact.

## 1. Create the release keystore on your own computer

Install a Java 17+ JDK (the Android build workflow already uses Java 17). Open a terminal in a private folder, then run:

```bash
umask 077
PASSWORD="$(openssl rand -hex 32)"
printf '%s\n' "$PASSWORD" > gymmane-keystore-password.txt
chmod 600 gymmane-keystore-password.txt

keytool -genkeypair -v \
  -keystore gymmane-release.p12 \
  -storetype PKCS12 \
  -storepass "$PASSWORD" \
  -keypass "$PASSWORD" \
  -alias gymmane \
  -keyalg RSA -keysize 3072 -validity 10000 \
  -dname "CN=GymMane Release"

base64 < gymmane-release.p12 | tr -d '\r\n' > gymmane-keystore-base64.txt
chmod 600 gymmane-release.p12 gymmane-keystore-base64.txt
```

Keep `gymmane-release.p12` and `gymmane-keystore-password.txt` in two secure backups (for example, encrypted offline storage plus a password manager). The password file is only for your local convenience. Never lose both the key and its password.

If OpenSSL is unavailable, create a strong random password with a password manager and use it in place of `$(openssl rand -hex 32)`.

## 2. Add the two GitHub Actions repository secrets

In GitHub open **Settings → Secrets and variables → Actions → New repository secret** and add:

| Secret name | Value |
|---|---|
| `GYMMANE_KEYSTORE_BASE64` | Entire one-line contents of `gymmane-keystore-base64.txt` |
| `GYMMANE_KEYSTORE_PASSWORD` | Contents of `gymmane-keystore-password.txt` |

Do not add quotes or spaces around either value. Do not paste the values into chat, issues, commits, or pull requests. The key alias is fixed as `gymmane`; the keystore and key passwords are the same.

## 3. Build and verify

After both secrets are saved, run the workflow on `main` (Actions → Build Sovereign Command Center → Run workflow) or push a change to the workflow inputs. The workflow:

- refuses to build a `main` APK if either permanent-signing secret is missing;
- checks that the PKCS#12 keystore opens and contains alias `gymmane`;
- signs the APK with that same key on every `main` build;
- verifies the APK signature and includes `signature.txt`, `signing-mode.txt`, and `SHA256SUMS.txt` in the QA artifact;
- continues to permit clearly marked ephemeral signing on feature branches for preview CI only.

Compare the SHA-256 certificate digest in `signature.txt` between releases. It must remain identical. A successful build on `main` must report `persistent` in `signing-mode.txt`.

## Important migration warning

Earlier Sovereign preview APKs were signed with ephemeral keys. Android will reject an in-place update when the signing certificate differs. Before installing the first permanently signed APK, export/back up the app's local data using the app's available export method. You may need to uninstall the old preview and install the new APK; uninstalling can delete app-private data. Do not uninstall until you have verified your backup.

Losing the permanent private key or its password can prevent future APK updates under the same application ID. Keep at least two secure backups. Do not regenerate the key for subsequent releases.
