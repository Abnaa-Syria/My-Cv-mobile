# MyCV — Mobile app (Flutter)

The app agency employees use for day-to-day work. One app, two kinds of agency: the screens change with the type of agency the employee belongs to.

- **Supply agencies** add candidates and their documents, send CVs to receiving agencies, track each CV, and run the five post-hiring procedures (fingerprint, medical check, visa, work permit, flight ticket).
- **Receiving agencies** browse incoming CVs, reserve a CV for 72 hours, select or reject it, record the sponsor and contract, confirm hiring, record arrival, and follow the 90-day guarantee (follow-ups, returns).

The app talks only to the backend's `/api/v1/app` API (see the backend repo).

## Requirements

- Flutter 3.47 or later (Dart 3.13)
- Android SDK for Android builds. Xcode for iOS builds.

## Run in development

```bash
flutter pub get
flutter run                     # Android emulator → http://10.0.2.2:4000, web/iOS → http://localhost:4000
flutter run -d chrome --web-port 5175
```

The backend must be running locally on port 4000 (see the backend README).

## Point the app at a server

The API address is set when you build the app, not in the code:

```bash
flutter run   --dart-define=API_URL=https://your-api-domain/api/v1/app
flutter build apk --release --dart-define=API_URL=https://your-api-domain/api/v1/app
```

Use HTTPS. Android release builds block plain `http://` connections.

## Android release builds

```bash
flutter build apk --release --dart-define=API_URL=...          # one APK to install directly
flutter build appbundle --release --dart-define=API_URL=...    # .aab to upload to Google Play
```

Output: `build/app/outputs/flutter-apk/app-release.apk` and `build/app/outputs/bundle/release/app-release.aab`.

**Signing.** Release builds are signed with the key described in `android/key.properties`:

```properties
storePassword=...
keyPassword=...
keyAlias=mycv
storeFile=C:/path/to/mycv-release.jks
```

The file and the keystore are **never committed** (`android/.gitignore`). Keep a safe backup of both: without the original key, the app can't be updated on Google Play. If `key.properties` is missing, the build falls back to the debug key, which is fine for testing but can't be published.

**Version.** Change `version:` in `pubspec.yaml` (for example `1.0.1+2`) before each store upload. The number after `+` must always go up.

**App icon and launch screen.** Generated from `assets/brand/logo-mark.svg` into `android/app/src/main/res` (`mipmap-*`, `drawable-*`, `mipmap-anydpi-v26`, `values-v31`). Source images are in `assets/icon/`.

## Project structure

```
lib/
  main.dart            app start (portrait only)
  app/                 router (go_router), bottom-tab shell, theme
  core/                API client (dio, token refresh), session, secure token storage,
                       file pick/upload, formatting, lookups, data-revision signal
  ui/                  shared widgets: buttons, cards, fields, form page, icons
  features/
    auth/              login, forgot password (OTP), reset, first-login password change
    home/              supply and receiving home screens
    candidates/        list, details, 4-step add/edit form, documents
    agencies/          receiving agencies list and details (supply side)
    submissions/       submit flow, tracking, timeline (supply side)
    incoming/          incoming CVs, reserve/release, select/reject, sponsor, contract (receiving side)
    hiring/            selected CVs and employees (receiving side)
    employments/       employee file: procedures, arrival, guarantee, follow-ups, return (both sides)
    notifications/     notification list
    profile/           profile, change password, logout
    files/             in-app PDF and image viewer
```

Main packages: `dio`, `flutter_riverpod`, `go_router`, `flutter_secure_storage`, `file_picker`, `image_picker`, `pdfrx`, `google_fonts`, `iconsax_flutter`.

## Checks

```bash
flutter analyze lib
```

## Not built yet

- Push notifications (Firebase Cloud Messaging). Notifications show inside the app for now.
