# Android build

Application id: `tn.s7aba.app` (set in `app/android/app/build.gradle.kts`
; it cannot change after the first Play Store upload).

## 1. Requirements

- Flutter 3.50.1, Android SDK (Android Studio installs it), JDK 17.
- `flutter doctor` shows no error for "Android toolchain".

## 2. Test build on a phone

```bash
cd app
flutter pub get
flutter run --release \
  --dart-define=S7ABA_DATA_URL=https://raw.githubusercontent.com/<owner>/<repo>/data/v1
```

With a USB cable and USB debugging on. Without `key.properties` the release
build is signed with the debug key: good for testing, refused by the Play Store.

## 3. Signing key (once)

```bash
keytool -genkey -v -keystore ~/s7aba-upload.jks -keyalg RSA -keysize 2048 \
        -validity 10000 -alias upload
```

Create `app/android/key.properties` (it is git-ignored):

```properties
storeFile=/home/<you>/s7aba-upload.jks
storePassword=<password>
keyAlias=upload
keyPassword=<password>
```

Keep the `.jks` file and the passwords in a safe place outside the repository.
If you lose them, you cannot update the app (unless Play App Signing resets the upload key).

## 4. Release build

```bash
cd app
DATA=https://raw.githubusercontent.com/<owner>/<repo>/data/v1

flutter build appbundle --release --dart-define=S7ABA_DATA_URL=$DATA   # Play Store
flutter build apk --release --split-per-abi --dart-define=S7ABA_DATA_URL=$DATA   # direct install
```

Output:
- `build/app/outputs/bundle/release/app-release.aab`
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (and armeabi-v7a, x86_64)

**Never** pass `S7ABA_SAMPLE=true` to a release build. The app would show
synthetic weather (with a red banner).

## 5. Version

`version:` in `app/pubspec.yaml`, for example `1.0.1+2`: `1.0.1` is shown to
users, `2` is the version code and must increase for each Play Store upload.

## 6. Permissions

| Permission | Why |
|---|---|
| `INTERNET` | Download the forecast JSON |
| `ACCESS_COARSE_LOCATION` | Optional "Use my location": picks the nearest forecast town on the phone. Asked only when the user taps it. Position is never sent. |
| `POST_NOTIFICATIONS` | Optional daily reminder. Asked only when the user turns it on. |
| `RECEIVE_BOOT_COMPLETED` | Plans the reminder again after the phone restarts |
| `VIBRATE`, `ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SHORT_SERVICE` | Added by the notification and WorkManager packages. S7ABA starts no foreground service. |

Play Console → Data safety: location is "collected" only on the device, not
shared, not sent. No account, no personal data.

## 7. Icon and name

The app name is "S7ABA" (`android:label` in `AndroidManifest.xml`). The
launcher icon is made from `app/assets/mascot/icon.svg` by
`node tools/gen_launcher_icon.js`.

## iOS notes

Needs a Mac with Xcode and an Apple Developer account.

```bash
cd app
flutter build ipa --release --dart-define=S7ABA_DATA_URL=$DATA
```

- Bundle id: `tn.s7aba.s7aba` (Xcode → Runner → Signing & Capabilities; choose your team).
- `NSLocationWhenInUseUsageDescription` is already in `ios/Runner/Info.plist`.
- `raw.githubusercontent.com` is HTTPS, so no App Transport Security exception is needed.
