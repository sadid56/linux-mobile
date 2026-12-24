package dev.linuxmobile.app.engine

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

object LogBus : EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    fun log(message: String) {
        emit(mapOf("type" to "log", "message" to message))
    }

    fun progress(stage: String, value: Double, message: String) {
        emit(
            mapOf(
                "type" to "progress",
                "stage" to stage,
                "value" to value,
                "message" to message,
            )
        )
    }

    fun stateChanged() {
        emit(mapOf("type" to "state"))
    }

    private fun emit(payload: Map<String, Any>) {
        mainHandler.post {
            sink?.success(payload)
        }
    }
}
