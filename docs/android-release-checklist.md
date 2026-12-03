# Android Release Checklist

## Inspected configuration

| Item | Repository / local verification |
|---|---|
| Application ID / namespace | `com.aquaqueue.app` |
| App label | `AquaQueue` |
| Flutter version | `1.0.0+1` (`versionName` 1.0.0, `versionCode` 1) |
| Minimum SDK | 24 in the local merged build |
| Target SDK | 36 in the local merged build |
| Compile SDK | Flutter Gradle plugin default; 36 in the inspected build environment |
| NDK | Flutter Gradle plugin default; local environment used 28.2.13676358 |
| Java/Kotlin bytecode | 17 |
| Android Gradle Plugin / Kotlin / Gradle | 9.1.0 / 2.4.0 / 9.3.1 |
| Main app permissions | INTERNET, ACCESS_COARSE_LOCATION, ACCESS_FINE_LOCATION |
| Plugin-contributed permission | CAMERA, contributed by `mobile_scanner`; present in the merged debug manifest |
| Firebase initialization | Normal Android startup uses generated Firebase configuration; emulator behavior is debug-only |
| Release signing | `release` explicitly uses Gradle's `debug` signing config; no production signing setup is present |

SDK and toolchain values above describe this repository/environment inspection,
not universal values for every Flutter/Android installation. Re-check the
merged manifest and build output using the release toolchain selected by the
project owner. The debug manifest additionally enables cleartext traffic and
removes the Firebase auto-init provider for emulator testing; this is
debug-specific and is not the main manifest policy.

## Release blocker and required owner action

**Do not use the current release variant for distribution.** Its signing
configuration uses the debug key, which is not an owner-controlled production
signing identity. No release AAB was built for handover.

Before attempting a release:

1. The project owner must provide or create the approved production signing
   identity and decide how it will be securely stored and backed up.
2. Configure key path, alias, and passwords through an approved secret
   mechanism outside source control. Do not put credentials in Gradle files,
   documentation, CI logs, or the repository.
3. Change the release build configuration to use that production signing
   identity without affecting the debug build.
4. Verify the resulting artifact's signature and identity using Android build
   tools; perform a controlled install/upgrade test.
5. Confirm the production Firebase project, deployed Firestore rules and
   indexes, Authentication settings, and approved administrator provisioning.
   None are validated by a local debug build.
6. Review Play target API policy, privacy disclosures, data safety, store
   listing, and any legal/operational release requirements with the owner.
7. Increment the version/build number when preparing a distributable build.

No signing key, password, Firebase credential, or service-account credential
is included in this checklist.

## Build commands

Debug-only local APK:

```powershell
flutter build apk --debug
```

Expected output: `build/app/outputs/flutter-apk/app-debug.apk`. This is for
development/testing, not a production release.

After production signing is correctly configured and verified, the owner may
prepare a Play Store bundle using:

```powershell
flutter build appbundle --release
```

Expected bundle path is normally
`build/app/outputs/bundle/release/app-release.aab`. Do not run this as a release
candidate while the release signing block remains.

## Runtime permission notes

- Location permissions support optional foreground current-location selection.
  The typed delivery address remains required.
- Camera permission is merged from the QR scanner plugin for administrator QR
  scanning.
- No background location or rider tracking is configured.

The local build did not establish actual permission-prompt behavior on a
physical Android device.

