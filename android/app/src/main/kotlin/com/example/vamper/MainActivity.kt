package com.example.vamper

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    private lateinit var systemAudioPlugin: SystemAudioCapturePlugin

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        systemAudioPlugin = SystemAudioCapturePlugin(this)
        systemAudioPlugin.attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}
