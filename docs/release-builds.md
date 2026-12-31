# Release builds

How version numbers work: [versioning.md](versioning.md).

## Android

```bash
tool/build_release.sh            # APK for testers
tool/build_release.sh appbundle  # app bundle for Google Play
```

The APK goes to `build/app/outputs/flutter-apk/`. The app bundle is
checked for the right signature and goes to `dist/lychnion-<version>.aab`.

### Signing

Builds are signed with Lychnion's Android upload key. The key lives only
in 1Password (`lychnion-android-upload-key`). The script reads it into a
temporary file and removes it after the build, also when the build fails.
If the 1Password CLI is signed in to more than one account, set
`OP_ACCOUNT` to the one with the vault `Lychnion`.

Certificate SHA-256 (the scripts read it from
`tool/upload_cert_sha256.txt`):

```text
E2:E5:99:5F:0C:BE:88:0A:69:D4:3C:B3:EB:94:3C:4A:D9:A7:24:41:CD:BC:5F:FC:CA:C8:0F:B6:49:21:59:B8
```

To check a build:

```bash
$ANDROID_HOME/build-tools/<version>/apksigner verify --print-certs <apk>
```

Without the key (`flutter build apk --release`), the build is signed with
the debug key. It cannot update an app installed from a signed build.

### Developer menu

Release builds hide the Developer menu. For test builds that need it:

```bash
tool/build_release.sh apk --dart-define=DEV_MENU=true
```

### Google Play internal testing

`tool/play_upload.sh` uploads the bundle from `dist/`. By default it saves
a draft that testers don't see:

```bash
tool/play_upload.sh --check                 # look at the bundle only, no network
tool/play_upload.sh --notes-ja "…" --notes-en "…"   # upload as a draft
tool/play_upload.sh --publish-draft         # send the draft to testers
```

`--publish` with the notes uploads and publishes in one step; a draft
still waiting on the track is removed. `--publish-draft` only takes the
draft with the version in `pubspec.yaml`. If Google is reviewing changes
to the app, the script stops instead of cancelling that review. Write the
notes for the people who use the app: what changed for them, in everyday
words, at most 500 characters per language.

A version code can be uploaded only once, also as a draft. Raise `+BUILD`
in `pubspec.yaml` before the next upload.

**Setup, once:**

1. In Play Console, create the app with the package name
   `com.lychnion.app`, and choose the testers under Testing → Internal
   testing. The package name can't be changed later. The first bundle
   doesn't have to be uploaded by hand: the script uploaded it (0.1.0+2,
   December 2026).
2. In a Google Cloud project, enable the Google Play Android Developer API
   and the IAM Service Account Credentials API, and create a service
   account. Don't create a key for it.
3. Give your own Google account the role "Service Account Token Creator"
   on that service account.
4. In Play Console, invite the service account's email under Users and
   permissions, for this app only, with "View app information", "Edit and
   delete draft apps" and "Release apps to testing tracks".
5. Set `LYCHNION_PLAY_SERVICE_ACCOUNT` to the service account's email, for
   example in your shell profile. Sign in to gcloud with your own account
   from step 3 (`gcloud auth login`). If gcloud normally uses another
   account, set `CLOUDSDK_CORE_ACCOUNT` to your own account's email when
   you run the script, or `CLOUDSDK_ACTIVE_CONFIG_NAME` to a gcloud
   configuration that uses it.

Uploading a draft and `--publish-draft` both work while the app itself is
still a draft in Play Console. Until Google has reviewed the app, Play
Console shows the temporary name "com.lychnion.app (unreviewed)".

## iOS

Not in the App Store or TestFlight yet. To check that a release build
works, without signing:

```bash
flutter build ipa --release --no-codesign
```

- A build for TestFlight has to be signed when it is archived, not only
  when it is exported; otherwise the entitlement for more memory is lost.
- The texts of the permission questions are in `ios/Runner/Info.plist` and
  in `en.lproj` and `ja.lproj` next to it (`test/ios_purpose_texts_test.dart`
  checks that they are complete).
- What the app sends is listed in `ios/Runner/PrivacyInfo.xcprivacy`. Keep
  it in step with the privacy policy and the answers in the app stores.
- `ITSAppUsesNonExemptEncryption` is NO. This holds only while the app is
  not offered in France (see the comment in `Info.plist`).

The iPad test in [device-results.md](device-results.md) used a release
build signed with a free Apple ID (personal team).

## macOS

Not written down yet.
