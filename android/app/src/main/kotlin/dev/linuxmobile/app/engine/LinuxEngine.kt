package dev.linuxmobile.app.engine

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import dev.linuxmobile.app.InstallResultReceiver
import dev.linuxmobile.app.service.LinuxSessionService
import java.io.BufferedReader
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import org.json.JSONObject

class LinuxEngine private constructor(private val context: Context) {

    private val executor = Executors.newCachedThreadPool()
    private val builder = ProotCommandBuilder(context)
    private val statsCollector = SystemStatsCollector(context)
    private val installer = RootfsInstaller(context, builder) { stage, value, message ->
        installStage = stage
        installProgress = value
        installMessage = message
    }

    @Volatile
    private var wmProcess: Process? = null

    @Volatile
    private var x11ServerProcess: Process? = null

    private val childProcesses = java.util.Collections.synchronizedSet(
        mutableSetOf<Process>(),
    )

    @Volatile
    private var activeAppName: String? = null

    @Volatile
    private var installInProgress: Boolean = false

    @Volatile
    private var installStage: String? = null

    @Volatile
    private var installProgress: Double = 0.0

    @Volatile
    private var installMessage: String? = null

    fun getSystemStatsAsync(distroId: String, onResult: (Map<String, Any?>) -> Unit) {
        executor.execute {
            val stats = statsCollector.collect(
                sessionRunning = isSessionRunning(),
                activeAppName = activeAppName,
                distroInstalled = installer.isInstalled(distroId),
            )
            onResult(stats)
        }
    }

    fun uninstallApp() {
        val intent = Intent(
            Intent.ACTION_DELETE,
            Uri.parse("package:${context.packageName}"),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun snapshot(distroId: String): Map<String, Any?> {
        val missing = builder.missingBinaries()
        val inProgress = installInProgress
        return mapOf(
            "binariesReady" to missing.isEmpty(),
            "missingBinaries" to missing,
            "x11Installed" to isPackageInstalled(TERMUX_X11_PACKAGE),
            "distroInstalled" to installer.isInstalled(distroId),
            "installInProgress" to inProgress,
            "installResumable" to installer.hasPartialInstall(distroId),
            "rootfsExtracted" to installer.isExtracted(distroId),
            "installStage" to if (inProgress) installStage else null,
            "installProgress" to if (inProgress) installProgress else 0.0,
            "installMessage" to if (inProgress) installMessage else null,
            "sessionRunning" to isSessionRunning(),
            "activeAppName" to activeAppName,
            "archAbi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"),
        )
    }

    fun installDistro(
        distroId: String,
        rootfsUrl: String,
        bootstrapAsset: String,
        onComplete: (Result<Unit>) -> Unit,
    ) {
        val label = when {
            distroId.startsWith("debian") -> "Debian + GNOME Mobile"
            distroId.startsWith("ubuntu") -> "Ubuntu + GNOME Mobile"
            distroId.startsWith("fedora") -> "Fedora + GNOME Mobile"
            else -> "Arch Linux + GNOME Mobile"
        }
        if (installer.isInstalled(distroId)) {
            LogBus.log("$label is already installed")
            LogBus.progress("ready", 1.0, "$label already installed")
            onComplete(Result.success(Unit))
            return
        }
        synchronized(this) {
            if (installInProgress) {
                onComplete(Result.failure(IllegalStateException("Installation already in progress")))
                return
            }
            installInProgress = true
        }
        installStage = "downloading"
        installProgress = 0.0
        installMessage = "Preparing $label installation..."
        startForegroundService("Installing $label...")
        executor.execute {
            var outcome: Result<Unit> = Result.success(Unit)
            try {
                installer.install(distroId, rootfsUrl, bootstrapAsset)
            } catch (t: Throwable) {
                val message = t.message ?: "Install error"
                LogBus.log("[error] $message")
                LogBus.progress("error", 0.0, message)
                outcome = Result.failure(t)
            } finally {
                statsCollector.invalidateStorageSizes()
                if (!isSessionRunning()) stopForegroundService()
                installInProgress = false
                installStage = null
                installProgress = 0.0
                installMessage = null
                LogBus.stateChanged()
            }
            onComplete(outcome)
        }
    }

    fun startSessionAsync(
        distroId: String,
        config: Map<String, Any?>,
        onComplete: (Result<Unit>) -> Unit,
    ) {
        executor.execute {
            val outcome = runCatching { startSession(distroId, config) }
            onComplete(outcome)
        }
    }

    fun startSession(distroId: String, config: Map<String, Any?>) {
        requireInstalled(distroId)
        stopSession()

        applyPointerPrefs(config)
        disableXfceCompositing(installer.distroDir(distroId))

        val x11Socket = File(builder.sharedTmpDir, ".X11-unix/X0")
        if (isPackageInstalled(TERMUX_X11_PACKAGE) && !isX11ServerAlive()) {
            startX11Server(distroId)
            waitForFile(x11Socket, timeoutMs = 5000L)
        }

        val borderless = (config["borderlessApps"] as? Boolean) ?: true
        val audioEnabled = (config["audioEnabled"] as? Boolean) ?: true
        val requestedDe = (config["desktopEnvironment"] as? String) ?: "xfce4"
        val socketPath = ProotCommandBuilder.DBUS_SESSION_SOCKET
        val rootfsDir = installer.distroDir(distroId)
        val hasXfce = File(rootfsDir, "usr/bin/startxfce4").exists()
        val hasKde = File(rootfsDir, "usr/bin/startplasma-x11").exists()
        val hasGnome = File(rootfsDir, "usr/bin/gnome-session").exists()
        val sessionCmd = when (requestedDe) {
            "kde" -> {
                if (hasKde) {
                    "startplasma-x11"
                } else {
                    LogBus.log(
                        "[de] KDE Plasma not installed yet — falling back. Install via Console: " +
                            installHint(distroId, "kde"),
                    )
                    if (hasXfce) "startxfce4" else "openbox --replace"
                }
            }
            "gnome" -> {
                if (hasGnome) {
                    "gnome-session"
                } else {
                    LogBus.log(
                        "[de] GNOME Shell not installed yet — falling back. Install via Console: " +
                            installHint(distroId, "gnome"),
                    )
                    if (hasXfce) "startxfce4" else "openbox --replace"
                }
            }
            "openbox" -> if (borderless) "openbox --replace" else "sleep infinity"
            else -> {
                if (hasXfce) {
                    "startxfce4"
                } else {
                    LogBus.log(
                        "[de] XFCE4 not installed yet — falling back. Install via Console: " +
                            installHint(distroId, "xfce4"),
                    )
                    "openbox --replace"
                }
            }
        }
        val audioCmd = if (audioEnabled) {
            "pulseaudio --daemonize=yes --exit-idle-time=-1 >/dev/null 2>&1 || true; "
        } else {
            ""
        }
        val initCmd =
            "rm -f $socketPath && dbus-daemon --session --address=unix:path=$socketPath --fork && " +
                "${audioCmd}xsetroot -solid '#1E1E2E' >/dev/null 2>&1 || true; " +
                "exec $sessionCmd"

        val pb = builder.buildProcess(
            rootfsDir = installer.distroDir(distroId),
            command = listOf("/bin/sh", "-c", initCmd),
            asRoot = false,
            displayConfig = config,
        )

        val process = pb.start()
        wmProcess = process
        childProcesses.add(process)
        val label = when {
            distroId.startsWith("debian") -> "Debian + GNOME Mobile"
            distroId.startsWith("ubuntu") -> "Ubuntu + GNOME Mobile"
            distroId.startsWith("fedora") -> "Fedora + GNOME Mobile"
            else -> "Arch + GNOME Mobile"
        }
        activeAppName = "GNOME Mobile"
        startForegroundService("$label running")

        executor.execute {
            BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                lines.forEach { LogBus.log("[session] $it") }
            }
            childProcesses.remove(process)
            if (wmProcess === process) {
                wmProcess = null
                activeAppName = null
                stopForegroundService()
                LogBus.stateChanged()
            }
        }

        LogBus.log("Started $label session")
        LogBus.stateChanged()
    }

    fun stopSession() {
        val processes = synchronized(childProcesses) { childProcesses.toList() }
        processes.forEach { proc ->
            runCatching { proc.destroy() }
        }
        processes.forEach { proc ->
            runCatching {
                if (proc.isAlive) proc.destroyForcibly()
            }
        }
        childProcesses.clear()
        runCatching { x11ServerProcess?.destroyForcibly() }
        x11ServerProcess = null
        runCatching { File(builder.sharedTmpDir, ".X11-unix/X0").delete() }
        wmProcess = null
        activeAppName = null
        stopForegroundService()
        LogBus.log("Stopped Linux session")
        LogBus.stateChanged()
    }

    private fun isX11ServerAlive(): Boolean = x11ServerProcess?.isAlive == true

    private fun startX11Server(distroId: String) {
        try {
            val x11Dir = File(builder.sharedTmpDir, ".X11-unix").apply { mkdirs() }
            File(x11Dir, "X0").delete()
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getApplicationInfo(
                    TERMUX_X11_PACKAGE,
                    PackageManager.ApplicationInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getApplicationInfo(TERMUX_X11_PACKAGE, 0)
            }
            val apkPath = appInfo.sourceDir
            val xkbDir = File(installer.distroDir(distroId), "usr/share/X11/xkb")
            val pb = ProcessBuilder(
                "/system/bin/app_process",
                "/",
                "--nice-name=termux-x11",
                "$TERMUX_X11_PACKAGE.CmdEntryPoint",
                ":0",
                "-ac",
            )
            pb.redirectErrorStream(true)
            pb.environment()["CLASSPATH"] = apkPath
            pb.environment()["TMPDIR"] = builder.sharedTmpDir.absolutePath
            pb.environment()["HOME"] = context.filesDir.absolutePath
            if (xkbDir.exists()) {
                pb.environment()["XKB_CONFIG_ROOT"] = xkbDir.absolutePath
            }
            val process = pb.start()
            x11ServerProcess = process
            childProcesses.add(process)
            LogBus.log("Started embedded Termux:X11 server (:0, Unix socket)")
            executor.execute {
                BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                    lines.forEach { LogBus.log("[x11] $it") }
                }
                childProcesses.remove(process)
                if (x11ServerProcess === process) {
                    x11ServerProcess = null
                }
            }
        } catch (t: Throwable) {
            LogBus.log("[x11] Could not auto-start X11 server: ${t.message}")
        }
    }

    private fun waitForFile(file: File, timeoutMs: Long) {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            if (file.exists()) {
                LogBus.log("[x11] Socket ready: ${file.name}")
                return
            }
            if (!isX11ServerAlive()) {
                LogBus.log("[x11] Server exited before creating socket")
                return
            }
            Thread.sleep(150)
        }
        LogBus.log("[x11] Timed out waiting for X11 socket ${file.name}")
    }

    private fun killOtherAppProcesses() {
        val myPid = android.os.Process.myPid()
        val myUid = android.os.Process.myUid()
        try {
            val entries = File("/proc").list() ?: return
            for (entry in entries) {
                if (!entry.all { it.isDigit() }) continue
                val pid = entry.toIntOrNull() ?: continue
                if (pid == myPid) continue
                val uid = readProcessUid(pid) ?: continue
                if (uid == myUid) {
                    runCatching { android.os.Process.killProcess(pid) }
                }
            }
        } catch (_: Throwable) {
        }
    }

    private fun readProcessUid(pid: Int): Int? {
        return try {
            var uid: Int? = null
            File("/proc/$pid/status").forEachLine { line ->
                if (uid == null && line.startsWith("Uid:")) {
                    uid = line.substringAfter("Uid:").trim()
                        .split(Regex("\\s+")).firstOrNull()?.toIntOrNull()
                }
            }
            uid
        } catch (_: Throwable) {
            null
        }
    }

    fun shutdown() {
        stopSession()
        installer.cancel()
        installInProgress = false
        installStage = null
        installProgress = 0.0
        installMessage = null
        LogBus.stateChanged()
    }

    fun launchApp(
        distroId: String,
        appName: String,
        command: String,
        config: Map<String, Any?>,
    ) {
        requireInstalled(distroId)
        applyPointerPrefs(config)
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
            childProcesses.add(process)
            activeAppName = appName
            LogBus.log("Launched $appName ($command)")
            LogBus.stateChanged()

            BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                lines.forEach { LogBus.log("[$appName] $it") }
            }
            childProcesses.remove(process)
            if (activeAppName == appName) {
                activeAppName = null
                LogBus.stateChanged()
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

    fun applyPointerPrefs(config: Map<String, Any?>) {
        val touchMode = if ((config["touchMode"] as? String) == "trackpad") "1" else "3"
        val mouseHelper = (config["mouseHelper"] as? Boolean) ?: false
        val tapToMove = (config["tapToMove"] as? Boolean) ?: true
        val invertScrolling = (config["invertScrolling"] as? Boolean) ?: false
        val pointerCapture = (config["pointerCapture"] as? Boolean) ?: false
        val scaleTouchpad = (config["scaleTouchpad"] as? Boolean) ?: true
        val intent = Intent(TERMUX_X11_CHANGE_PREF).apply {
            setPackage(TERMUX_X11_PACKAGE)
            addFlags(Intent.FLAG_INCLUDE_STOPPED_PACKAGES)
            putExtra("touchMode", touchMode)
            putExtra("showMouseHelper", mouseHelper.toString())
            putExtra("tapToMove", tapToMove.toString())
            putExtra("invertScrolling", invertScrolling.toString())
            putExtra("pointerCapture", pointerCapture.toString())
            putExtra("scaleTouchpad", scaleTouchpad.toString())
            putExtra("displayResolutionMode", "scaled")
            putExtra("fullscreen", "true")
            putExtra("forceOrientation", "auto")
        }
        context.sendBroadcast(intent)
    }

    private fun disableXfceCompositing(rootfsDir: File) {
        try {
            val xfwmFile = File(
                rootfsDir,
                "home/mobile/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml",
            )
            xfwmFile.parentFile?.mkdirs()
            if (!xfwmFile.exists()) {
                xfwmFile.writeText(
                    """<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="use_compositing" type="bool" value="false"/>
    <property name="vblank_mode" type="string" value="off"/>
    <property name="box_move" type="bool" value="true"/>
    <property name="box_resize" type="bool" value="true"/>
  </property>
</channel>
""",
                )
            }
        } catch (_: Throwable) {
        }
    }

    fun openX11Install() {
        val intent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse(TERMUX_X11_RELEASES_URL),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun openBatterySettings() {
        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun installTermuxX11(): String {
        if (isPackageInstalled(TERMUX_X11_PACKAGE)) return "already"
        if (!context.packageManager.canRequestPackageInstalls()) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            return "permission"
        }
        startForegroundService("Downloading Termux:X11...")
        executor.execute { downloadAndInstallX11() }
        return "started"
    }

    private fun downloadAndInstallX11() {
        try {
            reportX11Progress(0.0, "Fetching latest Termux:X11 release...")
            val apkUrl = fetchLatestX11ApkUrl()
            if (apkUrl == null) {
                reportX11Progress(0.0, "Could not find a Termux:X11 APK release")
                return
            }
            val apkFile = File(context.cacheDir, "termux-x11.apk")
            if (apkFile.exists()) apkFile.delete()
            downloadX11Apk(apkUrl, apkFile)
            installX11Apk(apkFile)
            apkFile.delete()
        } catch (t: Throwable) {
            LogBus.log("Termux:X11 install error: ${t.message}")
            reportX11Progress(0.0, "Termux:X11 install failed: ${t.message}")
        } finally {
            if (!isSessionRunning()) stopForegroundService()
        }
    }

    private fun reportX11Progress(ratio: Double, message: String) {
        LogBus.progress("x11", ratio, message)
        LinuxSessionService.updateStatus(context, message, ratio)
    }

    private fun fetchLatestX11ApkUrl(): String? {
        val connection = (URL(TERMUX_X11_RELEASE_API).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 15_000
            setRequestProperty("User-Agent", "LinuxMobile/1.0")
            setRequestProperty("Accept", "application/vnd.github+json")
        }
        try {
            if (connection.responseCode !in 200..299) {
                LogBus.log("Termux:X11 release request failed with HTTP ${connection.responseCode}")
                return null
            }
            val body = connection.inputStream.bufferedReader().use { it.readText() }
            val assets = JSONObject(body).getJSONArray("assets")
            var fallback: String? = null
            for (i in 0 until assets.length()) {
                val asset = assets.getJSONObject(i)
                val name = asset.optString("name")
                val url = asset.optString("browser_download_url")
                if (!name.endsWith(".apk") || url.isEmpty()) continue
                if (name.contains("default-release")) return url
                if (fallback == null) fallback = url
            }
            return fallback
        } finally {
            connection.disconnect()
        }
    }

    private fun downloadX11Apk(urlString: String, destination: File) {
        val connection = (URL(urlString).openConnection() as HttpURLConnection).apply {
            connectTimeout = 20_000
            readTimeout = 30_000
            instanceFollowRedirects = true
            setRequestProperty("User-Agent", "LinuxMobile/1.0")
        }
        try {
            if (connection.responseCode !in 200..299) {
                throw IllegalStateException("Download failed with HTTP ${connection.responseCode}")
            }
            val totalBytes = connection.contentLengthLong
            var downloaded = 0L
            var lastReport = 0L
            val startTimeMs = System.currentTimeMillis()
            connection.inputStream.use { input ->
                FileOutputStream(destination).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        output.write(buffer, 0, read)
                        downloaded += read
                        val now = System.currentTimeMillis()
                        if (now - lastReport >= 350) {
                            lastReport = now
                            val ratio = if (totalBytes > 0L) {
                                (downloaded.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
                            } else {
                                0.0
                            }
                            val downloadedMb = downloaded / (1024.0 * 1024.0)
                            val elapsedSec = ((now - startTimeMs) / 1000.0).coerceAtLeast(0.5)
                            val speedMb = (downloaded / elapsedSec) / (1024.0 * 1024.0)
                            val label = if (totalBytes > 0L) {
                                val totalMb = totalBytes / (1024.0 * 1024.0)
                                String.format(
                                    java.util.Locale.US,
                                    "Termux:X11 %.0f%% · %.1f/%.1f MB · %.1f MB/s",
                                    ratio * 100.0,
                                    downloadedMb,
                                    totalMb,
                                    speedMb,
                                )
                            } else {
                                String.format(
                                    java.util.Locale.US,
                                    "Termux:X11 %.1f MB · %.1f MB/s",
                                    downloadedMb,
                                    speedMb,
                                )
                            }
                            reportX11Progress(ratio, label)
                        }
                    }
                }
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun installX11Apk(apkFile: File) {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL,
        ).apply {
            setSize(apkFile.length())
        }
        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)
        try {
            session.openWrite("termux-x11.apk", 0, apkFile.length()).use { output ->
                FileInputStream(apkFile).use { input -> input.copyTo(output) }
                session.fsync(output)
            }
            val resultIntent = Intent(context, InstallResultReceiver::class.java).apply {
                action = ACTION_INSTALL_RESULT
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val pendingIntent = PendingIntent.getBroadcast(context, sessionId, resultIntent, flags)
            session.commit(pendingIntent.intentSender)
            reportX11Progress(1.0, "Opening Termux:X11 installer...")
        } finally {
            session.close()
        }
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
                childProcesses.add(process)
                try {
                    BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
                        lines.forEach { LogBus.log(it) }
                    }
                    val code = process.waitFor()
                    if (code != 0) {
                        LogBus.log("[exit $code]")
                    }
                } finally {
                    childProcesses.remove(process)
                }
            } catch (t: Throwable) {
                LogBus.log("[error] ${t.message}")
            }
        }
    }

    fun removeDistro(distroId: String) {
        stopSession()
        installer.remove(distroId)
        statsCollector.invalidateStorageSizes()
    }

    private fun installHint(distroId: String, de: String): String = when {
        distroId.startsWith("fedora") -> when (de) {
            "kde" -> "sudo dnf install -y plasma-desktop"
            "gnome" -> "sudo dnf install -y gnome-shell gnome-session"
            else -> "sudo dnf install -y xfce4-session xfce4-panel xfdesktop xfwm4 xfce4-terminal"
        }
        distroId.startsWith("arch") -> when (de) {
            "kde" -> "sudo pacman -S --noconfirm plasma-desktop konsole"
            "gnome" -> "sudo pacman -S --noconfirm gnome-shell gnome-session"
            else -> "sudo pacman -S --noconfirm xfce4 xfce4-terminal"
        }
        else -> when (de) {
            "kde" -> "sudo apt-get update && sudo apt-get install -y --no-install-recommends kde-plasma-desktop konsole"
            "gnome" -> "sudo apt-get update && sudo apt-get install -y --no-install-recommends gnome-core"
            else -> "sudo apt-get update && sudo apt-get install -y --no-install-recommends xfce4 xfce4-terminal"
        }
    }

    private fun isSessionRunning(): Boolean {
        val process = wmProcess ?: return false
        return process.isAlive
    }

    private fun requireInstalled(distroId: String) {
        if (!installer.isInstalled(distroId)) {
            val name = when {
                distroId.startsWith("debian") -> "Debian"
                distroId.startsWith("ubuntu") -> "Ubuntu"
                distroId.startsWith("fedora") -> "Fedora"
                else -> "Arch Linux"
            }
            throw IllegalStateException("$name is not installed yet")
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
        context.stopService(Intent(context, LinuxSessionService::class.java))
    }

    companion object {
        @Volatile
        private var instance: LinuxEngine? = null

        fun getInstance(context: Context): LinuxEngine {
            return instance ?: synchronized(this) {
                instance ?: LinuxEngine(context.applicationContext).also { instance = it }
            }
        }

        private const val TERMUX_X11_PACKAGE = "com.termux.x11"
        private const val TERMUX_X11_CHANGE_PREF = "com.termux.x11.CHANGE_PREFERENCE"
        private const val TERMUX_X11_RELEASES_URL =
            "https://github.com/termux/termux-x11/releases"
        private const val TERMUX_X11_RELEASE_API =
            "https://api.github.com/repos/termux/termux-x11/releases/latest"
        private const val ACTION_INSTALL_RESULT = "dev.linuxmobile.app.INSTALL_RESULT"
    }
}
