package dev.linuxmobile.app

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import dev.linuxmobile.app.engine.LinuxEngine
import dev.linuxmobile.app.engine.LogBus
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
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                )
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
        }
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
                    val distroId = call.argument<String>("distroId") ?: "arch-gnome"
                    result.success(engine.snapshot(distroId))
                }
                "installDistro" -> {
                    val distroId = call.argument<String>("distroId")!!
                    val rootfsUrl = call.argument<String>("rootfsUrl")!!
                    val bootstrapScript = call.argument<String>("bootstrapScript")!!
                    engine.installDistro(distroId, rootfsUrl, bootstrapScript) { outcome ->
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
                    engine.startSession(distroId, config)
                    result.success(null)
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
                "setTouchMode" -> {
                    engine.setTouchMode(call.argument<String>("mode") ?: "direct")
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
