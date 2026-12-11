# Zeechat: messenger with live translation

Flutter / Dart course project (Mobile Application Development, Fall 2026).

## Screenshots

| Chats | Auto translation | Translation per chat | Voice note transcript |
|---|---|---|---|
| <img src="docs/screenshots/1-chats.png" width="200"> | <img src="docs/screenshots/2-translated.png" width="200"> | <img src="docs/screenshots/3-sheet.png" width="200"> | <img src="docs/screenshots/4-transcript.png" width="200"> |

| Zee AI | Calls with live captions | Settings |
|---|---|---|
| <img src="docs/screenshots/5-zeeai.png" width="200"> | <img src="docs/screenshots/6-calls.png" width="200"> | <img src="docs/screenshots/7-settings.png" width="200"> |

| Mode | What happens |
|---|---|
| **Demo** (until Firebase is connected) | Login code shown on screen, simulated friends. A friend sends your own voice note back so you can test the receiver's side. Zee AI is off. |
| **Live** (free Firebase plan) | Real accounts, chats, groups, status, calls signalling, Zee AI, Gemini translation and transcripts. |

## Connect Firebase (free, no bank card)

1. Open https://console.firebase.google.com and create a project on the **Spark** plan.
2. **Add app → Android**, package name `com.zeechat.app`. Download `google-services.json`.
   Don't put it in the app; the script below reads it.
3. **Authentication → Sign-in method**: enable **Email/Password**.
   (Zeechat uses your phone number + password; the email is internal.)
4. **Firestore Database → Create database** in production mode.
   - **Rules**: paste `firestore.rules` and publish.
   - **Indexes**: create the composite indexes in `firestore.indexes.json` (or tap the link Firestore
     prints in the log the first time).
5. **AI Logic → Get started → Gemini Developer API**.
6. Copy `lib/app_check_token.example.dart` to `lib/app_check_token.dart` and paste your App Check
   debug token (Firebase console: App Check > Apps > Manage debug tokens). The real file is not in git.
7. Run:
   ```powershell
   python tool\connect_firebase.py "$env:USERPROFILE\Downloads\google-services.json"
   flutter build apk --release
   ```
   Send `build\app\outputs\flutter-apk\app-release.apk` to your friends.

Each friend creates an account with their number, then you find them with **New chat → Chat with a phone number**.

## Where things are
- `lib/services/backend/` demo and Firebase backends · `firestore.rules` access rules
- `lib/services/ai_service.dart` Zee AI, translation, transcripts
- `lib/screens/chats/` chats, sharing, polls, location, shared media · `lib/screens/status/` · `lib/screens/calls/`
- `android/.../MainActivity.kt` on-phone transcription of a recording (Android 13+)
- `tool/make_assets.py` icon, splash logo and sounds
- `functions/` older server version for the paid Blaze plan; **not used** by this app version

## Limits of the free plan
- No WhatsApp/SMS code: nobody checks that a person owns the number, and passwords can't be reset in the app.
- Attachments up to 8 MB, 1 GB in total, with daily read/write limits. Deleting a message hides it but
  does not remove its stored attachment.
- No push notifications or ringing while the app is closed (that needs a server).
- Not end-to-end encrypted: the project owner can read data in the Firebase console.
- Gemini's free tier has daily limits, and Google may use free-tier content to improve its products.
- Before sharing widely, turn on Firebase App Check.
- Live location updates only while Zeechat is open.
- Calls between different mobile networks may need a TURN server (`--dart-define=TURN_URL=...`).
- Call captions need the microphone at the same time as the call, which some phones refuse.
