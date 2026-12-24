package dev.linuxmobile.app.engine

import android.content.Context
import android.os.BatteryManager
import android.os.Process
import android.os.StatFs
import java.io.File
import java.io.IOException
import java.nio.file.FileVisitResult
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.SimpleFileVisitor
import java.nio.file.attribute.BasicFileAttributes

class SystemStatsCollector(private val context: Context) {

    private var lastSampleMs = 0L
    private var lastCpuTotal = 0L
    private var lastCpuIdle = 0L
    private var lastAppTicks = 0L
    private var lastLinuxTicks = 0L
    private var lastSizesAtMs = 0L
    private var cachedDistroSizesMb: Map<String, Double> = emptyMap()
    private var cachedDownloadsMb = 0.0

    @Synchronized
    fun collect(
        sessionRunning: Boolean,
        activeAppName: String?,
        distroInstalled: Boolean,
    ): Map<String, Any?> {
        val myPid = Process.myPid()
        val myUid = Process.myUid()
        val cores = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)

        val mem = readMemInfo()
        val load = readLoadAvg()
        val cpu = readCpuStat()

        val appStatus = readStatus(myPid)
        val appRssKb = appStatus?.rssKb ?: 0L
        val appThreads = appStatus?.threads ?: 0
        val appTicks = readProcessTicks(myPid) ?: 0L

        var linuxRssKb = 0L
        var linuxTicks = 0L
        var linuxProcesses = 0

        val procEntries = File("/proc").list() ?: emptyArray()
        for (entry in procEntries) {
            if (!entry.all { it.isDigit() }) continue
            val pid = entry.toIntOrNull() ?: continue
            if (pid == myPid) continue
            val status = readStatus(pid) ?: continue
            if (status.uid != myUid) continue
            linuxRssKb += status.rssKb
            linuxProcesses++
            linuxTicks += readProcessTicks(pid) ?: 0L
        }

        val now = System.currentTimeMillis()
        val hasPrevious = lastSampleMs != 0L
        val cpuTotalDelta = if (hasPrevious) (cpu.first - lastCpuTotal).coerceAtLeast(0L) else 0L
        val cpuIdleDelta = if (hasPrevious) (cpu.second - lastCpuIdle).coerceAtLeast(0L) else 0L
        val deviceCpuPercent = if (cpuTotalDelta > 0L) {
            ((cpuTotalDelta - cpuIdleDelta).toDouble() / cpuTotalDelta.toDouble() * 100.0)
                .coerceIn(0.0, 100.0)
        } else {
            0.0
        }
        val appCpuPercent = if (cpuTotalDelta > 0L) {
            ((appTicks - lastAppTicks).coerceAtLeast(0L).toDouble() /
                cpuTotalDelta.toDouble() * 100.0).coerceIn(0.0, 100.0)
        } else {
            0.0
        }
        val linuxCpuPercent = if (cpuTotalDelta > 0L) {
            ((linuxTicks - lastLinuxTicks).coerceAtLeast(0L).toDouble() /
                cpuTotalDelta.toDouble() * 100.0).coerceIn(0.0, 100.0)
        } else {
            0.0
        }

        lastSampleMs = now
        lastCpuTotal = cpu.first
        lastCpuIdle = cpu.second
        lastAppTicks = appTicks
        lastLinuxTicks = linuxTicks

        val ramTotalMb = mem.first / 1024.0
        val ramAvailableMb = mem.second / 1024.0
        val ramUsedMb = (ramTotalMb - ramAvailableMb).coerceAtLeast(0.0)
        val ramPercent = if (ramTotalMb > 0.0) {
            (ramUsedMb / ramTotalMb * 100.0).coerceIn(0.0, 100.0)
        } else {
            0.0
        }

        val battery = readBattery()
        val storage = readStorage()
        refreshStorageSizesIfNeeded()
        val apkSizeBytes = (context.applicationInfo.sourceDir?.let { File(it).length() } ?: 0L) +
            (context.applicationInfo.splitSourceDirs?.sumOf { File(it).length() } ?: 0L)

        return mapOf(
            "device" to mapOf(
                "cpuPercent" to deviceCpuPercent,
                "ramUsedMb" to ramUsedMb,
                "ramTotalMb" to ramTotalMb,
                "ramPercent" to ramPercent,
                "load1" to load.first,
                "load5" to load.second,
                "load15" to load.third,
                "cores" to cores,
                "batteryPercent" to battery.first,
                "batteryCharging" to battery.second,
                "storageFreeGb" to storage.first,
                "storageTotalGb" to storage.second,
            ),
            "app" to mapOf(
                "cpuPercent" to appCpuPercent,
                "ramMb" to appRssKb / 1024.0,
                "threads" to appThreads,
                "pid" to myPid,
                "apkSizeMb" to apkSizeBytes / (1024.0 * 1024.0),
            ),
            "linux" to mapOf(
                "running" to sessionRunning,
                "installed" to distroInstalled,
                "activeApp" to activeAppName,
                "processes" to linuxProcesses,
                "cpuPercent" to linuxCpuPercent,
                "ramMb" to linuxRssKb / 1024.0,
            ),
            "storage" to mapOf(
                "distros" to cachedDistroSizesMb,
                "downloadsMb" to cachedDownloadsMb,
            ),
        )
    }

    @Synchronized
    fun invalidateStorageSizes() {
        lastSizesAtMs = 0L
    }

    private fun refreshStorageSizesIfNeeded() {
        val now = System.currentTimeMillis()
        if (lastSizesAtMs != 0L && now - lastSizesAtMs < 30_000L) return
        lastSizesAtMs = now
        val sizes = mutableMapOf<String, Double>()
        val distroRoot = File(context.filesDir, "distros")
        distroRoot.listFiles()?.forEach { dir ->
            if (dir.isDirectory && File(dir, ".installed").exists()) {
                sizes[dir.name] = dirSizeBytes(dir) / (1024.0 * 1024.0)
            }
        }
        cachedDistroSizesMb = sizes
        val downloads = File(context.filesDir, "downloads")
        cachedDownloadsMb = dirSizeBytes(downloads) / (1024.0 * 1024.0)
    }

    private fun dirSizeBytes(dir: File): Long {
        var total = 0L
        try {
            Files.walkFileTree(
                dir.toPath(),
                object : SimpleFileVisitor<Path>() {
                    override fun visitFile(
                        file: Path,
                        attrs: BasicFileAttributes,
                    ): FileVisitResult {
                        if (attrs.isRegularFile) total += attrs.size()
                        return FileVisitResult.CONTINUE
                    }

                    override fun visitFileFailed(file: Path, exc: IOException): FileVisitResult {
                        return FileVisitResult.CONTINUE
                    }
                },
            )
        } catch (_: Throwable) {
        }
        return total
    }

    private data class ProcStatus(val uid: Int, val rssKb: Long, val threads: Int)

    private fun readStatus(pid: Int): ProcStatus? {
        return try {
            var uid = -1
            var rss = 0L
            var threads = 0
            File("/proc/$pid/status").forEachLine { line ->
                when {
                    line.startsWith("Uid:") -> {
                        uid = line.substringAfter("Uid:").trim()
                            .split(Regex("\\s+")).firstOrNull()?.toIntOrNull() ?: -1
                    }
                    line.startsWith("VmRSS:") -> {
                        rss = line.substringAfter("VmRSS:").trim()
                            .split(Regex("\\s+")).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                    line.startsWith("Threads:") -> {
                        threads = line.substringAfter("Threads:").trim()
                            .toIntOrNull() ?: 0
                    }
                }
            }
            if (uid < 0) null else ProcStatus(uid, rss, threads)
        } catch (_: Throwable) {
            null
        }
    }

    private fun readProcessTicks(pid: Int): Long? {
        return try {
            val content = File("/proc/$pid/stat").readText()
            val close = content.lastIndexOf(')')
            if (close < 0) return null
            val fields = content.substring(close + 2).trim().split(Regex("\\s+"))
            val utime = fields.getOrNull(11)?.toLongOrNull() ?: return null
            val stime = fields.getOrNull(12)?.toLongOrNull() ?: 0L
            utime + stime
        } catch (_: Throwable) {
            null
        }
    }

    private fun readMemInfo(): Pair<Long, Long> {
        return try {
            var totalKb = 0L
            var availableKb = 0L
            var freeKb = 0L
            File("/proc/meminfo").forEachLine { line ->
                when {
                    line.startsWith("MemTotal:") -> {
                        totalKb = line.substringAfter("MemTotal:").trim()
                            .split(Regex("\\s+")).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                    line.startsWith("MemAvailable:") -> {
                        availableKb = line.substringAfter("MemAvailable:").trim()
                            .split(Regex("\\s+")).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                    line.startsWith("MemFree:") -> {
                        freeKb = line.substringAfter("MemFree:").trim()
                            .split(Regex("\\s+")).firstOrNull()?.toLongOrNull() ?: 0L
                    }
                }
            }
            if (availableKb == 0L) availableKb = freeKb
            totalKb to availableKb
        } catch (_: Throwable) {
            0L to 0L
        }
    }

    private fun readLoadAvg(): Triple<Double, Double, Double> {
        return try {
            val parts = File("/proc/loadavg").readText().trim().split(Regex("\\s+"))
            Triple(
                parts.getOrNull(0)?.toDoubleOrNull() ?: 0.0,
                parts.getOrNull(1)?.toDoubleOrNull() ?: 0.0,
                parts.getOrNull(2)?.toDoubleOrNull() ?: 0.0,
            )
        } catch (_: Throwable) {
            Triple(0.0, 0.0, 0.0)
        }
    }

    private fun readCpuStat(): Pair<Long, Long> {
        return try {
            val line = File("/proc/stat").bufferedReader().use { it.readLine() } ?: return 0L to 0L
            val numbers = line.trim().split(Regex("\\s+")).drop(1)
                .mapNotNull { it.toLongOrNull() }
            if (numbers.size < 5) return 0L to 0L
            val total = numbers.take(8).sum()
            val idle = numbers[3] + numbers[4]
            total to idle
        } catch (_: Throwable) {
            0L to 0L
        }
    }

    private fun readBattery(): Pair<Int, Boolean> {
        return try {
            val manager = context.getSystemService(BatteryManager::class.java)
            val level = manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            level to manager.isCharging
        } catch (_: Throwable) {
            -1 to false
        }
    }

    private fun readStorage(): Pair<Double, Double> {
        return try {
            val stats = StatFs(context.filesDir.path)
            val gb = 1024.0 * 1024.0 * 1024.0
            (stats.availableBytes / gb) to (stats.totalBytes / gb)
        } catch (_: Throwable) {
            0.0 to 0.0
        }
    }
}
