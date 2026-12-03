package dev.selfhold.postern

import android.content.Context
import dev.selfhold.postern.mobilebind.Mobilebind
import java.io.File

/**
 * The Go core (gomobile AAR, mobilebind) runs in this process. Start is
 * idempotent: a second call returns the running core's endpoint.
 */
object Core {
    data class Endpoint(val socket: String, val token: String)

    @Volatile private var endpoint: Endpoint? = null

    @Synchronized
    fun start(context: Context): Endpoint {
        endpoint?.let { return it }
        val app = context.applicationContext
        val dir = File(app.filesDir, "postern").apply { mkdirs() }
        // The file manager's local panel starts here: the app's folder in
        // shared storage, reachable over USB, or private storage without it.
        val files = (app.getExternalFilesDir(null) ?: File(app.filesDir, "files")).apply { mkdirs() }
        // A unix socket path must stay under ~100 bytes: keep it short.
        val socket = File(app.filesDir, "postern.sock").absolutePath
        File(socket).delete()
        // Without Shard installed the core keeps its hosts locally.
        if (Shard.installed(app)) {
            Shard.init(app)
            Mobilebind.setConnector(Shard)
        }
        val token = Mobilebind.start(dir.absolutePath, files.absolutePath, socket)
        return Endpoint(socket, token).also { endpoint = it }
    }
}
