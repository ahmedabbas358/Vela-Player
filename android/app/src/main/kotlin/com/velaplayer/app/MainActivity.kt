package com.velaplayer.app

import com.velaplayer.app.playback.VelaPlaybackPlugin
import com.velaplayer.app.playback.VelaSystemControlsPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(VelaPlaybackPlugin())
        flutterEngine.plugins.add(VelaSystemControlsPlugin())
    }
}
