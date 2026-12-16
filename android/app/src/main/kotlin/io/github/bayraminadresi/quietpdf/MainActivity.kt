package io.github.bayraminadresi.quietpdf

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.view.WindowManager
import java.io.FileOutputStream
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Native helpers for Quiet PDF. Nothing here uses the network.
 *
 * - pickPdf: Android's own file picker (no storage permission needed).
 * - importIncoming: the PDF from "Open with" / "Share".
 * - Both copy the PDF into the app's folder and name it by its SHA-256,
 *   so the same file opened from two places is recognised.
 * - saveTextFile / shareText: export highlights and notes.
 * - savePdf: save the opened PDF to a folder the user picks.
 */
class MainActivity : FlutterActivity() {
    private val channelName = "quiet_pdf/native"
    private val reqPick = 4101
    private val reqSave = 4102

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    private var incoming: Uri? = null
    private var pickResult: MethodChannel.Result? = null
    private var saveResult: MethodChannel.Result? = null
    private var saveText: String? = null
    private var saveFile: File? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) incoming = pdfUriFrom(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val uri = pdfUriFrom(intent) ?: return
        incoming = uri
        channel?.invokeMethod("onIncomingPdf", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel = ch
        ch.setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "importIncoming" -> {
                val uri = incoming
                val dir = call.argument<String>("dir")
                incoming = null
                if (uri == null || dir.isNullOrEmpty()) {
                    result.success(null)
                } else {
                    importAsync(uri, dir, result)
                }
            }
            "pickPdf" -> {
                if (pickResult != null) {
                    result.success(null)
                    return
                }
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/pdf"
                }
                try {
                    pickResult = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(i, reqPick)
                } catch (e: ActivityNotFoundException) {
                    pickResult = null
                    result.error("no_picker", e.message, null)
                }
            }
            "importUri" -> {
                val uri = call.argument<String>("uri")
                val dir = call.argument<String>("dir")
                if (uri.isNullOrEmpty() || dir.isNullOrEmpty()) {
                    result.success(null)
                } else {
                    importAsync(Uri.parse(uri), dir, result)
                }
            }
            "saveTextFile" -> {
                if (saveResult != null) {
                    result.success(false)
                    return
                }
                val name = call.argument<String>("name") ?: "notes.md"
                val mime = call.argument<String>("mime") ?: "text/markdown"
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mime
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                try {
                    saveResult = result
                    saveText = call.argument<String>("text") ?: ""
                    @Suppress("DEPRECATION")
                    startActivityForResult(i, reqSave)
                } catch (e: ActivityNotFoundException) {
                    saveResult = null
                    saveText = null
                    result.success(false)
                }
            }
            "savePdf" -> {
                val file = File(call.argument<String>("path") ?: "")
                if (saveResult != null || !file.isFile) {
                    result.success(false)
                    return
                }
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/pdf"
                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "document.pdf")
                }
                try {
                    saveResult = result
                    saveFile = file
                    @Suppress("DEPRECATION")
                    startActivityForResult(i, reqSave)
                } catch (e: ActivityNotFoundException) {
                    saveResult = null
                    saveFile = null
                    result.success(false)
                }
            }
            "shareText" -> {
                val text = call.argument<String>("text") ?: ""
                val subject = call.argument<String>("subject") ?: ""
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, text)
                    if (subject.isNotEmpty()) putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                try {
                    startActivity(Intent.createChooser(send, null))
                } catch (_: ActivityNotFoundException) {
                }
                result.success(null)
            }
            "apkPath" -> result.success(applicationInfo.sourceDir)
            "setKeepScreenOn" -> {
                val on = call.argument<Boolean>("on") == true
                if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                result.success(null)
            }
            "printPdf" -> {
                val path = call.argument<String>("path")
                val name = call.argument<String>("name") ?: "document"
                if (path.isNullOrEmpty() || !File(path).exists()) {
                    result.success(false)
                    return
                }
                try {
                    val pm = getSystemService(PRINT_SERVICE) as PrintManager
                    pm.print(name, PdfPrintAdapter(File(path), name), PrintAttributes.Builder().build())
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
            "openUrl" -> {
                val url = call.argument<String>("url") ?: ""
                val ok = try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                    true
                } catch (_: Exception) {
                    false
                }
                result.success(ok)
            }
            else -> result.notImplemented()
        }
    }

    @Deprecated("Uses the platform activity result API on purpose (FlutterActivity is not a ComponentActivity).")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            reqPick -> {
                val result = pickResult ?: return
                pickResult = null
                val uri = data?.data
                result.success(if (resultCode == Activity.RESULT_OK && uri != null) uri.toString() else null)
            }
            reqSave -> {
                val result = saveResult ?: return
                val text = saveText ?: ""
                val file = saveFile
                saveResult = null
                saveText = null
                saveFile = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    result.success(null) // cancelled
                    return
                }
                io.execute {
                    val ok = try {
                        contentResolver.openOutputStream(uri, "wt")?.use { out ->
                            if (file != null) file.inputStream().use { it.copyTo(out) }
                            else out.write(text.toByteArray(Charsets.UTF_8))
                        } != null
                    } catch (_: Exception) {
                        false
                    }
                    if (!ok) {
                        // Do not leave an empty or half written file behind.
                        try {
                            DocumentsContract.deleteDocument(contentResolver, uri)
                        } catch (_: Exception) {
                        }
                    }
                    main.post { result.success(ok) }
                }
            }
        }
    }

    private fun pdfUriFrom(intent: Intent?): Uri? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
                }
            }
            else -> null
        }
    }

    private fun importAsync(uri: Uri, dir: String, result: MethodChannel.Result) {
        io.execute {
            try {
                val map = importPdf(uri, File(dir))
                main.post { result.success(map) }
            } catch (e: NotPdfException) {
                main.post { result.error("not_pdf", "not a PDF", null) }
            } catch (e: Exception) {
                main.post { result.error("read_failed", e.message, null) }
            }
        }
    }

    private class NotPdfException : IOException()

    /** Copies [uri] into [dir] as <sha256>.pdf and returns id, name, path and size. */
    private fun importPdf(uri: Uri, dir: File): Map<String, Any> {
        dir.mkdirs()
        val name = displayName(uri)
        val tmp = File(dir, "import-${System.nanoTime()}.tmp")
        val digest = MessageDigest.getInstance("SHA-256")
        var size = 0L
        try {
            val input = contentResolver.openInputStream(uri) ?: throw IOException("cannot open")
            input.use { inp ->
                tmp.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    var first = true
                    while (true) {
                        val n = inp.read(buf)
                        if (n < 0) break
                        if (first && n > 0) {
                            // "%PDF" must appear near the start of the file.
                            val head = String(buf, 0, minOf(n, 1024), Charsets.ISO_8859_1)
                            if (!head.contains("%PDF")) throw NotPdfException()
                            first = false
                        }
                        digest.update(buf, 0, n)
                        out.write(buf, 0, n)
                        size += n
                    }
                }
            }
            if (size == 0L) throw NotPdfException()
            val id = digest.digest().joinToString("") { "%02x".format(it) }
            val target = File(dir, "$id.pdf")
            if (target.exists() && target.length() == size) {
                tmp.delete()
            } else if (!tmp.renameTo(target)) {
                tmp.copyTo(target, overwrite = true)
                tmp.delete()
            }
            return mapOf("id" to id, "name" to name, "path" to target.absolutePath, "size" to size)
        } finally {
            if (tmp.exists()) tmp.delete()
        }
    }

    /** Hands the PDF file as it is to Android's print framework (works with any printer service, offline). */
    private class PdfPrintAdapter(private val file: File, private val name: String) : PrintDocumentAdapter() {
        override fun onLayout(
            oldAttributes: PrintAttributes?,
            newAttributes: PrintAttributes,
            cancellationSignal: CancellationSignal?,
            callback: LayoutResultCallback,
            extras: Bundle?,
        ) {
            if (cancellationSignal?.isCanceled == true) {
                callback.onLayoutCancelled()
                return
            }
            val info = PrintDocumentInfo.Builder(if (name.endsWith(".pdf", true)) name else "$name.pdf")
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                .build()
            callback.onLayoutFinished(info, oldAttributes != newAttributes)
        }

        override fun onWrite(
            pages: Array<out PageRange>?,
            destination: ParcelFileDescriptor,
            cancellationSignal: CancellationSignal?,
            callback: WriteResultCallback,
        ) {
            try {
                file.inputStream().use { input ->
                    FileOutputStream(destination.fileDescriptor).use { output -> input.copyTo(output) }
                }
                if (cancellationSignal?.isCanceled == true) callback.onWriteCancelled()
                else callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
            } catch (e: Exception) {
                callback.onWriteFailed(e.message)
            }
        }
    }

    private fun displayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val v = c.getString(0)
                    if (!v.isNullOrBlank()) return v
                }
            }
        } catch (_: Exception) {
        }
        val last = uri.lastPathSegment?.substringAfterLast('/')
        return if (last.isNullOrBlank()) "document.pdf" else last
    }
}
