# Phone Black Box

Relay is an Android safety app that detects driving events on the phone and shares alerts with linked emergency contacts. The Flutter interface calls native Kotlin services for sensor processing and ONNX inference. A Node.js API stores accounts and incidents in MongoDB Atlas.

The app uses the hosted Render API by default. You can skip local API setup when running on your phone.

## Start the API locally (optional)

Use Node.js 22 or newer. For a new checkout, copy `backend/.env.example` to `backend/.env` and set `MONGODB_URI` to your Atlas connection string. Keep the private file out of shared copies.

```sh
cd backend
npm ci
npm start
```

Leave the API running on port 8080. Start the app from the project root in another terminal.

## Run on Android

In Android Studio, select **Phone Black Box** in the run menu, choose a running Android emulator and click **Run**. If you see **Add Configuration** or **Dart SDK is not configured**, use **File → Open** and select [screens](screens), the folder containing `pubspec.yaml`. Choose **lib/main.dart** as the entry point. Flutter includes the Dart SDK.

To launch from a terminal with one Android emulator running, start at the repository root and run

```sh
cd screens
flutter pub get
flutter run
```

## Project folders

| Folder | What you'll find |
| --- | --- |
| [screens/lib](screens/lib) | The screens people see on the phone. `onboarding.dart` guides first-time setup, `account.dart` handles sign-in, and `safety.dart` manages contacts, `drive.dart` shows live trips, `zones.dart` handles safe zones, and `alerts.dart` shows check-ins and the inbox. |
| [screens/android](screens/android) | The Android code that reads motion sensors, runs the driving-event classifier on the phone, and queues incidents for upload. |
| [backend](backend) | The Node.js API starts in [server.mjs](backend/server.mjs). [Routes](backend/routes) connect endpoints to [middleware](backend/middlewares), [validators](backend/validators) and [controllers](backend/controllers). [Push delivery](backend/services/push.mjs) runs separately. |
| [backend/model](backend/model) | The training pipeline. `Master_Dataset_Creation.ipynb` prepares sensor data and `Driving_Event_Classifier.ipynb` trains and exports the classifier. |
| [backend/docs](backend/docs) | Product requirements and design decisions. |
| [Paper](Paper) | Research papers and LaTeX sources. |

## Follow one trip

After signing in, the driver can explore Relay immediately. **Start drive** requires a saved phone contact or an accepted app invitation. The dashboard checks the circle before calling the Android monitoring service. Android reads the sensors and runs the bundled model when it detects a possible event. After the countdown expires or the driver requests help, the phone attempts an SMS to saved phone contacts and queues the incident details for the backend. The backend stores the incident in MongoDB and makes it available to the driver's linked emergency contact.

See the [app and backend setup guide](screens/README.md) for run commands and tests.

The app includes the trained model and replay samples. Rebuilding them requires the separate training dataset under `backend/model/dataset`.
