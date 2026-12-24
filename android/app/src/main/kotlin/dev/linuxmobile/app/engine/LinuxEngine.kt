package dev.linuxmobile.app.engine

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import dev.linuxmobile.app.service.LinuxSessionService
import java.io.BufferedReader
import java.io.InputStreamReader
import java.util.concurrent.Executors

class LinuxEngine(private val context: Context) {

    private val executor = Executors.newCachedThreadPool()
    private val builder = ProotCommandBuilder(context)
    private val installer = RootfsInstaller(context, builder)

    @Volatile
    private var wmProcess: Process? = null

    @Volatile
    private var activeAppName: String? = null

    fun snapshot(distroId: String): Map<String, Any?> {
        val missing = builder.missingBinaries()
        return mapOf(
            "binariesReady" to missing.isEmpty(),
            "missingBinaries" to missing,
            "x11Installed" to isPackageInstalled(TERMUX_X11_PACKAGE),
            "distroInstalled" to installer.isInstalled(distroId),
            "sessionRunning" to isSessionRunning(),
            "activeAppName" to activeAppName,
            "archAbi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"),
        )
    }

    fun installDistro(
        distroId: String,
        rootfsUrl: String,
        bootstrapScript: String,
        onComplete: (Result<Unit>) -> Unit,
    ) {
        executor.execute {
            try {
                installer.install(distroId, rootfsUrl, bootstrapScript)
                onComplete(Result.success(Unit))
            } catch (t: Throwable) {
                LogBus.progress("error", 0.0, t.message ?: "Install error")
                onComplete(Result.failure(t))
            }
        }
    }

    fun startSession(distroId: String, config: Map<String, Any?>) {
        requireInstalled(distroId)
        stopSession()

        val borderless = (config["borderlessApps"] as? Boolean) ?: true
        val socketPath = ProotCommandBuilder.DBUS_SESSION_SOCKET
        val sessionCmd = if (borderless) "openbox --replace" else "sleep infinity"
        val initCmd = "rm -f $socketPath && dbus-daemon --session --address=unix:path=$socketPath --fork && exec $sessionCmd"

        val pb = builder.buildProcess(
            rootfsDir = installer.distroDir(distroId),
            command = listOf("/bin/sh", "-c", initCmd),
            asRoot = false,
            displayConfig = config,
        )

        val process = pb.start()
        wmProcess = process
        activeAppName = "GNOME Mobile"
        startForegroundService("Arch + GNOME Mobile running")

        executor.execute {
            BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                lines.forEach { LogBus.log("[session] $it") }
            }
            if (wmProcess === process) {
                wmProcess = null
                activeAppName = null
                stopForegroundService()
                LogBus.stateChanged()
            }
        }

        LogBus.log("Started Arch + GNOME Mobile session")
        LogBus.stateChanged()
    }

    fun stopSession() {
        wmProcess?.destroy()
        wmProcess = null
        activeAppName = null
        stopForegroundService()
        LogBus.log("Stopped Linux session")
        LogBus.stateChanged()
    }

    fun launchApp(
        distroId: String,
        appName: String,
        command: String,
        config: Map<String, Any?>,
    ) {
        requireInstalled(distroId)
        val startedNow = !isSessionRunning()
        if (startedNow) {
            startSession(distroId, config)
        }

        executor.execute {
            if (startedNow) {
                waitForDbusSocket()
            }

            val pb = builder.buildProcess(
                rootfsDir = installer.distroDir(distroId),
                command = listOf("/bin/sh", "-c", command),
                asRoot = false,
                displayConfig = config,
            )

            val process = pb.start()
            activeAppName = appName
            LogBus.log("Launched $appName ($command)")
            LogBus.stateChanged()

            BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                lines.forEach { LogBus.log("[$appName] $it") }
            }
        }

        if (isPackageInstalled(TERMUX_X11_PACKAGE)) {
            openX11Display()
        }
    }

    private fun waitForDbusSocket(timeoutMs: Long = 2000L) {
        val socketFile = java.io.File(builder.sharedTmpDir, "dbus-session")
        val deadline = System.currentTimeMillis() + timeoutMs
        while (!socketFile.exists() && System.currentTimeMillis() < deadline) {
            Thread.sleep(100)
        }
    }

    fun openX11Display() {
        val intent = Intent().apply {
            component = ComponentName(
                TERMUX_X11_PACKAGE,
                "$TERMUX_X11_PACKAGE.MainActivity",
            )
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun runShellCommand(distroId: String, command: String) {
        requireInstalled(distroId)
        executor.execute {
            try {
                val pb = builder.buildProcess(
                    rootfsDir = installer.distroDir(distroId),
                    command = listOf("/bin/sh", "-c", command),
                    asRoot = false,
                )
                val process = pb.start()
                BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                    lines.forEach { LogBus.log(it) }
                }
                val code = process.waitFor()
                if (code != 0) {
                    LogBus.log("[exit $code]")
                }
            } catch (t: Throwable) {
                LogBus.log("[error] ${t.message}")
            }
        }
    }

    fun removeDistro(distroId: String) {
        stopSession()
        installer.remove(distroId)
    }

    private fun isSessionRunning(): Boolean {
        val process = wmProcess ?: return false
        return process.isAlive
    }

    private fun requireInstalled(distroId: String) {
        if (!installer.isInstalled(distroId)) {
            throw IllegalStateException("Arch Linux is not installed yet")
        }
        val missing = builder.missingBinaries()
        if (missing.isNotEmpty()) {
            throw IllegalStateException("Missing ARM64 binaries: ${missing.joinToString(", ")}")
        }
    }

    private fun isPackageInstalled(packageName: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getPackageInfo(packageName, 0)
            }
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    private fun startForegroundService(status: String) {
        val intent = Intent(context, LinuxSessionService::class.java).apply {
            action = LinuxSessionService.ACTION_START
            putExtra(LinuxSessionService.EXTRA_STATUS, status)
        }
        context.startForegroundService(intent)
    }

    private fun stopForegroundService() {
        val intent = Intent(context, LinuxSessionService::class.java).apply {
            action = LinuxSessionService.ACTION_STOP
        }
        context.startService(intent)
    }

    companion object {
        private const val TERMUX_X11_PACKAGE = "com.termux.x11"
    }
}
