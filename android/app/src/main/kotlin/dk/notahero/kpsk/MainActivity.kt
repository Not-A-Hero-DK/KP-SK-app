package dk.notahero.kpsk

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.provider.Settings
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val calendarExport = CalendarExport(this)

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == CalendarExport.PERMISSION_REQUEST) {
            calendarExport.finishPermissionRequest()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "kp_sk/calendar").setMethodCallHandler(calendarExport::handle)
        MethodChannel(messenger, "kp_sk/taxi_sms").setMethodCallHandler { call, result ->
            if (call.method != "compose") {
                result.notImplemented()
            } else {
                val recipient = call.argument<String>("recipient")
                val body = call.argument<String>("body")
                result.success(openTaxiSmsDraft(recipient, body))
            }
        }
        MethodChannel(messenger, "kp_sk/notification_settings").setMethodCallHandler { call, result ->
            if (call.method != "openSettings") {
                result.notImplemented()
            } else {
                result.success(openNotificationSettings(call.arguments as? String))
            }
        }

        MethodChannel(messenger, "kp_sk/development").setMethodCallHandler { call, result ->
            if (call.method != "isAndroidEmulator") {
                result.notImplemented()
            } else {
                val debuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                result.success(debuggable && Build.HARDWARE in setOf("ranchu", "goldfish"))
            }
        }
        val storage = SessionStorage(noBackupFilesDir)
        MethodChannel(
            messenger,
            "kp_sk/session",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            val origin = call.argument<String>("origin")
            if (origin == null) {
                result.error("session_storage", "Missing backend origin.", null)
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "read" -> result.success(storage.read(origin))
                    "write" -> {
                        storage.write(origin, call.argument<String>("cookie"))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("session_storage", "Could not access the saved session.", null)
            }
        }
    }

    // ACTION_SENDTO delegates to the user's messaging app without SMS permission.
    private fun openTaxiSmsDraft(recipient: String?, body: String?): Boolean {
        if (recipient == null || !recipient.matches(Regex("[+][0-9]{7,15}")) || body.isNullOrBlank()) {
            return false
        }
        val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$recipient")).apply {
            putExtra("sms_body", body)
        }
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    private fun openNotificationSettings(channelId: String?): Boolean {
        val appDetails = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", packageName, null)
        )
        val options = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val appNotifications = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
            if (channelId != null) {
                val channel = Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
                }
                listOf(channel, appNotifications, appDetails)
            } else {
                listOf(appNotifications, appDetails)
            }
        } else {
            listOf(appDetails)
        }
        for (intent in options) {
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Older Android versions and some phones expose only App info.
            } catch (_: SecurityException) {
                // Try the less specific settings page.
            }
        }
        return false
    }
}

private class SessionStorage(private val directory: File) {
    private val keyAlias = "kp_sk_session"

    private fun file(origin: String): AtomicFile {
        val hash = MessageDigest.getInstance("SHA-256").digest(origin.toByteArray())
        val name = Base64.encodeToString(hash, Base64.URL_SAFE or Base64.NO_WRAP)
        return AtomicFile(File(directory, "session-$name"))
    }

    private fun key(): SecretKey? = KeyStore.getInstance("AndroidKeyStore").run {
        load(null)
        getKey(keyAlias, null) as SecretKey?
    }

    private fun createKey(): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(
                    keyAlias,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build()
            )
            generateKey()
        }

    fun read(origin: String): String? {
        val file = file(origin)
        if (!file.baseFile.exists()) return null
        val key = key() ?: return null
        val contents = file.readFully()
        val iv = contents.copyOfRange(0, 12)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
        cipher.updateAAD(origin.toByteArray())
        return cipher.doFinal(contents, iv.size, contents.size - iv.size).toString(Charsets.UTF_8)
    }

    fun write(origin: String, cookie: String?) {
        val file = file(origin)
        if (cookie == null) {
            file.delete()
            check(!file.baseFile.exists())
            return
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key() ?: createKey())
        cipher.updateAAD(origin.toByteArray())
        val contents = cipher.iv + cipher.doFinal(cookie.toByteArray())
        val stream = file.startWrite()
        try {
            stream.write(contents)
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }
}
