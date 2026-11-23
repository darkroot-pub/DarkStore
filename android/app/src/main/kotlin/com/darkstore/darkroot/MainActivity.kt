package com.darkstore.darkroot

import android.content.Intent
import android.speech.RecognizerIntent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.annotation.RequiresApi
import android.os.Build
import android.window.BackEvent
import android.window.OnBackAnimationCallback
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val packagesChannel = "com.darkstore.darkroot/packages"
    private val linksChannel = "com.darkstore.darkroot/links"
    private val backGestureChannel = "com.darkstore.darkroot/back_gesture"
    private var linksMethodChannel: MethodChannel? = null
    private var backGestureMethodChannel: MethodChannel? = null
    private var initialLink: String? = null
    private val voiceChannel = "com.darkstore.darkroot/voice"
    private val voiceRequest = 7311
    private var voiceResult: MethodChannel.Result? = null

    // Predictive back gesture support
    private var backInvokedCallback: OnBackInvokedCallback? = null
    private var isBackCallbackRegistered = false

    companion object {
        private var crashLogInstalled = false
    }

    /// Writes an Android-level crash (with its stack trace) to a small file just before the
    /// process dies; the Dart CrashReporter sends it on the next start.
    private fun installCrashLog() {
        if (crashLogInstalled) return
        crashLogInstalled = true
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        val file = java.io.File(applicationContext.filesDir, "ds_native_crash.txt")
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                val sw = java.io.StringWriter()
                error.printStackTrace(java.io.PrintWriter(sw))
                val rt = Runtime.getRuntime()
                val usedMb = (rt.totalMemory() - rt.freeMemory()) / 1048576
                file.writeText(
                    "thread=${thread.name} heapUsedMb=$usedMb heapMaxMb=${rt.maxMemory() / 1048576}\n" +
                        sw.toString().take(6000)
                )
            } catch (ignored: Throwable) {
            }
            previous?.uncaughtException(thread, error)
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        installCrashLog()
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        linksMethodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            linksChannel,
        ).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialLink" -> {
                        result.success(initialLink)
                        initialLink = null
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // Back gesture channel for predictive back communication with Flutter
        backGestureMethodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            backGestureChannel
        ).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "onBackStarted" -> {
                        // Flutter acknowledges back gesture started
                        result.success(null)
                    }
                    "onBackProgressed" -> {
                        // Flutter updates animation progress
                        val progress = call.argument<Double>("progress")?.toFloat() ?: 0f
                        val touchX = call.argument<Double>("touchX")?.toFloat() ?: 0f
                        val touchY = call.argument<Double>("touchY")?.toFloat() ?: 0f
                        val swipeEdge = call.argument<Int>("swipeEdge") ?: 0
                        result.success(null)
                    }
                    "onBackCancelled" -> {
                        // Flutter resets animation
                        result.success(null)
                    }
                    "onBackInvoked" -> {
                        // Flutter handles navigation pop
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // Voice search through the system speech recogniser.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, voiceChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listen" -> {
                        if (voiceResult != null) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                            putExtra(
                                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                            )
                            putExtra(
                                RecognizerIntent.EXTRA_LANGUAGE,
                                call.argument<String>("lang") ?: "en-US",
                            )
                            putExtra(
                                RecognizerIntent.EXTRA_PROMPT,
                                call.argument<String>("prompt") ?: "",
                            )
                            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                        }
                        try {
                            voiceResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(i, voiceRequest)
                        } catch (e: Exception) {
                            voiceResult = null
                            result.error("unavailable", "Voice search unavailable", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // "Smooth motion": ask the display for its highest refresh rate (Orion Store does the same)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.darkstore.darkroot/display")
            .setMethodCallHandler { call, result ->
                if (call.method == "setHighRefreshRate") {
                    val on = call.argument<Boolean>("on") ?: true
                    runOnUiThread {
                        try {
                            if (android.os.Build.VERSION.SDK_INT >= 23) {
                                @Suppress("DEPRECATION")
                                val disp = windowManager.defaultDisplay
                                val cur = disp.mode
                                val best = disp.supportedModes
                                    .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                                    .maxByOrNull { it.refreshRate }
                                val lp = window.attributes
                                lp.preferredDisplayModeId = if (on && best != null) best.modeId else 0
                                window.attributes = lp
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, packagesChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledAll" -> {
                        // One call instead of thousands: every installed package with
                        // its version, read off the main thread.
                        Thread {
                            try {
                                val out = HashMap<String, Map<String, Any>>()
                                for (info in packageManager.getInstalledPackages(0)) {
                                    @Suppress("DEPRECATION")
                                    val code = if (android.os.Build.VERSION.SDK_INT >= 28) {
                                        info.longVersionCode.toInt()
                                    } else {
                                        info.versionCode
                                    }
                                    out[info.packageName] = mapOf(
                                        "versionCode" to code,
                                        "versionName" to (info.versionName ?: ""),
                                    )
                                }
                                runOnUiThread { result.success(out) }
                            } catch (e: Exception) {
                                runOnUiThread { result.success(null) }
                            }
                        }.start()
                    }
                    "getVersionCode" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg.isNullOrBlank()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        try {
                            val info = packageManager.getPackageInfo(pkg, 0)
                            @Suppress("DEPRECATION")
                            val code = if (android.os.Build.VERSION.SDK_INT >= 28) {
                                info.longVersionCode.toInt()
                            } else {
                                info.versionCode
                            }
                            result.success(
                                mapOf(
                                    "versionCode" to code,
                                    "versionName" to (info.versionName ?: ""),
                                ),
                            )
                        } catch (e: PackageManager.NameNotFoundException) {
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("err", e.message, null)
                        }
                    }
                    "isInstalled" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg.isNullOrBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            packageManager.getPackageInfo(pkg, 0)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "launchApp" -> {
                        val pkg = call.argument<String>("packageName")
                        if (pkg.isNullOrBlank()) {
                            result.error("bad", "package required", null)
                            return@setMethodCallHandler
                        }
                        val launch = packageManager.getLaunchIntentForPackage(pkg)
                        if (launch != null) {
                            startActivity(launch)
                            result.success(true)
                        } else {
                            result.error("missing", "No launch intent", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // Capture link from the intent that started the activity
        intent?.data?.let { handleUri(it) }
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun registerBackInvokedCallback() {
        if (isBackCallbackRegistered) return

        val dispatcher: OnBackInvokedDispatcher = onBackInvokedDispatcher

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) { // API 33+
            backInvokedCallback = object : OnBackAnimationCallback {
                override fun onBackStarted(backEvent: BackEvent) {
                    backGestureMethodChannel?.invokeMethod("onBackStarted", mapOf(
                        "touchX" to backEvent.touchX,
                        "touchY" to backEvent.touchY,
                        "progress" to backEvent.progress,
                        "swipeEdge" to backEvent.swipeEdge
                    ))
                }

                override fun onBackProgressed(backEvent: BackEvent) {
                    backGestureMethodChannel?.invokeMethod("onBackProgressed", mapOf(
                        "touchX" to backEvent.touchX,
                        "touchY" to backEvent.touchY,
                        "progress" to backEvent.progress,
                        "swipeEdge" to backEvent.swipeEdge
                    ))
                }

                override fun onBackCancelled() {
                    backGestureMethodChannel?.invokeMethod("onBackCancelled", null)
                }

                override fun onBackInvoked() {
                    backGestureMethodChannel?.invokeMethod("onBackInvoked", null)
                }
            }
        } else { // API 31-32
            backInvokedCallback = OnBackInvokedCallback {
                backGestureMethodChannel?.invokeMethod("onBackInvoked", null)
            }
        }

        // High priority like ChatGPT (0xF4240 = 1,000,000)
        dispatcher.registerOnBackInvokedCallback(1_000_000, backInvokedCallback!!)
        isBackCallbackRegistered = true
    }

    private fun unregisterBackInvokedCallback() {
        if (!isBackCallbackRegistered) return

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            onBackInvokedDispatcher.unregisterOnBackInvokedCallback(backInvokedCallback!!)
        }
        isBackCallbackRegistered = false
    }

    override fun onStart() {
        super.onStart()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            registerBackInvokedCallback()
        }
    }

    override fun onStop() {
        super.onStop()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            unregisterBackInvokedCallback()
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == voiceRequest) {
            val r = voiceResult
            voiceResult = null
            if (resultCode == RESULT_OK) {
                val list = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                r?.success(list?.firstOrNull())
            } else {
                r?.success(null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.data?.let { handleUri(it) }
    }

    private fun handleUri(uri: Uri) {
        val s = uri.toString()
        initialLink = s
        linksMethodChannel?.invokeMethod("onLink", s)
    }
}
