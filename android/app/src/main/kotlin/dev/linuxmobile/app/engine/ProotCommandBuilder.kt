package dev.linuxmobile.app.engine

import android.content.Context
import java.io.File

class ProotCommandBuilder(private val context: Context) {

    private val nativeLibDir: File
        get() = File(context.applicationInfo.nativeLibraryDir)

    val prootBinary: File
        get() = File(nativeLibDir, "libproot.so")

    val busyboxBinary: File
        get() = File(nativeLibDir, "libbusybox.so")

    val loaderBinary: File
        get() = File(nativeLibDir, "libproot_loader.so")

    val sharedTmpDir: File
        get() = File(context.filesDir, "shared_tmp").apply { mkdirs() }

    fun missingBinaries(): List<String> {
        val required = listOf(
            "libproot.so",
            "libbusybox.so",
            "libtalloc.so",
            "libproot_loader.so",
            "libandroid-shmem.so",
            "libandroid-selinux.so",
            "libpcre2-8.so",
        )
        return required.filterNot { File(nativeLibDir, it).exists() }
    }

    fun buildProcess(
        rootfsDir: File,
        command: List<String>,
        asRoot: Boolean = false,
        displayConfig: Map<String, Any?> = emptyMap(),
    ): ProcessBuilder {
        val fakeProcDir = File(context.filesDir, "fake_proc").apply { mkdirs() }
        val fakeStat = File(fakeProcDir, "stat")
        if (!fakeStat.exists()) {
            fakeStat.writeText(
                "cpu  0 0 0 0 0 0 0 0 0 0\n" +
                    "cpu0 0 0 0 0 0 0 0 0 0 0\n" +
                    "intr 0\n" +
                    "ctxt 0\n" +
                    "btime 0\n" +
                    "processes 1\n" +
                    "procs_running 1\n" +
                    "procs_blocked 0\n",
            )
        }

        val args = mutableListOf(
            prootBinary.absolutePath,
            "--link2symlink",
            "-r", rootfsDir.absolutePath,
            "-b", "/dev",
            "-b", "/proc",
            "-b", "/sys",
            "-b", "${fakeStat.absolutePath}:/proc/stat",
            "-b", "${sharedTmpDir.absolutePath}:/tmp",
            "-w", if (asRoot) "/root" else "/home/mobile",
        )

        if (asRoot) {
            args.add("-0")
        } else {
            args.addAll(listOf("-i", "1050:1050"))
        }

        args.addAll(command)

        val pb = ProcessBuilder(args)
        pb.redirectErrorStream(true)

        val env = pb.environment()
        env["LD_LIBRARY_PATH"] = nativeLibDir.absolutePath
        env["PROOT_TMP_DIR"] = File(context.cacheDir, "proot_tmp").apply { mkdirs() }.absolutePath
        if (loaderBinary.exists()) {
            env["PROOT_LOADER"] = loaderBinary.absolutePath
        }
        env["HOME"] = if (asRoot) "/root" else "/home/mobile"
        env["USER"] = if (asRoot) "root" else "mobile"
        env["TERM"] = "xterm-256color"
        env["LANG"] = "C.UTF-8"
        env["PATH"] = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
        val runtimeDir = File(sharedTmpDir, "runtime-mobile").apply {
            mkdirs()
            setReadable(true, true)
            setWritable(true, true)
            setExecutable(true, true)
        }
        try {
            android.system.Os.chmod(runtimeDir.absolutePath, 448) // 0700
        } catch (_: Throwable) {
        }
        env["TMPDIR"] = "/tmp"
        env["TEMP"] = "/tmp"
        env["TMP"] = "/tmp"
        env["XDG_RUNTIME_DIR"] = "/tmp/runtime-mobile"
        env["DBUS_SESSION_BUS_ADDRESS"] = DBUS_SESSION_ADDRESS
        env["G_SLICE"] = "always-malloc"
        env["ADW_DISABLE_PORTAL"] = "1"
        env["GTK_CSD"] = "1"
        env["GTK_A11Y"] = "none"
        env["GSK_RENDERER"] = "cairo"
        env["XDG_SESSION_TYPE"] = "x11"
        env["GDK_BACKEND"] = "x11"
        env["MOZ_USE_XINPUT2"] = "1"

        val displayTarget = (displayConfig["displayTarget"] as? String)
            ?.takeIf { it.isNotBlank() }
            ?: ":0"
        val gdkScale = (displayConfig["gdkScale"] as? Number)?.toInt() ?: 2
        val gpuMode = (displayConfig["gpuMode"] as? String) ?: "auto"
        val audioEnabled = (displayConfig["audioEnabled"] as? Boolean) ?: true

        env["DISPLAY"] = displayTarget
        env["GDK_SCALE"] = gdkScale.toString()
        env["QT_SCALE_FACTOR"] = gdkScale.toString()

        if (audioEnabled) {
            env["PULSE_SERVER"] = "unix:/tmp/pulse/native"
        }

        when (gpuMode) {
            "auto", "software" -> env["LIBGL_ALWAYS_SOFTWARE"] = "1"
            "turnip" -> {
                env["MESA_LOADER_DRIVER_OVERRIDE"] = "zink"
                env["TU_DEBUG"] = "noconform"
            }
            "virgl" -> env["GALLIUM_DRIVER"] = "virpipe"
        }

        return pb
    }

    companion object {
        const val DBUS_SESSION_SOCKET = "/tmp/dbus-session"
        const val DBUS_SESSION_ADDRESS = "unix:path=$DBUS_SESSION_SOCKET"
    }
}
