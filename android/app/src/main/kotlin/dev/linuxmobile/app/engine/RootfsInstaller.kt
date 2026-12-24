package dev.linuxmobile.app.engine

import android.content.Context
import java.io.BufferedInputStream
import java.io.BufferedReader
import java.io.File
import java.io.FileOutputStream
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

class RootfsInstaller(
    private val context: Context,
    private val builder: ProotCommandBuilder,
) {

    fun distroDir(distroId: String): File = File(context.filesDir, "distros/$distroId")

    fun markerFile(distroId: String): File = File(distroDir(distroId), ".installed")

    fun isInstalled(distroId: String): Boolean = markerFile(distroId).exists()

    fun install(distroId: String, rootfsUrl: String, bootstrapScript: String) {
        val missing = builder.missingBinaries()
        if (missing.isNotEmpty()) {
            throw IllegalStateException("Missing ARM64 binaries: ${missing.joinToString(", ")}")
        }

        val targetDir = distroDir(distroId)
        val downloadsDir = File(context.filesDir, "downloads").apply { mkdirs() }
        val archiveFile = File(downloadsDir, "$distroId-rootfs.tar.gz")

        if (targetDir.exists()) {
            targetDir.deleteRecursively()
        }
        targetDir.mkdirs()

        if (!archiveFile.exists() || archiveFile.length() == 0L) {
            downloadArchive(rootfsUrl, archiveFile)
        } else {
            val sizeMb = archiveFile.length() / (1024.0 * 1024.0)
            LogBus.log(
                String.format(
                    java.util.Locale.US,
                    "Using cached rootfs archive (%.1f MB)",
                    sizeMb,
                ),
            )
        }
        extractArchive(archiveFile, targetDir)
        archiveFile.delete()

        configureBaseFiles(targetDir)
        runBootstrap(targetDir, bootstrapScript)

        markerFile(distroId).writeText("ok\n")
        LogBus.progress("ready", 1.0, "Arch Linux + GNOME Mobile ready")
        LogBus.stateChanged()
    }

    fun remove(distroId: String) {
        distroDir(distroId).deleteRecursively()
        LogBus.log("Removed $distroId rootfs")
        LogBus.stateChanged()
    }

    private fun downloadArchive(urlString: String, destination: File) {
        val partFile = File(destination.parentFile, "${destination.name}.part")
        val maxAttempts = 5

        for (attempt in 1..maxAttempts) {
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
                    LogBus.progress("downloading", 0.02, "Downloading Arch Linux ARM rootfs...")
                    LogBus.log("GET $urlString")
                }

                var currentUrl = urlString
                var connection: HttpURLConnection
                var redirects = 0

                while (true) {
                    connection = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                        connectTimeout = 20_000
                        readTimeout = 30_000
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
                    // Range not satisfiable — assume local .part is already complete or stale.
                    connection.disconnect()
                    if (destination.exists()) destination.delete()
                    if (!partFile.renameTo(destination)) {
                        partFile.copyTo(destination, overwrite = true)
                        partFile.delete()
                    }
                    return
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

                BufferedInputStream(connection.inputStream).use { input ->
                    FileOutputStream(partFile, isResumed).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var lastReport = 0L
                        while (true) {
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
                                val downloadedMb = downloaded / (1024.0 * 1024.0)
                                val elapsedSec = ((now - startTimeMs) / 1000.0).coerceAtLeast(0.5)
                                val speedBytesPerSec = (downloaded - startOffset) / elapsedSec
                                val speedMb = speedBytesPerSec / (1024.0 * 1024.0)
                                val label = if (totalBytes > 0) {
                                    val totalMb = totalBytes / (1024.0 * 1024.0)
                                    val remainingBytes = (totalBytes - downloaded).coerceAtLeast(0L)
                                    val etaText = if (speedBytesPerSec > 1024.0) {
                                        val etaSec = (remainingBytes / speedBytesPerSec).toLong()
                                        if (etaSec >= 60) {
                                            "~${etaSec / 60}m ${etaSec % 60}s"
                                        } else {
                                            "~${etaSec}s"
                                        }
                                    } else {
                                        "..."
                                    }
                                    String.format(
                                        java.util.Locale.US,
                                        "%.1f / %.1f MB · %.1f MB/s · %s left",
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
                                LogBus.progress("downloading", ratio, label)
                            }
                        }
                    }
                }
                connection.disconnect()

                if (destination.exists()) destination.delete()
                if (!partFile.renameTo(destination)) {
                    partFile.copyTo(destination, overwrite = true)
                    partFile.delete()
                }
                return
            } catch (e: java.io.IOException) {
                LogBus.log("Download interrupted (attempt $attempt/$maxAttempts): ${e.message}")
                if (attempt == maxAttempts) {
                    throw IllegalStateException(
                        "Download failed after $maxAttempts attempts. Tap Install again to resume.",
                        e,
                    )
                }
                val delayMs = attempt * 2000L
                LogBus.progress(
                    "downloading",
                    0.0,
                    "Connection lost — retrying ($attempt/$maxAttempts)...",
                )
                Thread.sleep(delayMs)
            }
        }
    }

    private fun extractArchive(archive: File, targetDir: File) {
        LogBus.progress("extracting", 0.5, "Extracting Arch rootfs...")
        val nativeLibDir = builder.prootBinary.parentFile?.absolutePath ?: ""
        val busyboxLink = File(context.cacheDir, "busybox")
        if (busyboxLink.exists() || java.nio.file.Files.isSymbolicLink(busyboxLink.toPath())) {
            busyboxLink.delete()
        }
        android.system.Os.symlink(builder.busyboxBinary.absolutePath, busyboxLink.absolutePath)

        val pb = ProcessBuilder(
            builder.prootBinary.absolutePath,
            "--link2symlink",
            "-0",
            busyboxLink.absolutePath,
            "tar",
            "-xzf",
            archive.absolutePath,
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
        val tailErrors = ArrayDeque<String>()
        BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
            lines.forEach { line ->
                LogBus.log(line)
                if (tailErrors.size >= 5) tailErrors.removeFirst()
                tailErrors.addLast(line)
            }
        }
        val code = process.waitFor()
        if (code != 0) {
            val detail = tailErrors.joinToString(" | ").ifBlank { "no output" }
            throw IllegalStateException("Rootfs extraction failed (exit $code): $detail")
        }
    }

    private fun configureBaseFiles(targetDir: File) {
        val etcDir = File(targetDir, "etc").apply { mkdirs() }
        val resolvFile = File(etcDir, "resolv.conf")
        if (resolvFile.exists() || java.nio.file.Files.isSymbolicLink(resolvFile.toPath())) {
            resolvFile.delete()
        }
        resolvFile.writeText("nameserver 1.1.1.1\nnameserver 8.8.8.8\n")

        val hostsFile = File(etcDir, "hosts")
        if (hostsFile.exists() || java.nio.file.Files.isSymbolicLink(hostsFile.toPath())) {
            hostsFile.delete()
        }
        hostsFile.writeText("127.0.0.1 localhost\n::1 localhost\n")
    }

    private fun runBootstrap(targetDir: File, scriptContent: String) {
        LogBus.progress("bootstrapping", 0.65, "Installing GNOME Mobile apps via pacman...")
        val scriptFile = File(targetDir, "tmp_bootstrap.sh")
        scriptFile.writeText(scriptContent)

        val pb = builder.buildProcess(
            rootfsDir = targetDir,
            command = listOf("/bin/sh", "/tmp_bootstrap.sh"),
            asRoot = true,
        )
        val process = pb.start()
        BufferedReader(InputStreamReader(process.inputStream)).useLines { lines ->
            lines.forEach { LogBus.log(it) }
        }
        val exitCode = process.waitFor()
        scriptFile.delete()
        if (exitCode != 0) {
            throw IllegalStateException("Arch bootstrap exited with code $exitCode")
        }
    }
}
