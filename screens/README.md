# Phone Black Box for Android

Open the **screens** directory in Android Studio with the Flutter and Dart plugins. Select an Android 8.0 or newer emulator or device and run **lib/main.dart**. A Google Play services system image is required for zones and Firebase messaging. Relay opens the dashboard immediately after sign-in. A saved phone contact or an accepted app invitation is required to start a drive. Previously verified links are cached for offline use.

## Run on an Android phone

The app defaults to `https://phone-black-box.onrender.com`. Enable USB debugging, connect the phone with a data cable and approve the Mac on the phone. From `screens`, run `flutter devices` and then `flutter run -d DEVICE_ID` with the listed Android ID. Sign in again if switching from a local API.

## Run the backend

Use Node.js 22 or newer and a MongoDB Atlas URI in `backend/.env` as `MONGODB_URI`. From the repository root run the following commands.

```sh
cd backend
npm ci
npm start
```

Leave that terminal open. In a second terminal, `curl http://127.0.0.1:8080/health` should return `{"ok":true}`.

### API connection

The API defaults to loopback on port 8080. It reads only `MONGODB_URI` from `backend/.env` and uses `phone_black_box` when the URI omits the database name. An exported `MONGODB_URI` takes precedence. Set `HOST` and `PORT` in the shell to change the API listener. To use a local API on the emulator, run `flutter run --dart-define=API_BASE=http://10.0.2.2:8080`. A USB-connected Android phone can use this development configuration from the `screens` directory.

```sh
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=API_BASE=http://127.0.0.1:8080
```

For a deployed API, terminate HTTPS at a reverse proxy and build with `--dart-define=API_BASE=https://your-api-host`. Plain HTTP is enabled in the Android debug manifest. The APK built for development uses debug signing.

## First-time setup

1. Read **How trip protection works** and tap **Continue**.
2. Sign in, or choose **New here? Create an account**.
3. Explore **Drive**, **Adult safety**, **Circle**, and **Settings**. Add a contact whenever you’re ready.
4. **Circle → Add contact** saves a mobile number locally. Choose its country code or paste the full international number. With Android SMS permission, the phone attempts a text for a crash or a manual fall check after the countdown or when you press **Send help alert now**. Standard messaging charges may apply.
5. To connect another Relay account, use **Circle → Invite or link an account → Create invitation**. Share the code privately. The other person signs in, opens the same page and accepts the code within ten minutes. Tap **Check for acceptance**. Pending invitations and accounts you care for do not count as your emergency contacts.

## Using the dashboard

1. **Drive → Start drive** starts Android monitoring after the contact and permission checks. The dashboard shows available sensor readings, speed, elapsed time and GPS distance. Vehicle choice labels the trip. Both modes use the same model.
2. **Settings → Alert countdown** sets a 5–120 second window for future checks. The default is 20 seconds. A crash prediction opens a check-in where you can cancel or send immediately. A notification opens the app when it is in the background.
3. **Alerts** combines local activity with the linked account inbox. Open a crash record to export its sensor CSV. Android stores up to 30 seconds before and 60 seconds after an incident while monitoring continues. SMS status and server sync are tracked separately.
4. **Adult safety → Set safe zone** registers a circle through Google Play services. Enable precise location, background location and notifications in Android settings. Choose a center on the OpenStreetMap map or enter coordinates. For a new zone with linked contacts, Notify Care Circle on exit defaults on. Existing private zones require enabling this switch and saving again. Exit alerts send only the time and type unless Share location snapshots is enabled for both entries and exits. Create the invitation on the monitored phone, accept on each receiving device, then refresh the monitored circle and enable push on each receiver. Re-register after a reboot or clearing app data.
5. **Adult safety → Fall check** lets you review your contacts and start a manual countdown while a drive is inactive. **Practice without sending** runs a simulation. For a real check, cancel before expiry or tap **Send help alert now**. Relay includes the last available precise location if it is under a minute old. Phone contacts receive SMS attempts and linked contacts receive app inbox updates. Each update shows the delivery status reported by Android or the server.
6. **Settings → Project demo** runs recorded samples through the on-device classifier. The safety and fall practice checks exercise the countdown locally without sending messages. Automatic fall detection requires a separate validated model.

### Enable contact push

1. In Firebase project `phone-black-box-eed88`, register Android package `in.phoneblackbox.phone_black_box`. Download its client `google-services.json` to `screens/android/app/google-services.json` from the repository root. Rebuild the app. Gradle supplies the default Firebase options. Builds without this file retain the inbox.
2. Enable the Firebase Cloud Messaging API for the project. On the server only, export `GOOGLE_APPLICATION_CREDENTIALS` with the absolute path to an authorized Admin service account JSON outside the repository. Restart Node. Never package this key in the app.
3. On the receiving phone, sign in, link accounts and select **Settings → Push notifications**. Grant permission once. Registration is refreshed on launch, resume and token rotation.
4. With two test accounts and no SMS contacts, share a test event. Verify the foreground banner and Inbox, then repeat with the recipient backgrounded and closed. Tapping the notification should open Inbox. FCM acceptance does not confirm device delivery.


## Model and storage

The bundled Edge MLP v3.0.0 uses the master dataset's 62-feature input order, training scaler and nine-class mapping. To refresh assets from the repository artifacts and test CSV, run `python3 screens/tool/prepare_assets.py` at the repository root. Thresholds in `android/app/src/main/assets/detection_config.json` are initial engineering settings.

The native service keeps motion samples in app-private SQLite. The API receives event metadata, available coordinates and any explicitly shared zone definition. Saved SMS numbers stay on the device. For new crash and fall checks the server intersects the linked account IDs saved at check-in with the current circle before sharing. Crash archives expire locally after 30 days as the store is opened. MongoDB has a 90-day TTL for event metadata. Session tokens are encrypted using Android Keystore. The backend hashes passwords with scrypt and stores token digests. Queued uploads use a stable event UUID and Android JobScheduler for network retries. A synced status means the backend stored the incident. Push receipt on the recipient's device requires separate verification.

## Verification

Run the following from the `screens` directory.

```sh
flutter analyze
flutter test
flutter test integration_test/replay_test.dart -d emulator-5554
cd android
./gradlew :app:testDebugUnitTest
```

The Kotlin test checks all 62 extracted features against values computed by the dataset notebook. The emulator test compares all nine bundled samples with desktop ONNX predictions and exercises practice cancellation and timeout. Run `npm test` from **backend** with Atlas available to check account login, authorization, one-time invitations, duplicate upload retries, location absence, inbox isolation and revocation. The test uses a uniquely named database and removes it afterward.

## Field validation still required

The existing split includes identical feature vectors on both sides of the train/test boundary. Three of the nine illustrative replay windows also receive a different class from their recorded label. Rebuild the evaluation split by recording and collect independent phone-mounted sessions before setting operating thresholds. Phone orientation, missing speed, battery drain, locked-screen behavior on physical devices, geofence transitions and end-to-end FCM receipt require field verification. The app currently supports the driving classes in the master dataset. Pedestrian fall detection requires a suitable labeled dataset and model.

### Drive impact checks

Drive evaluates 100 samples at 100 Hz every half second. The two overlapping windows share samples, while the exported archive stores each second once. Android keeps accelerometer samples when the gyro is late. A missing GPS speed is imputed for model inference only. The decision in `ImpactPolicy.kt` uses the crash score, magnitude, jerk, rotation and available speed evidence. Strong shocks can start a confirmation without the model ranking crash first. The service suppresses repeats for five seconds and while a confirmation is active. Manual fall checks and geofence events are separate.

A desktop replay of the bundled ONNX model and compiled Kotlin policy on the 3,402 test CSV windows gave the following counts. This comparison assumes usable speed, includes the candidate gate and calls peaks of at least 32 m/s² high impacts.

| Test windows | Previous | Revised |
| --- | ---: | ---: |
| Non-crashes flagged out of 2,951 | 52 | 27 |
| Crashes missed out of 451 | 8 | 11 |
| High-impact crashes flagged out of 351 | 347 | 349 |

These are per-window results. They do not measure alerts per trip, overlapping windows, GPS outages or performance on a specific phone. The pocket-motion unit test uses a simulated rotation and acceleration pulse. Real pocket handling and mounting positions still need independent field tests.

### Incident history and feedback

When a user cancels a real crash or manual fall check, the app offers the nine driving classes. Skip if none applies. To vote later, open the canceled event in Inbox. Voting records a label without changing the original incident type or triggering delivery. Practice checks stay local.

Android queues canceled checks and private zone reminders in SQLite, including retained records from earlier versions. The authenticated `POST /v1/incidents/history` route accepts the incident ID, time, type, outcome and optional vote. These records have an empty delivery list and contain no coordinates, contact lists, zone details or sensor data. A later vote updates the original record. The app retries pending uploads after connectivity returns. Existing submitted alerts use `POST /v1/incidents`. The owner's `GET /v1/incidents` lists the latest 100 records. MongoDB keeps the existing 90-day expiration policy.

Deploy the backend before distributing the updated APK. Older servers do not support the private history endpoint. The app keeps these submissions queued rather than sending them as alerts.

### Android release signing

Run `flutter build apk --release` from the Flutter project. Gradle reads `android/key.properties` if present, otherwise `~/.config/phone-black-box/key.properties`. Supply an absolute `storeFile` path, `storePassword`, `keyAlias` and `keyPassword`. Keep the keystore and passwords out of Git and maintain an encrypted backup. Reuse the same signing identity for directly distributed APK updates. Debug builds continue using Android's debug key.

Verify the generated APK with `apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk` from the Android SDK build tools.
