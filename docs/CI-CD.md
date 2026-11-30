# CI and TestFlight delivery

## Continuous integration

`.github/workflows/ios-ci.yml` runs on pushes and pull requests targeting `main`. It selects Xcode 26.0.1 on a macOS 15 GitHub-hosted runner, caches Swift Package Manager data, resolves dependencies, and runs the `Untitled6` scheme's unit and UI tests on an iOS Simulator. Code signing is disabled for this job, so pull requests do not need release credentials.

## TestFlight delivery

`.github/workflows/testflight.yml` archives and exports a manually signed IPA, then uploads it to TestFlight. It runs for tags named `v*` (for example, `v1.0.0`) or from **Actions → TestFlight Delivery → Run workflow**. A manual run asks for the marketing version; a tag supplies the version automatically. The build number is the GitHub Actions run number.

The workflow uses Xcode's built-in archive/export commands for signing and IPA generation, and a pinned Fastlane version (`pilot`) for the App Store Connect upload. Fastlane's `pilot` supports App Store Connect API-key authentication, avoiding Apple ID passwords and interactive login. A final always-run step deletes the temporary keychain, provisioning profile and generated key files.

### Required GitHub Actions secrets

Add these under **Settings → Secrets and variables → Actions → Repository secrets**:

| Name | Expected format | How to create it |
| --- | --- | --- |
| `APPLE_TEAM_ID` | Your 10-character Apple Developer Team ID | Find it in your Apple Developer account membership details. |
| `IOS_DISTRIBUTION_CERTIFICATE_BASE64` | One-line base64 text for an Apple Distribution `.p12` containing the certificate and private key | Export the Apple Distribution certificate as a password-protected `.p12` from Keychain Access, then encode it (on macOS: `base64 -i Distribution.p12 | tr -d '\n' | pbcopy`) and paste the clipboard value. |
| `IOS_DISTRIBUTION_CERTIFICATE_PASSWORD` | The password used when exporting that `.p12` | Set it during export in Keychain Access. |
| `IOS_PROVISIONING_PROFILE_BASE64` | One-line base64 text for an App Store distribution `.mobileprovision` | Create an App Store distribution profile for the app's bundle identifier in Apple Developer → Certificates, Identifiers & Profiles, download it, then encode it (on macOS: `base64 -i Rollmark_AppStore.mobileprovision | tr -d '\n' | pbcopy`). The profile must include the distribution certificate above. |
| `APP_STORE_CONNECT_KEY_ID` | The key ID shown for an App Store Connect API key | Create a team API key in App Store Connect → Users and Access → Integrations → App Store Connect API. Give it a role that can upload builds, such as App Manager. |
| `APP_STORE_CONNECT_ISSUER_ID` | The issuer UUID shown for the team API key | Copy it from the App Store Connect API keys page. |
| `APP_STORE_CONNECT_PRIVATE_KEY` | The complete multiline contents of the API key's `.p8` file, including its BEGIN/END lines | Download the `.p8` file once when creating the API key and paste its contents as the secret. Apple does not let you download it again. |

### Required GitHub Actions variable

Add `APP_BUNDLE_ID` under **Settings → Secrets and variables → Actions → Variables**. It must be the app's registered bundle identifier (for example, `com.example.Rollmark`), and it must match the App ID used by the provisioning profile. The project currently has the placeholder identifier `com.organizationName.Untitled6`; register the intended identifier with Apple before the first TestFlight upload. The app's `Info.plist` reads its identifier and version from Xcode build settings so the workflow can apply the configured bundle ID and release version.

### One-time setup

- An Apple Developer Program membership, an App Store Connect app record for `APP_BUNDLE_ID`, the distribution certificate, and the matching App Store provisioning profile are required for delivery.
- GitHub Actions must be enabled for the repository, and its account or organization must allow macOS-hosted runners. CI runs without the release secrets; only the delivery workflow needs the secrets and variable above.
- Create and retain the App Store Connect API key securely. The workflow uploads with that API key; it never uses an Apple ID password.
