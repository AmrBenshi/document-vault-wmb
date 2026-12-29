# Phase 8 validation record

## Executed
- Flutter static analysis: no issues found.
- Flutter tests: 34 passed, including database, management, dashboard, scan workflow, auth, sync, preferences and responsive widget layouts.
- LiteRT host CPU: input INT8 [1,153], output INT8 [1,6]; seven smoke cases passed (six topic samples and one unknown). Run training/smoke_test.py to repeat.

## Scope and limitations
- Native OCR and Language Identification, camera/gallery permissions, PSS measurement, installed-app behavior and genuine Android offline tests need a device.
- Sync tests use a test-only cloud store; they are not live Firebase or Firestore rules tests. End-to-end acceptance requires google-services.json, Email/Password authentication and deployment of firestore.rules, following FIREBASE_SETUP_AR.md.
- OCR is configured for the Latin script; the classifier vocabulary is English and limited to six academic categories. Manual selection is supported when the prediction is unavailable.
- PSS is whole-process proportional set size, not isolated model memory or peak memory. Never interpret seven smoke cases as an accuracy percentage over an unseen corpus.
- Original images stay on the originating device. Synced records carry text and metadata, not a remote image URL.
