# Checking Document Vault

## Automated checks

Run `flutter analyze` and `flutter test` from the project root. The suite covers
SQLite, search, editing, account state, sync, preferences and widget layouts.
Sync tests use two independent databases and a test cloud store. Native memory
readings are simulated in widget tests.

## Check the bundled classifier

With NumPy and ai-edge-litert installed, run:

```sh
python training/smoke_test.py
```

The script loads the shipped model and checks six topics and one unknown input.
These examples check the wiring and label order. They cannot estimate accuracy
on unseen documents. To regenerate both assets, install flatbuffers and tflite
as well, then run `python training/train.py` from the project root.

## Check on a phone

1. Scan a page from the camera and another from the gallery. Compare each
   image with the extracted text. Check the language and suggested topic.
2. Save a scan and a manual entry. Both should increase the document count.
   Only the scan should contribute to average latency.
3. Search by title and body. Edit a document, change its category and reopen it.
   Verify that the original image and scan time remain available.
4. Toggle dark mode and restart. Check that the theme and last complete scan
   persist. Cancel a scan and verify that the previous measurements remain.
5. Repeat a scan offline. Test a narrow screen, landscape and large text.
6. Follow the [Firebase checks](../FIREBASE_SETUP_AR.md) to verify live sync,
   account isolation and deployed access rules.

## Reading the measurements

Stage timings include setup, inference and cleanup. The timer pauses during
memory sampling. Android PSS covers the whole process before and during a
stage. It can fall when memory is released. Two samples cannot show peak RAM
or isolate a single model's allocation.

Asset sizes exclude native libraries and SDK code. OCR includes its bundled
configuration. The classifier size excludes the vocabulary file.
