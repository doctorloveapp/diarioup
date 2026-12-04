package it.diarioup.diarioup

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.webkit.MimeTypeMap
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/** Local, serial and bounded PDF and image processing. */
class CircularPdfChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "diarioup/circular_pdf")
    private var saveResult: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null
    @Volatile private var closed = false

    init {
        // A crash cannot leave decrypted originals indefinitely in the cache.
        clearTemporaryPdfs()
        PDFBoxResourceLoader.init(activity.applicationContext)
        channel.setMethodCallHandler { call, result ->
            if (call.method == "clearTemporaryFiles") {
                worker.execute {
                    val cleared = clearTemporaryPdfs()
                    main.post {
                        if (!closed) {
                            if (cleared) result.success(null)
                            else result.error("pdf_cache", "Pulizia PDF non riuscita.", null)
                        }
                    }
                }
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            if (bytes == null || bytes.size > 20 * 1024 * 1024 || bytes.isEmpty()) {
                result.error("invalid_attachment", "Allegato non disponibile o troppo grande.", null)
            } else if (call.method == "save") {
                if (saveResult != null) {
                    result.error("busy", "Salvataggio già aperto.", null)
                } else {
                    saveResult = result
                    saveBytes = bytes
                    val name = (call.argument<String>("name") ?: "circolare.pdf")
                        .substringAfterLast('/').substringAfterLast('\\').trim().take(180)
                    activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = when (name.substringAfterLast('.', "").lowercase()) {
                            "xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
                            "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                            "odt" -> "application/vnd.oasis.opendocument.text"
                            "csv" -> "text/csv"
                            else -> MimeTypeMap.getSingleton()
                                .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
                                ?: "application/octet-stream"
                        }
                        putExtra(Intent.EXTRA_TITLE, name)
                    }, 19001)
                }
            } else {
                worker.execute {
                    try {
                        val output: Any = when (call.method) {
                            "extract" -> extractPages(bytes)
                            "render" -> renderBytes(bytes, call.argument<Int>("page") ?: 1)
                            "recognizeImage" -> recognizeImage(bytes)
                            "previewImage" -> withImage(bytes, ::encodeBitmap)
                            else -> throw IllegalArgumentException()
                        }
                        main.post { if (!closed) result.success(output) }
                    } catch (_: Exception) {
                        main.post { if (!closed) result.error("attachment_processing", "Elaborazione allegato non riuscita.", null) }
                    }
                }
            }
        }
    }

    private fun extractPages(bytes: ByteArray): List<Map<String, Any>> =
        try {
            extract(bytes)
        } catch (_: Exception) {
            // Even when text parsing fails, the platform may render the original.
            withRenderer(bytes) { renderer ->
                require(renderer.pageCount in 1..120)
                (1..renderer.pageCount).map { number ->
                    mapOf("number" to number, "text" to "", "ocr" to false)
                }
            }
        }

    private fun extract(bytes: ByteArray): List<Map<String, Any>> {
        PDDocument.load(bytes).use { document ->
            require(!document.isEncrypted && document.numberOfPages in 1..120)
            val stripper = PDFTextStripper()
            var length = 0
            var tess: TessBaseAPI? = null
            try {
                return (1..document.numberOfPages).map { number ->
                    check(!closed && !Thread.currentThread().isInterrupted)
                    stripper.startPage = number
                    stripper.endPage = number
                    var text = try {
                        stripper.getText(document).trim()
                    } catch (_: Exception) {
                        ""
                    }
                    var ocr = false
                    if (text.count { it.isLetterOrDigit() } < 12) {
                        ocr = true
                        try {
                            val recognizer = tess ?: createRecognizer().also { tess = it }
                            val image = renderBitmap(bytes, number, 1600)
                            try { text = recognize(recognizer, image) }
                            finally { image.recycle() }
                        } catch (_: Exception) {
                            // Keep the original openable even if this page's OCR fails.
                        }
                    }
                    length += text.length
                    require(length <= 3_000_000)
                    mapOf("number" to number, "text" to text, "ocr" to ocr)
                }
            } finally { tess?.recycle() }
        }
    }

    private fun createRecognizer(): TessBaseAPI {
        val root = File(activity.filesDir, "circular_ocr")
        val data = File(root, "tessdata/ita.traineddata")
        data.parentFile!!.mkdirs()
        if (!data.exists()) activity.assets.open("tessdata/ita.traineddata").use { input ->
            data.outputStream().use { input.copyTo(it) }
        }
        val recognizer = TessBaseAPI()
        if (!recognizer.init(root.absolutePath, "ita")) {
            recognizer.recycle()
            throw IllegalStateException()
        }
        return recognizer
    }

    private fun recognize(recognizer: TessBaseAPI, bitmap: Bitmap): String {
        try {
            recognizer.setImage(bitmap)
            return recognizer.getUTF8Text().orEmpty().trim().take(3_000_000)
        } finally { recognizer.clear() }
    }

    private fun recognizeImage(bytes: ByteArray): String = withImage(bytes) { bitmap ->
        val recognizer = createRecognizer()
        try { recognize(recognizer, bitmap) }
        finally { recognizer.recycle() }
    }

    private fun <T> withImage(bytes: ByteArray, action: (Bitmap) -> T): T {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        require(options.outMimeType in setOf("image/jpeg", "image/png"))
        val size = maxOf(options.outWidth, options.outHeight)
        require(options.outWidth > 0 && options.outHeight > 0 && size <= 32768)
        var sample = 1
        while (size / sample > 2400) sample *= 2
        options.inJustDecodeBounds = false
        options.inSampleSize = sample
        val bitmap = requireNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options))
        try { return action(bitmap) }
        finally { bitmap.recycle() }
    }

    private fun encodeBitmap(image: Bitmap): ByteArray = ByteArrayOutputStream().use { output ->
        check(image.compress(Bitmap.CompressFormat.PNG, 100, output))
        output.toByteArray()
    }

    private fun clearTemporaryPdfs(): Boolean {
        val files = activity.cacheDir.listFiles()
            ?.filter { it.isFile && it.name.startsWith("circular_pdf_") && it.extension == "pdf" }
            ?: return false
        var cleared = true
        for (file in files) {
            if (!file.delete() && file.exists()) cleared = false
        }
        return cleared
    }

    private fun <T> withRenderer(bytes: ByteArray, action: (PdfRenderer) -> T): T {
        val temp = File.createTempFile("circular_pdf_", ".pdf", activity.cacheDir)
        try {
            temp.outputStream().use { it.write(bytes) }
            val descriptor = ParcelFileDescriptor.open(temp, ParcelFileDescriptor.MODE_READ_ONLY)
            // Rendering can use the open descriptor after unlinking its file.
            if (!temp.delete()) {
                descriptor.close()
                throw IllegalStateException()
            }
            val renderer = try {
                PdfRenderer(descriptor)
            } catch (error: Exception) {
                descriptor.close()
                throw error
            }
            return renderer.use(action)
        } finally { temp.delete() }
    }

    private fun renderBitmap(bytes: ByteArray, page: Int, width: Int): Bitmap =
        withRenderer(bytes) { renderer ->
                    require(page in 1..renderer.pageCount && renderer.pageCount <= 120)
                    renderer.openPage(page - 1).use { source ->
                        val height = (width.toDouble() * source.height / source.width).toInt().coerceIn(1, 2400)
                        val image = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                        image.eraseColor(Color.WHITE)
                        source.render(image, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        image
                    }
        }

    private fun renderBytes(bytes: ByteArray, page: Int): ByteArray {
        val image = renderBitmap(bytes, page, 1200)
        try {
            return ByteArrayOutputStream().use { output ->
                image.compress(Bitmap.CompressFormat.PNG, 100, output)
                output.toByteArray()
            }
        } finally { image.recycle() }
    }

    fun onActivityResult(request: Int, status: Int, intent: Intent?): Boolean {
        if (request != 19001) return false
        val result = saveResult
        val bytes = saveBytes
        saveResult = null
        saveBytes = null
        val uri = intent?.data
        if (status != Activity.RESULT_OK || uri == null || bytes == null) {
            result?.success(false)
        } else worker.execute {
            try {
                activity.contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IllegalStateException()
                main.post { if (!closed) result?.success(true) }
            } catch (_: Exception) {
                main.post { if (!closed) result?.error("save_failed", "Salvataggio non riuscito.", null) }
            }
        }
        return true
    }

    fun close() {
        closed = true
        saveBytes = null
        saveResult?.success(false)
        saveResult = null
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
    }
}
