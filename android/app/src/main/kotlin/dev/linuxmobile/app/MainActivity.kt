package dev.linuxmobile.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import dev.linuxmobile.app.engine.LinuxEngine
import dev.linuxmobile.app.engine.LogBus
import dev.linuxmobile.app.service.LinuxSessionService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var engine: LinuxEngine
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureEdgeToEdgeWindow()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
        }
    }

    @Suppress("DEPRECATION")
    private fun configureEdgeToEdgeWindow() {
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        } else {
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                )
        }
    }

    override fun onDestroy() {
        if (isFinishing) {
            runCatching { LinuxEngine.getInstance(applicationContext).shutdown() }
            stopService(Intent(this, LinuxSessionService::class.java))
        }
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = LinuxEngine.getInstance(applicationContext)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.linuxmobile.app/logs",
        ).setStreamHandler(LogBus)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.linuxmobile.app/engine",
        ).setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getRuntimeSnapshot" -> {
                    val distroId = call.argument<String>("distroId") ?: "debian-gnome"
                    result.success(engine.snapshot(distroId))
                }
                "getSystemStats" -> {
                    val distroId = call.argument<String>("distroId") ?: "debian-gnome"
                    engine.getSystemStatsAsync(distroId) { stats ->
                        mainHandler.post {
                            runCatching { result.success(stats) }
                        }
                    }
                }
                "uninstallApp" -> {
                    engine.uninstallApp()
                    result.success(null)
                }
                "installDistro" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val rootfsUrl = call.argument<String>("rootfsUrl")!!
                    val bootstrapAsset = call.argument<String>("bootstrapAsset")!!
                    engine.installDistro(distroId, rootfsUrl, bootstrapAsset) { outcome ->
                        mainHandler.post {
                            runCatching {
                                outcome.fold(
                                    onSuccess = { result.success(null) },
                                    onFailure = { result.error("INSTALL_ERROR", it.message, null) },
                                )
                            }
                        }
                    }
                }
                "startSession" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                    engine.startSessionAsync(distroId, config) { outcome ->
                        mainHandler.post {
                            runCatching {
                                outcome.fold(
                                    onSuccess = { result.success(null) },
                                    onFailure = { result.error("SESSION_ERROR", it.message, null) },
                                )
                            }
                        }
                    }
                }
                "stopSession" -> {
                    engine.stopSession()
                    result.success(null)
                }
                "launchApp" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val appName = call.argument<String>("appName")!!
                    val command = call.argument<String>("command")!!
                    val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                    engine.launchApp(distroId, appName, command, config)
                    result.success(null)
                }
                "openX11Display" -> {
                    engine.openX11Display()
                    result.success(null)
                }
                "openX11Install" -> {
                    engine.openX11Install()
                    result.success(null)
                }
                "installTermuxX11" -> {
                    result.success(engine.installTermuxX11())
                }
                "openBatterySettings" -> {
                    engine.openBatterySettings()
                    result.success(null)
                }
                "applyPointerPrefs" -> {
                    val config = call.argument<Map<String, Any?>>("config") ?: emptyMap()
                    engine.applyPointerPrefs(config)
                    result.success(null)
                }
                "runShellCommand" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val command = call.argument<String>("command")!!
                    engine.runShellCommand(distroId, command)
                    result.success(null)
                }
                "removeDistro" -> {
                    val distroId = call.argument<String>("distroId")!!
                    engine.removeDistro(distroId)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (t: Throwable) {
            result.error("ENGINE_ERROR", t.message, null)
        }
    }
}
