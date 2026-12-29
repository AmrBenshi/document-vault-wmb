# Document Vault & Smart Research

Document Vault turns a photo of a page into a searchable document on Android.
Review the extracted text, choose a category and save the page to your vault.
You can also type a document by hand.

## Run on Android

Open the directory that contains `pubspec.yaml`. The project targets Android
API 26 or later and was tested with Flutter 3.50.4 and Dart 3.14.4.

```sh
flutter pub get
flutter devices
flutter run
```

Choose your Android device when prompted. To build a debug APK, run
`flutter build apk --debug`. The output is
`build/app/outputs/flutter-apk/app-debug.apk`. Release builds also use the
local debug key for coursework. Use the same signing key when updating an
installed copy to keep its local records.

## Try a scan

1. Open **Scan** and choose a clear photo of a printed page.
2. Check the original image and correct any mistakes in **Document Editor**.
3. Accept the suggested topic or choose a category yourself. Save the document.
4. In **Dashboard**, search for a word from the title or the page.
5. Open **Settings** to compare the three stages of the last completed scan.

ML Kit reads Latin script and identifies the language of the extracted text.
The LiteRT classifier uses an English vocabulary covering six subjects.
A tie or a nonpositive score leaves the choice to the user. The model was
trained on 36 short examples, so review suggestions before saving.

## Where data goes

Guest documents stay on this device. To sync, follow the
[Firebase setup guide in Arabic](FIREBASE_SETUP_AR.md) and rebuild the app.
Signing in opens a separate database for that account. Signing out returns
you to the guest vault.

Firestore syncs categories, text and document metadata. Original images
stay on the phone that saved them. While offline, edits remain in SQLite.
The app retries pending changes while it runs. If two devices edit the same
record, the later timestamp wins. A deletion wins a timestamp tie.

## Code and tests

- `lib/presentation/` contains screens, shared widgets and Provider view models.
- `lib/domain/` defines documents, categories and benchmark measurements.
- `lib/data/` handles SQLite, scanning, settings, authentication and sync.
- `android/app/src/main/` contains the Android storage and memory channels.

Run `flutter analyze` and `flutter test` before submitting a change.
See [validation](docs/VALIDATION.md) for the model check and Android tests.

[Database diagram](docs/erd.png) · [Scan pipeline](docs/ai_pipeline.png)
