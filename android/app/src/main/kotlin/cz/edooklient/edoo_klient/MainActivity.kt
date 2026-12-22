package cz.edooklient.edoo_klient

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// Vlastní třída, aby se v manifestu nepřela s providerem webview pluginu.
class UpdateFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "edoo/update").setMethodCallHandler { call, result ->
            if (call.method != "install") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                // O povolení instalace z neznámých zdrojů si Android při
                // prvním použití řekne sám.
                view(
                    File(call.arguments as String),
                    "application/vnd.android.package-archive"
                )
                result.success(null)
            } catch (e: Exception) {
                result.error("install", e.message, null)
            }
        }

        MethodChannel(messenger, "edoo/files").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "open" -> {
                        val file = File(call.argument<String>("path")!!)
                        view(file, mimeOf(file, call.argument<String>("mime")))
                    }
                    "link" -> {
                        val uri = Uri.parse(call.arguments as String)
                        require(uri.scheme in setOf("http", "https", "mailto", "tel"))
                        startActivity(
                            Intent(Intent.ACTION_VIEW, uri)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                    }
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                result.success(true)
            } catch (e: ActivityNotFoundException) {
                result.success(false)
            } catch (e: Exception) {
                result.error("files", e.message, null)
            }
        }
    }

    /// Server často posílá obecný typ → přednost má přípona souboru.
    private fun mimeOf(file: File, fromServer: String?): String =
        MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(file.extension.lowercase())
            ?: fromServer?.substringBefore(';')?.trim()?.ifEmpty { null }
            ?: "*/*"

    private fun view(file: File, mime: String) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, mime)
                .addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK
                )
        )
    }
}
