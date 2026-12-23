package com.sandika.kasirpro

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Kelas sendiri supaya tidak bentrok dengan FileProvider milik plugin lain. */
class ReceiptFileProvider : FileProvider()

/** Mengirim gambar struk langsung ke chat WhatsApp pelanggan. */
class ReceiptShare(private val activity: Activity) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "whatsappApps" -> result.success(
                APPS.filter { activity.packageManager.getLaunchIntentForPackage(it) != null },
            )
            "whatsappImage" -> result.success(send(call))
            "deviceName" -> result.success(
                listOf(Build.MANUFACTURER.replaceFirstChar { it.uppercase() }, Build.MODEL).joinToString(" "),
            )
            else -> result.notImplemented()
        }
    }

    private fun send(call: MethodCall): Boolean {
        val app = call.argument<String>("package")?.takeIf { it in APPS } ?: return false
        val path = call.argument<String>("path") ?: return false
        return try {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.struk", File(path))
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                setPackage(app)
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                // "jid" membuka chat nomor itu. Tidak didokumentasikan WhatsApp:
                // bila suatu saat diabaikan, WhatsApp menampilkan daftar kontak.
                call.argument<String>("phone")?.let { putExtra("jid", "$it@s.whatsapp.net") }
                clipData = ClipData.newRawUri(null, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            activity.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        } catch (e: IllegalArgumentException) {
            false
        } catch (e: SecurityException) {
            false
        }
    }

    private companion object {
        val APPS = listOf("com.whatsapp", "com.whatsapp.w4b")
    }
}
