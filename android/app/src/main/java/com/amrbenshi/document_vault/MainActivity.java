package com.amrbenshi.document_vault;

import android.content.res.AssetManager;
import android.os.Debug;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "document_vault/storage")
            .setMethodCallHandler((call, result) -> {
                if (call.method.equals("databaseDirectory")) {
                    result.success(getDatabasePath("vault.sqlite").getParent());
                } else {
                    result.notImplemented();
                }
            });

        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "document_vault/benchmark")
            .setMethodCallHandler((call, result) -> {
                if (call.method.equals("processPssKiB")) {
                    result.success(Debug.getPss());
                } else if (call.method.equals("modelAssetSizes")) {
                    new Thread(() -> {
                        Map<String, Long> sizes = new HashMap<>();
                        try {
                            sizes.put("ocr", assetBytes(getAssets(), "mlkit-google-ocr-models"));
                        } catch (IOException ignored) {
                            // A changed SDK asset layout is reported as unavailable.
                        }
                        try {
                            sizes.put("language", assetBytes(getAssets(), "tflite_langid.tflite.jpg"));
                        } catch (IOException ignored) {
                            // Do not guess missing model sizes.
                        }
                        runOnUiThread(() -> result.success(sizes));
                    }, "vault-model-sizes").start();
                } else {
                    result.notImplemented();
                }
            });
    }

    private static long assetBytes(AssetManager assets, String path) throws IOException {
        String[] children = assets.list(path);
        if (children != null && children.length > 0) {
            long total = 0;
            for (String child : children) {
                total += assetBytes(assets, path + "/" + child);
            }
            return total;
        }
        try (InputStream input = assets.open(path)) {
            byte[] buffer = new byte[8192];
            long total = 0;
            int count;
            while ((count = input.read(buffer)) != -1) total += count;
            return total;
        }
    }
}
