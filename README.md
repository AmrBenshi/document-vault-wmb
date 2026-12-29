# Document Vault & Smart Research — Final Coursework Source

Android-only coursework project. Keep this directory as a standalone Flutter project. Do not merge its Android sources with another template. `MainActivity.java` owns the storage channel. Android API 26+, tested with Flutter 3.50.4 / Dart 3.14.4.

## Run and build

```powershell
flutter clean
flutter pub get
flutter analyze
flutter test
flutter run -d 8a3801d
flutter build apk --debug
```

The standard debug APK is written to `build/app/outputs/flutter-apk/app-debug.apk`. Build on the same computer with its existing debug signing key to update an installed development build without losing local data. Keep the old source directory as a backup, and do not uninstall the app or clear its storage for a routine source update.

## Phase 5

- Dashboard shows counts of active documents and categories from SQLite streams.
- Search matches literal text in both titles and extracted content, ignoring case and leading/trailing query spaces. The search filters the active local list immediately and does not change the overall statistics.
- Average latency is the mean of recorded total pipeline durations (OCR + language identification + classification). Manual entries are excluded. A scanned page measured at zero milliseconds is included. No scans are displayed as an em dash, not as zero.
- Saved documents show their original image, a zoomable image dialog, the detected language, creation date and total recorded processing time. Edits retain the scan metadata, creation date and local image path.
- No database schema migration, Android configuration change or new package dependency is needed. Prior SQLite and AI functionality is retained.

## Acceptance test on Android

1. Scan a clear English page from Camera or Gallery, review its text and its suggested category, and save.
2. Check that the dashboard's document count increases and the measured AI latency is shown in milliseconds.
3. Enter another scanned document and verify the average. Save a manual document and verify that it changes the total document count but does not change the average.
4. Search for words in the saved title and body, including uppercase letters. Clear an unsuccessful search using the clear button.
5. Open a saved scan, view and zoom its original image, correct the title and extracted text, and change its category. Reopen it and verify the persisted changes and unchanged scan metadata.
6. Delete a document and verify that counts, average and search results update. Repeat the essential workflow in airplane mode.
7. Toggle Dark mode and verify all text, fields and images are readable.

## AI model notes

ML Kit uses bundled Latin OCR and language identification. The small English INT8 nearest-centroid model covers six topics. Its 36 short author-written training examples are illustrative, not a validation dataset. Unknown or tied scores require manual selection. Rebuild and smoke-test with `python training/train.py` from this directory after installing numpy, flatbuffers, tflite and ai-edge-litert. Python is not required on the device.

## Phase 6

- Firebase Email/Password authentication is integrated in Settings. Guest mode is available when no Firebase configuration is supplied. Firebase persists the authenticated session; a token copy is stored in Flutter Secure Storage and removed on sign-out.
- The existing database schema and guest file are unchanged. Each signed-in UID has an independent SQLite file.
- Two-way Firestore synchronization uses owner-scoped collections, server-confirmed record versions, soft deletion and deterministic last-write-wins reconciliation. The app remains local-first. Sync starts at login, after local writes, on resume, and every 30 seconds while running. Sync now is available in Settings.
- Originals remain on the device. Synced text, categories, language and inference duration are available on other signed-in devices. Guest records are not silently uploaded.
- Configure Android Firebase using [FIREBASE_SETUP_AR.md](FIREBASE_SETUP_AR.md) and publish [firestore.rules](firestore.rules). No real configuration is included. Rebuild after adding android/app/google-services.json.
- The sync-engine tests use two independent SQLite databases and a test-only CloudSyncStore. They do not verify a live Firebase account, deployed rules, or Android token encryption. Run the device acceptance tests in the setup guide once Firebase is configured.

## Phase 7

- The appearance switch uses SharedPreferences. The default follows the platform theme until a user chooses Light or Dark. The last choice remains on this device across process restarts and account switches.
- Settings now displays three AI benchmark cards: model-asset size, quantization / tensor precision, last measured latency, whole-process PSS before each stage, PSS while the model is active, and their signed difference. A complete scan records the time and all three measurements; canceled or failed scans do not replace the previous complete measurement. The Scanner also shows the last complete pipeline latency.
- Native Android model-size measurement counts uncompressed assets in the installed APK through AssetManager. The OCR directory includes model-related configuration assets; the Language ID file is its bundled TFLite model. The LiteRT classifier size is measured from the bundled Flutter asset. SDK binaries, native libraries and the classifier vocabulary are not included. Missing assets are reported as unavailable.
- The Phase 6 APK contained 1,486,803 bytes of bundled OCR assets, 315,520 bytes for Language ID, and 1,496 bytes for the classifier. These are inspection results, not constants used by the app. Inspection of bundled TFLite tensor types found mixed INT8 / UINT8, INT16 and FP32 in the OCR models, mixed INT8 / UINT8 and FP32 in Language ID, and INT8 classifier tensors. The ML Kit models are not claimed to be fully INT8.
- Android Debug.getPss measures proportional set size (KiB) for the application process. It is not a measurement of isolated model allocations or peak RAM. Sampling occurs before stage construction and after processing while the recognizer / interpreter is still active; latency excludes the PSS sampling interval but includes preparation, processing and resource cleanup. A negative PSS delta can occur due to memory reclamation or other work. PSS may vary with device state, warm-up, concurrent sync and image complexity. No simulated memory values are used in the production app.
- Successful scan measurements are device-specific and contain no OCR text, image, account ID or session token. They are stored in SharedPreferences, not Firestore, and are preserved when signing out. Older documents still retain their stored total latency; missing per-stage data is never reconstructed.
- The existing SQLite schema, AI models, Firebase rules and account isolation are unchanged. The Google Services plugin resolution rule maps to its implementation artifact directly; keep your existing android/app/google-services.json when upgrading.
- Shared button, dialog and input styles, mobile-width benchmark cards and the existing short page animations provide a consistent light/dark experience.

### Phase 7 acceptance tests on your Android device

1. Preserve the existing Firebase configuration and database; rebuild with your existing debug signing key rather than uninstalling the app.
2. Open Settings, toggle Dark mode, force-close the application and reopen. Repeat for Light mode. Verify appearance after signing in/out.
3. Before any Phase 7 scan, the benchmark shows model sizes and unavailable measurements. Perform a real Camera or Gallery scan, review the OCR result, confirm that all three stage durations and the total appear, and save the document.
4. Open Settings: inspect the latest complete scan, the three types / sizes, PSS before and while each stage is active, and the signed changes. Compare the total with the Scanner and Document Editor; make sure no hard-coded memory figures appear.
5. Restart the application and confirm the last measurement remains. Try canceling the image picker or a failed scan; the previous complete measurement should remain.
6. Repeat in airplane mode, verify local CRUD, dashboard statistics and search, then restore internet and verify cloud synchronization if Firebase is configured.
7. Test small screens, landscape, large system text and both themes. Confirm accessible forms, readable errors and scrolling.

Automated tests cover settings serialization, local preferences, mocked native PSS transport, benchmark presentation, responsive layouts and previous functionality. Device measurements and live Firebase authentication / synchronization still require a configured Android phone.


## Phase 8 — validation and submission

- Flutter 3.50.4 / Dart 3.14.4: static analysis reports no issues; 34 automated tests passed in the development environment.
- The bundled classifier passed seven real host CPU inference smoke cases. The cases verify six topic outputs and an unknown input; they are not an accuracy benchmark. Run `python training/smoke_test.py` with numpy and ai-edge-litert to reproduce without rewriting the model.
- [Validation record](docs/VALIDATION.md) documents the scope of those checks. Engineering diagrams: [ERD](docs/erd.png) and [AI pipeline](docs/ai_pipeline.png); their Graphviz sources are included.
- Completing device acceptance requires a real Android phone and an owner's Firebase project. The source supports guest mode with no Firebase file; do not treat a guest-only APK as proof of live cloud sync.
- Keep google-services.json, personal data, private keys, the report and recorded video outside the public repository. For assessment, produce an APK with your configured project, verify the on-device workflow, and record an actual test video.
