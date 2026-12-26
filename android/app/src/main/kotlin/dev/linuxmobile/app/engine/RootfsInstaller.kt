package dev.linuxmobile.app.engine

import android.content.Context
import android.net.ConnectivityManager
import android.os.StatFs
import dev.linuxmobile.app.service.LinuxSessionService
import java.io.BufferedInputStream
import java.io.BufferedReader
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStreamReader
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference
import org.json.JSONObject

class RootfsInstaller(
    private val context: Context,
    private val builder: ProotCommandBuilder,
    private val onProgress: ((String, Double, String) -> Unit)? = null,
) {

    @Volatile
    private var cancelled = false

    @Volatile
    private var activeProcess: Process? = null

    @Volatile
    private var activeConnection: HttpURLConnection? = null

    fun cancel() {
        cancelled = true
        activeProcess?.destroy()
        activeConnection?.disconnect()
    }

    private fun ensureNotCancelled() {
        if (cancelled) throw IllegalStateException("Installation cancelled")
    }

    fun distroDir(distroId: String): File = File(context.filesDir, "distros/$distroId")

    fun markerFile(distroId: String): File = File(distroDir(distroId), ".installed")

    fun isInstalled(distroId: String): Boolean = markerFile(distroId).exists()

    fun isExtracted(distroId: String): Boolean {
        val dir = distroDir(distroId)
        return File(dir, ".extracted").exists() &&
            File(dir, "usr").exists() &&
            File(dir, "etc").exists()
    }

    fun hasPartialInstall(distroId: String): Boolean {
        if (isInstalled(distroId)) return false
        val downloadsDir = File(context.filesDir, "downloads")
        val archiveGz = File(downloadsDir, "$distroId-rootfs.tar.gz")
        val archiveXz = File(downloadsDir, "$distroId-rootfs.tar.xz")
        val partGz = File(downloadsDir, "$distroId-rootfs.tar.gz.part")
        val partXz = File(downloadsDir, "$distroId-rootfs.tar.xz.part")
        val dir = distroDir(distroId)
        return archiveGz.exists() ||
            archiveXz.exists() ||
            partGz.exists() ||
            partXz.exists() ||
            (dir.exists() && dir.listFiles()?.isNotEmpty() == true)
    }

    private fun isArch(distroId: String): Boolean = distroId.startsWith("arch")

    private fun displayName(distroId: String): String = when {
        distroId.startsWith("debian") -> "Debian + GNOME Mobile"
        distroId.startsWith("ubuntu") -> "Ubuntu + GNOME Mobile"
        distroId.startsWith("fedora") -> "Fedora + GNOME Mobile"
        else -> "Arch Linux + GNOME Mobile"
    }

    private fun resolveRootfsUrl(rawUrl: String): String {
        if (!rawUrl.endsWith("/")) return rawUrl
        val connection = (URL(rawUrl).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 15_000
            instanceFollowRedirects = true
            setRequestProperty("User-Agent", "LinuxMobile/1.0")
        }
        return try {
            if (connection.responseCode !in 200..299) {
                throw IllegalStateException("Could not list rootfs versions (HTTP ${connection.responseCode})")
            }
            val html = connection.inputStream.bufferedReader().use { it.readText() }
            val latest = Regex("""\d{8}_\d{2}:\d{2}""")
                .findAll(html)
                .map { it.value }
                .distinct()
                .sorted()
                .lastOrNull()
                ?: throw IllegalStateException("No Debian ARM64 rootfs snapshot found")
            "${rawUrl}${latest}/rootfs.tar.xz"
        } finally {
            connection.disconnect()
        }
    }

    fun install(distroId: String, rootfsUrl: String, bootstrapAsset: String) {
        val label = displayName(distroId)
        if (isInstalled(distroId)) {
            LogBus.log("$label is already installed")
            LogBus.progress("ready", 1.0, "$label already installed")
            LogBus.stateChanged()
            return
        }
        cancelled = false

        val missing = builder.missingBinaries()
        if (missing.isNotEmpty()) {
            throw IllegalStateException("Missing ARM64 binaries: ${missing.joinToString(", ")}")
        }

        val bootstrapScript = context.assets.open(bootstrapAsset).bufferedReader().use {
            it.readText()
        }

        val targetDir = distroDir(distroId)
        val downloadsDir = File(context.filesDir, "downloads").apply { mkdirs() }
        val isXz = rootfsUrl.endsWith(".tar.xz") || rootfsUrl.endsWith("/")
        val ext = if (isXz) "tar.xz" else "tar.gz"
        val archiveFile = File(downloadsDir, "$distroId-rootfs.$ext")
        val extractedMarker = File(targetDir, ".extracted")
        val alreadyExtracted = targetDir.exists() &&
            extractedMarker.exists() &&
            File(targetDir, "usr").exists() &&
            File(targetDir, "etc").exists()

        if (!alreadyExtracted) {
            if (targetDir.exists() && targetDir.listFiles()?.isNotEmpty() == true) {
                LogBus.log("Previous extraction was interrupted — restarting from cached archive")
            }
            if (targetDir.exists()) {
                targetDir.deleteRecursively()
            }
            targetDir.mkdirs()

            val cachedArchiveValid = archiveFile.exists() &&
                archiveFile.length() > 0L &&
                if (isXz) looksLikeXz(archiveFile) else looksLikeGzip(archiveFile)
            if (!cachedArchiveValid) {
                if (archiveFile.exists()) archiveFile.delete()
                val resolvedUrl = resolveRootfsUrl(rootfsUrl)
                downloadArchive(resolvedUrl, archiveFile, label)
            } else {
                val sizeMb = archiveFile.length() / (1024.0 * 1024.0)
                LogBus.log(
                    String.format(
                        java.util.Locale.US,
                        "Cached rootfs archive verified (%.1f MB) — skipping download",
                        sizeMb,
                    ),
                )
            }
            ensureStorageForExtraction(archiveFile)
            try {
                extractArchive(archiveFile, targetDir, isXz)
            } catch (t: Throwable) {
                if (!cancelled) {
                    LogBus.log(
                        "Extraction failed — clearing cached archive so the next attempt downloads fresh",
                    )
                    archiveFile.delete()
                }
                throw t
            }
            extractedMarker.writeText("ok\n")
        } else {
            LogBus.log("Resuming existing extracted rootfs")
            reportProgress("extracting", EXTRACT_END, "Rootfs already extracted")
        }
        ensureNotCancelled()

        configureBaseFiles(targetDir)
        ensureNotCancelled()
        var bootstrapAttempt = 0
        while (true) {
            bootstrapAttempt++
            ensureNotCancelled()
            try {
                if (isArch(distroId)) {
                    configureMirrorlist(targetDir)
                }
                runBootstrap(targetDir, bootstrapScript, distroId)
                break
            } catch (e: Throwable) {
                if (cancelled) throw e
                if (bootstrapAttempt >= 2) throw e
                LogBus.log(
                    "Setup attempt $bootstrapAttempt failed — retrying...",
                )
                reportProgress(
                    "bootstrapping",
                    BOOTSTRAP_PROGRESS,
                    "Setup failed — retrying...",
                )
            }
        }
        ensureNotCancelled()

        markerFile(distroId).writeText("ok\n")
        extractedMarker.delete()
        archiveFile.delete()
        reportProgress("ready", 1.0, "$label ready")
        LogBus.stateChanged()
    }

    fun remove(distroId: String) {
        distroDir(distroId).deleteRecursively()
        LogBus.log("Removed $distroId rootfs")
        LogBus.stateChanged()
    }

    private fun downloadArchive(urlString: String, destination: File, labelName: String) {
        val partFile = File(destination.parentFile, "${destination.name}.part")
        val maxAttempts = 5
        var lastOverall = DOWNLOAD_START

        for (attempt in 1..maxAttempts) {
            ensureNotCancelled()
            try {
                val existingBytes = if (partFile.exists()) partFile.length() else 0L
                if (attempt == 1 && existingBytes > 0L) {
                    val resumeMb = existingBytes / (1024.0 * 1024.0)
                    LogBus.log(
                        String.format(
                            java.util.Locale.US,
                            "Resuming download from %.1f MB...",
                            resumeMb,
                        ),
                    )
                } else if (attempt == 1) {
                    reportProgress("downloading", 0.02, "Downloading $labelName rootfs...")
                    LogBus.log("GET $urlString")
                }

                var currentUrl = urlString
                var connection: HttpURLConnection
                var redirects = 0

                while (true) {
                    connection = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                        connectTimeout = 15_000
                        readTimeout = 15_000
                        instanceFollowRedirects = false
                        if (existingBytes > 0L) {
                            setRequestProperty("Range", "bytes=$existingBytes-")
                        }
                    }
                    val code = connection.responseCode
                    if (code in 300..399) {
                        val location = connection.getHeaderField("Location")
                            ?: throw IllegalStateException("Redirect missing Location header")
                        connection.disconnect()
                        currentUrl = URL(URL(currentUrl), location).toString()
                        redirects++
                        if (redirects > 5) throw IllegalStateException("Too many redirects")
                    } else {
                        break
                    }
                }

                val responseCode = connection.responseCode
                if (responseCode == 416) {
                    connection.disconnect()
                    partFile.delete()
                    throw java.io.IOException("Download range not satisfiable — restarting from zero")
                }

                if (responseCode !in 200..299) {
                    connection.disconnect()
                    throw IllegalStateException("Download failed with HTTP $responseCode")
                }

                val isResumed = responseCode == HttpURLConnection.HTTP_PARTIAL && existingBytes > 0L
                val startOffset = if (isResumed) existingBytes else 0L
                val contentLength = connection.contentLengthLong
                val totalBytes = if (contentLength > 0L) startOffset + contentLength else -1L
                var downloaded = startOffset
                val startTimeMs = System.currentTimeMillis()
                activeConnection = connection

                BufferedInputStream(connection.inputStream).use { input ->
                    FileOutputStream(partFile, isResumed).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var lastReport = 0L
                        while (true) {
                            ensureNotCancelled()
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                            downloaded += read
                            val now = System.currentTimeMillis()
                            if (now - lastReport >= 350) {
                                lastReport = now
                                val ratio = if (totalBytes > 0) {
                                    (downloaded.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
                                } else {
                                    0.0
                                }
                                val overallProgress =
                                    DOWNLOAD_START + ratio * (DOWNLOAD_END - DOWNLOAD_START)
                                lastOverall = overallProgress
                                val downloadedMb = downloaded / (1024.0 * 1024.0)
                                val elapsedSec = ((now - startTimeMs) / 1000.0).coerceAtLeast(0.5)
                                val speedBytesPerSec = (downloaded - startOffset) / elapsedSec
                                val speedMb = speedBytesPerSec / (1024.0 * 1024.0)
                                val label = if (totalBytes > 0) {
                                    val totalMb = totalBytes / (1024.0 * 1024.0)
                                    val remainingBytes = (totalBytes - downloaded).coerceAtLeast(0L)
                                    val etaText = if (speedBytesPerSec > 1024.0) {
                                        val etaSec = (remainingBytes / speedBytesPerSec).toLong()
                                        "~${formatDuration(etaSec)}"
                                    } else {
                                        "..."
                                    }
                                    String.format(
                                        java.util.Locale.US,
                                        "%.1f/%.1f MB · %.1f MB/s · %s left",
                                        downloadedMb,
                                        totalMb,
                                        speedMb,
                                        etaText,
                                    )
                                } else {
                                    String.format(
                                        java.util.Locale.US,
                                        "Downloading %.1f MB · %.1f MB/s",
                                        downloadedMb,
                                        speedMb,
                                    )
                                }
                                reportProgress("downloading", overallProgress, label)
                            }
                        }
                    }
                }
                activeConnection = null
                connection.disconnect()

                if (destination.exists()) destination.delete()
                if (!partFile.renameTo(destination)) {
                    partFile.copyTo(destination, overwrite = true)
                    partFile.delete()
                }
                return
            } catch (e: java.io.IOException) {
                activeConnection = null
                if (cancelled) throw IllegalStateException("Installation cancelled", e)
                LogBus.log("Download interrupted (attempt $attempt/$maxAttempts): ${e.message}")
                if (attempt == maxAttempts) {
                    throw IllegalStateException(
                        "Download failed after $maxAttempts attempts. Tap Install again to resume.",
                        e,
                    )
                }
                val delayMs = attempt * 1500L
                reportProgress(
                    "downloading",
                    lastOverall,
                    "Connection lost — retrying ($attempt/$maxAttempts)...",
                )
                Thread.sleep(delayMs)
            }
        }
    }

    private fun extractArchive(archive: File, targetDir: File, isXz: Boolean = false) {
        ensureNotCancelled()
        val archiveBytes = archive.length().coerceAtLeast(1L)
        val totalMb = archiveBytes / (1024.0 * 1024.0)
        reportProgress(
            "extracting",
            EXTRACT_START,
            String.format(java.util.Locale.US, "Extracting 0%% · 0.0/%.1f MB", totalMb),
        )
        val nativeLibDir = builder.prootBinary.parentFile?.absolutePath ?: ""
        val busyboxLink = File(context.cacheDir, "busybox")
        if (busyboxLink.exists() || java.nio.file.Files.isSymbolicLink(busyboxLink.toPath())) {
            busyboxLink.delete()
        }
        android.system.Os.symlink(builder.busyboxBinary.absolutePath, busyboxLink.absolutePath)

        val tarFlag = if (isXz) "-xJf" else "-xzf"
        val pb = ProcessBuilder(
            builder.prootBinary.absolutePath,
            "--link2symlink",
            "-0",
            busyboxLink.absolutePath,
            "tar",
            tarFlag,
            "-",
            "-C",
            targetDir.absolutePath,
            "--exclude=dev/*",
        )
        pb.redirectErrorStream(true)
        pb.environment()["LD_LIBRARY_PATH"] = nativeLibDir
        pb.environment()["PROOT_TMP_DIR"] = File(context.cacheDir, "proot_tmp").apply { mkdirs() }.absolutePath
        if (builder.loaderBinary.exists()) {
            pb.environment()["PROOT_LOADER"] = builder.loaderBinary.absolutePath
        }
        val process = pb.start()
        activeProcess = process

        var writeError: Throwable? = null
        val writer = Thread {
            try {
                FileInputStream(archive).use { input ->
                    process.outputStream.use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var written = 0L
                        var lastReport = 0L
                        val startTimeMs = System.currentTimeMillis()
                        while (true) {
                            if (cancelled) break
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                            written += read
                            val now = System.currentTimeMillis()
                            if (now - lastReport >= 350 || written >= archiveBytes) {
                                lastReport = now
                                val ratio = (written.toDouble() / archiveBytes.toDouble())
                                    .coerceIn(0.0, 1.0)
                                val elapsedSec = ((now - startTimeMs) / 1000.0).coerceAtLeast(0.5)
                                val speedBytesPerSec = written / elapsedSec
                                val remainingBytes = (archiveBytes - written).coerceAtLeast(0L)
                                val etaText = if (speedBytesPerSec > 1024.0) {
                                    "~${formatDuration((remainingBytes / speedBytesPerSec).toLong())} left"
                                } else {
                                    "..."
                                }
                                val writtenMb = written / (1024.0 * 1024.0)
                                val overall = EXTRACT_START + ratio * (EXTRACT_END - EXTRACT_START)
                                reportProgress(
                                    "extracting",
                                    overall,
                                    String.format(
                                        java.util.Locale.US,
                                        "Extracting %.0f%% · %.1f/%.1f MB · %s",
                                        ratio * 100.0,
                                        writtenMb,
                                        totalMb,
                                        etaText,
                                    ),
                                )
                            }
                        }
                    }
                }
            } catch (t: Throwable) {
                writeError = t
            }
        }
        writer.start()

        val tailErrors = ArrayDeque<String>()
        BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
            lines.forEach { line ->
                LogBus.log(line)
                if (tailErrors.size >= 5) tailErrors.removeFirst()
                tailErrors.addLast(line)
            }
        }
        val code = process.waitFor()
        writer.join()
        activeProcess = null
        ensureNotCancelled()
        if (code != 0) {
            val detail = tailErrors.joinToString(" | ").ifBlank { "no output" }
            throw IllegalStateException("Rootfs extraction failed (exit $code): $detail")
        }
        val err = writeError
        if (err != null) {
            throw IllegalStateException("Rootfs extraction failed: ${err.message}", err)
        }
    }

    private fun reportProgress(stage: String, value: Double, message: String) {
        onProgress?.invoke(stage, value, message)
        LogBus.progress(stage, value, message)
        LinuxSessionService.updateStatus(context, message, value)
    }

    private fun looksLikeGzip(file: File): Boolean {
        return try {
            FileInputStream(file).use { input ->
                input.read() == 0x1f && input.read() == 0x8b
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun looksLikeXz(file: File): Boolean {
        return try {
            FileInputStream(file).use { input ->
                val magic = ByteArray(6)
                input.read(magic) == 6 &&
                    magic[0] == 0xFD.toByte() &&
                    magic[1] == 0x37.toByte() &&
                    magic[2] == 0x7A.toByte() &&
                    magic[3] == 0x58.toByte() &&
                    magic[4] == 0x5A.toByte() &&
                    magic[5] == 0x00.toByte()
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun gzipUncompressedSize(file: File): Long {
        if (file.length() < 4L) return 0L
        return try {
            RandomAccessFile(file, "r").use { raf ->
                raf.seek(file.length() - 4L)
                val bytes = ByteArray(4)
                raf.readFully(bytes)
                (bytes[0].toLong() and 0xFFL) or
                    ((bytes[1].toLong() and 0xFFL) shl 8) or
                    ((bytes[2].toLong() and 0xFFL) shl 16) or
                    ((bytes[3].toLong() and 0xFFL) shl 24)
            }
        } catch (_: Throwable) {
            0L
        }
    }

    private fun ensureStorageForExtraction(archive: File) {
        try {
            val stat = StatFs(context.filesDir.path)
            val freeBytes = stat.availableBytes
            val uncompressedBytes = gzipUncompressedSize(archive).takeIf { it > 0L }
                ?: (archive.length() * 3L)
            val requiredBytes = uncompressedBytes + 200L * 1024L * 1024L
            if (freeBytes < requiredBytes) {
                val freeGb = freeBytes / (1024.0 * 1024.0 * 1024.0)
                val needGb = requiredBytes / (1024.0 * 1024.0 * 1024.0)
                throw IllegalStateException(
                    String.format(
                        java.util.Locale.US,
                        "Not enough free storage: %.1f GB free, need about %.1f GB",
                        freeGb,
                        needGb,
                    ),
                )
            }
        } catch (e: IllegalStateException) {
            throw e
        } catch (_: Throwable) {
        }
    }

    private fun formatDuration(totalSeconds: Long): String {
        val seconds = totalSeconds.coerceAtLeast(0L)
        return when {
            seconds < 60L -> "${seconds}s"
            seconds < 3600L -> {
                val minutes = seconds / 60L
                val remainder = seconds % 60L
                if (remainder == 0L) "${minutes}m" else "${minutes}m ${remainder}s"
            }
            else -> {
                val hours = seconds / 3600L
                val minutes = (seconds % 3600L) / 60L
                if (minutes == 0L) "${hours}h" else "${hours}h ${minutes}m"
            }
        }
    }

    private fun configureBaseFiles(targetDir: File) {
        val etcDir = File(targetDir, "etc").apply { mkdirs() }
        val resolvFile = File(etcDir, "resolv.conf")
        if (resolvFile.exists() || java.nio.file.Files.isSymbolicLink(resolvFile.toPath())) {
            resolvFile.delete()
        }
        val dnsServers = mutableListOf<String>()
        try {
            val connectivity = context.getSystemService(ConnectivityManager::class.java)
            val activeNetwork = connectivity?.activeNetwork
            val linkProperties = if (activeNetwork != null) {
                connectivity.getLinkProperties(activeNetwork)
            } else {
                null
            }
            linkProperties?.dnsServers?.forEach { address ->
                val host = address.hostAddress
                if (!host.isNullOrBlank() && !host.contains('%')) {
                    dnsServers.add(host)
                }
            }
        } catch (_: Throwable) {
        }
        dnsServers.addAll(listOf("1.1.1.1", "8.8.8.8"))
        val nameservers = dnsServers.distinct().joinToString("\n") { "nameserver $it" }
        resolvFile.writeText("$nameservers\n")

        val hostsFile = File(etcDir, "hosts")
        if (hostsFile.exists() || java.nio.file.Files.isSymbolicLink(hostsFile.toPath())) {
            hostsFile.delete()
        }
        hostsFile.writeText("127.0.0.1 localhost\n::1 localhost\n")
    }

    private fun configureMirrorlist(targetDir: File) {
        reportProgress(
            "bootstrapping",
            BOOTSTRAP_PROGRESS,
            "Selecting fastest mirror...",
        )
        val ranked = rankMirrors(fetchMirrorHosts())
        val mirrorlistFile = File(targetDir, "etc/pacman.d/mirrorlist")
        mirrorlistFile.parentFile?.mkdirs()
        val lines = mutableListOf(
            "##",
            "## Arch Linux ARM 64 repositories",
            "## Auto-selected fastest mirror",
            "##",
        )
        if (ranked.isEmpty()) {
            LogBus.log("Mirror probe failed, using default mirror.archlinuxarm.org")
            lines.add("Server = http://mirror.archlinuxarm.org/\$arch/\$repo")
        } else {
            val best = ranked.first()
            LogBus.log(
                "Selected mirror: ${best.host} (${best.speedKbps} KB/s, ${best.latencyMs} ms)",
            )
            ranked.take(10).forEach { mirror ->
                LogBus.log("  ${mirror.host} — ${mirror.speedKbps} KB/s, ${mirror.latencyMs} ms")
                lines.add("Server = http://${mirror.host}/\$arch/\$repo")
            }
            lines.add("Server = http://mirror.archlinuxarm.org/\$arch/\$repo")
        }
        mirrorlistFile.writeText(lines.joinToString("\n") + "\n")
    }

    private fun fetchMirrorHosts(): List<String> {
        return try {
            val connection = (URL(MIRROR_LIST_URL).openConnection() as HttpURLConnection).apply {
                connectTimeout = 10_000
                readTimeout = 10_000
                setRequestProperty("X-Requested-With", "XMLHttpRequest")
                setRequestProperty("Referer", "https://archlinuxarm.org/about/mirrors")
                setRequestProperty("User-Agent", "LinuxMobile/1.0")
            }
            try {
                if (connection.responseCode !in 200..299) {
                    LogBus.log("Mirror list request failed with HTTP ${connection.responseCode}")
                    return emptyList()
                }
                val body = connection.inputStream.bufferedReader().use { it.readText() }
                val data = JSONObject(body).getJSONArray("data")
                val hosts = mutableListOf<String>()
                for (i in 0 until data.length()) {
                    val row = data.optJSONArray(i) ?: continue
                    val host = row.optString(2).trim()
                    if (
                        host.isNotEmpty() &&
                        host.endsWith("mirror.archlinuxarm.org") &&
                        !host.contains("/")
                    ) {
                        hosts.add(host)
                    }
                }
                hosts.distinct()
            } finally {
                connection.disconnect()
            }
        } catch (t: Throwable) {
            LogBus.log("Could not fetch mirror list: ${t.message}")
            emptyList()
        }
    }

    private fun rankMirrors(hosts: List<String>): List<MirrorResult> {
        if (hosts.isEmpty()) return emptyList()
        val pool = Executors.newFixedThreadPool(6)
        return try {
            val futures = hosts.map { host ->
                pool.submit(Callable { probeMirror(host) })
            }
            futures.mapNotNull { future ->
                try {
                    future.get(8, TimeUnit.SECONDS)
                } catch (_: Throwable) {
                    null
                }
            }.sortedWith(
                compareByDescending<MirrorResult> { it.speedKbps }
                    .thenBy { it.latencyMs },
            )
        } finally {
            pool.shutdownNow()
        }
    }

    private fun probeMirror(host: String): MirrorResult? {
        val url = "http://$host/aarch64/core/core.db"
        return try {
            val start = System.nanoTime()
            val connection = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 4_000
                readTimeout = 5_000
                instanceFollowRedirects = true
                setRequestProperty("User-Agent", "LinuxMobile/1.0")
                setRequestProperty("Range", "bytes=0-524287")
            }
            try {
                val code = connection.responseCode
                if (code !in 200..399) return null
                var bytesRead = 0L
                connection.inputStream.use { input ->
                    val buffer = ByteArray(16 * 1024)
                    while (bytesRead < 512 * 1024) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        bytesRead += read
                    }
                }
                if (bytesRead <= 0L) return null
                val elapsedMs = ((System.nanoTime() - start) / 1_000_000L).coerceAtLeast(1L)
                val speedKbps = (bytesRead * 1000L / elapsedMs) / 1024L
                MirrorResult(host, elapsedMs, speedKbps)
            } finally {
                connection.disconnect()
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun runBootstrap(targetDir: File, scriptContent: String, distroId: String) {
        ensureNotCancelled()
        val pkgLabel = when {
            distroId.startsWith("fedora") -> "dnf"
            isArch(distroId) -> "pacman"
            else -> "apt"
        }
        reportProgress(
            "bootstrapping",
            BOOTSTRAP_PROGRESS,
            "Installing GNOME apps via $pkgLabel...",
        )
        val scriptFile = File(targetDir, "tmp_bootstrap.sh")
        scriptFile.writeText(scriptContent)

        val pb = builder.buildProcess(
            rootfsDir = targetDir,
            command = listOf("/bin/sh", "/tmp_bootstrap.sh"),
            asRoot = true,
        )
        val process = pb.start()
        activeProcess = process
        val startTimeMs = System.currentTimeMillis()
        val lastOutputMs = AtomicLong(System.currentTimeMillis())
        val lastActivityLine = AtomicReference<String?>(null)
        val heartbeat = Thread {
            var lastBytes = 0L
            var lastByteChangeMs = System.currentTimeMillis()
            var lastSilenceLog = 0L
            while (process.isAlive) {
                try {
                    Thread.sleep(1000)
                } catch (_: InterruptedException) {
                    break
                }
                if (!process.isAlive) break
                val now = System.currentTimeMillis()
                val elapsed = ((now - startTimeMs) / 1000L).coerceAtLeast(0L)
                val bytes = bootstrapDownloadedBytes(targetDir)
                if (bytes != lastBytes) {
                    lastBytes = bytes
                    lastByteChangeMs = now
                }
                val lastActivityMs = maxOf(lastOutputMs.get(), lastByteChangeMs)
                val silentSec = ((now - lastActivityMs) / 1000L).coerceAtLeast(0L)
                val downloadedMb = bytes / (1024.0 * 1024.0)
                val activity = lastActivityLine.get()
                val base = if (activity != null) {
                    "$activity · ${formatDuration(elapsed)}"
                } else {
                    "Setting up apps · ${formatDuration(elapsed)} elapsed"
                }
                val message = if (silentSec >= 20L) {
                    String.format(
                        java.util.Locale.US,
                        "%s · %.1f MB · quiet %ds",
                        base,
                        downloadedMb,
                        silentSec,
                    )
                } else {
                    String.format(
                        java.util.Locale.US,
                        "%s · %.1f MB",
                        base,
                        downloadedMb,
                    )
                }
                reportProgress("bootstrapping", BOOTSTRAP_PROGRESS, message)
                if (silentSec >= 45L && now - lastSilenceLog >= 30_000L) {
                    lastSilenceLog = now
                    LogBus.log(
                        String.format(
                            java.util.Locale.US,
                            "[bootstrap] quiet for %ds · %.1f MB — still running (slow disk or mirror)",
                            silentSec,
                            downloadedMb,
                        ),
                    )
                }
            }
        }
        heartbeat.isDaemon = true
        heartbeat.start()

        val line = StringBuilder()
        var lastCarriageLog = 0L
        val tailLines = ArrayDeque<String>()
        InputStreamReader(process.inputStream).use { reader ->
            val buffer = CharArray(1024)
            while (true) {
                val read = reader.read(buffer)
                if (read < 0) break
                lastOutputMs.set(System.currentTimeMillis())
                for (i in 0 until read) {
                    val ch = buffer[i]
                    if (ch == '\n' || ch == '\r') {
                        if (line.isNotEmpty()) {
                            val text = line.toString().trim()
                            line.setLength(0)
                            if (text.isNotEmpty()) {
                                val now = System.currentTimeMillis()
                                if (ch == '\n' || now - lastCarriageLog >= 400L) {
                                    lastCarriageLog = now
                                    val cleaned = cleanStatusText(text)
                                    if (cleaned.isNotEmpty()) {
                                        LogBus.log(cleaned)
                                        if (tailLines.size >= 8) tailLines.removeFirst()
                                        tailLines.addLast(cleaned)
                                        if (isPackageActivityLine(cleaned)) {
                                            lastActivityLine.set(cleaned)
                                            val elapsed = ((now - startTimeMs) / 1000L)
                                                .coerceAtLeast(0L)
                                            val mb = bootstrapDownloadedBytes(targetDir) /
                                                (1024.0 * 1024.0)
                                            reportProgress(
                                                "bootstrapping",
                                                BOOTSTRAP_PROGRESS,
                                                String.format(
                                                    java.util.Locale.US,
                                                    "%s · %s · %.1f MB",
                                                    cleaned,
                                                    formatDuration(elapsed),
                                                    mb,
                                                ),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        line.append(ch)
                    }
                }
            }
        }
        val exitCode = process.waitFor()
        heartbeat.interrupt()
        activeProcess = null
        ensureNotCancelled()
        scriptFile.delete()
        if (exitCode != 0) {
            val detail = tailLines.joinToString(" | ").ifBlank { "no output" }
            LogBus.log("[bootstrap] failed with code $exitCode: $detail")
            throw IllegalStateException("Bootstrap failed (code $exitCode): $detail")
        }
    }

    private fun bootstrapDownloadedBytes(targetDir: File): Long {
        var total = 0L
        val syncDir = File(targetDir, "var/lib/pacman/sync")
        val cacheDir = File(targetDir, "var/cache/pacman/pkg")
        val aptListsDir = File(targetDir, "var/lib/apt/lists")
        val aptCacheDir = File(targetDir, "var/cache/apt/archives")
        for (dir in listOf(syncDir, cacheDir, aptListsDir, aptCacheDir)) {
            dir.listFiles()?.forEach { file ->
                if (file.isFile) total += file.length()
            }
        }
        return total
    }

    private fun cleanStatusText(raw: String): String {
        val stripped = raw.replace(ANSI_ESCAPE, "").trim()
        val compact = stripped.replace(MULTI_SPACE, " ")
        return if (compact.length > 64) compact.take(61) + "..." else compact
    }

    private fun isPackageActivityLine(text: String): Boolean {
        val lower = text.lowercase()
        return lower.contains("installing ") ||
            lower.contains("upgrading ") ||
            lower.contains("reinstalling ") ||
            lower.contains("downloading") ||
            lower.contains("synchronizing") ||
            lower.contains("processing package changes") ||
            lower.contains("loading package files") ||
            lower.contains("unpacking ") ||
            lower.contains("setting up ") ||
            lower.contains("get:")
    }

    companion object {
        private const val DOWNLOAD_START = 0.02
        private const val DOWNLOAD_END = 0.45
        private const val EXTRACT_START = 0.50
        private const val EXTRACT_END = 0.78
        private const val BOOTSTRAP_PROGRESS = 0.85
        private const val MIRROR_LIST_URL = "https://archlinuxarm.org/data/mirrors/list"
        private val ANSI_ESCAPE = Regex("\u001B\\[[0-9;?]*[ -/]*[@-~]")
        private val MULTI_SPACE = Regex("\\s+")
    }
}

private data class MirrorResult(
    val host: String,
    val latencyMs: Long,
    val speedKbps: Long,
)
