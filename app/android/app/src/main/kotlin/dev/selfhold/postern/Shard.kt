package dev.selfhold.postern

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.DeadObjectException
import android.os.IBinder
import android.os.SystemClock
import dev.selfhold.postern.mobilebind.Connector
import dev.selfhold.shard.connector.IShardConnector

/**
 * Shard's bound service (CONNECTOR.md § 3.2) for the Go core, which syncs
 * hosts, trusted host keys and SSH keys through it. The core calls from its
 * own threads, never the main one; requests and replies are serialized
 * connector.proto messages the core makes and reads. Shard knows Postern
 * from Binder (package and signing key): there is no token here.
 */
object Shard : Connector {
    const val PACKAGE = "dev.selfhold.shard"
    private const val ACTION = "dev.selfhold.shard.connector.BIND"

    private lateinit var app: Context
    private val lock = Object()
    private var api: IShardConnector? = null
    private var bound = false

    fun init(context: Context) {
        app = context.applicationContext
    }

    /** Shard is on this device (seen through <queries> in the manifest). */
    fun installed(context: Context): Boolean =
        runCatching { context.packageManager.getPackageInfo(PACKAGE, 0) }.isSuccess

    private val conn = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            synchronized(lock) {
                api = IShardConnector.Stub.asInterface(service)
                lock.notifyAll()
            }
        }

        // Shard's process died: Android binds again when it comes back.
        override fun onServiceDisconnected(name: ComponentName?) {
            synchronized(lock) { api = null }
        }

        override fun onBindingDied(name: ComponentName?) = drop()

        override fun onNullBinding(name: ComponentName?) = drop()
    }

    private fun drop() {
        synchronized(lock) {
            api = null
            if (bound) runCatching { app.unbindService(conn) }
            bound = false
            lock.notifyAll()
        }
    }

    /** The service, bound on first use; throws when Shard is missing. */
    private fun connect(): IShardConnector {
        synchronized(lock) {
            api?.let { return it }
            if (!bound) {
                val i = Intent(ACTION).setPackage(PACKAGE)
                bound = runCatching { app.bindService(i, conn, Context.BIND_AUTO_CREATE) }.getOrDefault(false)
                if (!bound) {
                    runCatching { app.unbindService(conn) }
                    throw IllegalStateException("Shard is not installed")
                }
            }
            val deadline = SystemClock.elapsedRealtime() + 5_000
            while (api == null) {
                val left = deadline - SystemClock.elapsedRealtime()
                if (left <= 0 || !bound) throw IllegalStateException("Shard does not answer")
                lock.wait(left)
            }
            return api!!
        }
    }

    override fun call(method: String, request: ByteArray): ByteArray {
        try {
            return connect().call(method, request)
        } catch (e: DeadObjectException) {
            synchronized(lock) { api = null }
            throw IllegalStateException("Shard stopped", e)
        }
    }
}
