package com.onlypdfscanner

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.io.MemoryUsageSetting
import com.tom_roush.pdfbox.multipdf.PDFMergerUtility
import com.tom_roush.pdfbox.multipdf.Splitter
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.encryption.AccessPermission
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.pdmodel.encryption.StandardProtectionPolicy
import com.tom_roush.pdfbox.pdmodel.graphics.image.JPEGFactory
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class PdfBoxHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    init {
        PDFBoxResourceLoader.init(context.applicationContext)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPdfInfo" -> {
                val inputPath = call.argument<String>("inputPath")
                val password = call.argument<String>("password")
                if (inputPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "inputPath is required", null)
                    return
                }
                runAsync(result) { getPdfInfo(inputPath, password) }
            }

            "lockPdf" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val password = call.argument<String>("password")
                if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank() || password.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "inputPath, outputPath, and password are required", null)
                    return
                }
                runAsync(result) { lockPdf(inputPath, outputPath, password) }
            }

            "unlockPdf" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val password = call.argument<String>("password") ?: ""
                if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "inputPath and outputPath are required", null)
                    return
                }
                runAsync(result) { unlockPdf(inputPath, outputPath, password) }
            }

            "mergePdfs" -> {
                val inputPaths = call.argument<List<String>>("inputPaths")
                val outputPath = call.argument<String>("outputPath")
                if (inputPaths.isNullOrEmpty() || outputPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "inputPaths and outputPath are required", null)
                    return
                }
                runAsync(result) { mergePdfs(inputPaths, outputPath) }
            }

            "splitPdf" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputDir = call.argument<String>("outputDir")
                val baseName = call.argument<String>("baseName") ?: "split"
                val pages = call.argument<List<Int>>("pages")
                val splitAll = call.argument<Boolean>("splitAll") ?: false
                if (inputPath.isNullOrBlank() || outputDir.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "inputPath and outputDir are required", null)
                    return
                }
                runAsync(result) { splitPdf(inputPath, outputDir, baseName, pages, splitAll) }
            }

            "compressPdf" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val quality = call.argument<String>("quality") ?: "medium"
                if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "inputPath and outputPath are required", null)
                    return
                }
                runAsync(result) { compressPdf(inputPath, outputPath, quality) }
            }

            else -> result.notImplemented()
        }
    }

    private fun runAsync(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: InvalidPasswordException) {
                mainHandler.post {
                    result.error("INVALID_PASSWORD", "Incorrect password for PDF", null)
                }
            } catch (e: PdfToolException) {
                mainHandler.post {
                    result.error(e.code, e.message, null)
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("PDF_ERROR", e.message ?: "PDF processing failed", null)
                }
            }
        }
    }

    private fun getPdfInfo(inputPath: String, password: String?): Map<String, Any> {
        val file = File(inputPath)
        if (!file.exists()) {
            throw PdfToolException("FILE_NOT_FOUND", "PDF file does not exist")
        }

        return try {
            val doc = if (password != null) {
                PDDocument.load(file, password)
            } else {
                PDDocument.load(file)
            }
            doc.use {
                mapOf(
                    "pageCount" to it.numberOfPages,
                    "isEncrypted" to it.isEncrypted,
                    "fileSizeBytes" to file.length()
                )
            }
        } catch (e: InvalidPasswordException) {
            if (password == null) {
                mapOf(
                    "pageCount" to 0,
                    "isEncrypted" to true,
                    "fileSizeBytes" to file.length()
                )
            } else {
                throw e
            }
        }
    }

    private fun lockPdf(inputPath: String, outputPath: String, password: String): Map<String, Any> {
        val inputFile = File(inputPath)
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()

        val doc = try {
            PDDocument.load(inputFile)
        } catch (e: InvalidPasswordException) {
            throw PdfToolException("ALREADY_LOCKED", "This PDF is already password-protected")
        }

        return doc.use {
            if (it.isEncrypted) {
                throw PdfToolException("ALREADY_LOCKED", "This PDF is already password-protected")
            }
            val pageCount = it.numberOfPages
            val permissions = AccessPermission()
            val policy = StandardProtectionPolicy(password, password, permissions).apply {
                encryptionKeyLength = 128
            }
            it.protect(policy)
            it.save(outputFile)

            mapOf(
                "outputPath" to outputFile.absolutePath,
                "pageCount" to pageCount,
                "fileSizeBytes" to outputFile.length()
            )
        }
    }

    private fun unlockPdf(inputPath: String, outputPath: String, password: String): Map<String, Any> {
        val inputFile = File(inputPath)
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()

        val doc = PDDocument.load(inputFile, password)
        return doc.use {
            if (!it.isEncrypted) {
                throw PdfToolException("NOT_LOCKED", "This PDF is not password-protected")
            }
            val pageCount = it.numberOfPages
            it.isAllSecurityToBeRemoved = true
            it.save(outputFile)

            mapOf(
                "outputPath" to outputFile.absolutePath,
                "pageCount" to pageCount,
                "fileSizeBytes" to outputFile.length()
            )
        }
    }

    private fun mergePdfs(inputPaths: List<String>, outputPath: String): Map<String, Any> {
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()

        val merger = PDFMergerUtility().apply {
            destinationFileName = outputFile.absolutePath
        }

        for (path in inputPaths) {
            val file = File(path)
            if (!file.exists()) {
                throw PdfToolException("FILE_NOT_FOUND", "Missing input PDF: ${file.name}")
            }
            // Verify input is not encrypted before merging
            try {
                PDDocument.load(file).use { doc ->
                    if (doc.isEncrypted) {
                        throw PdfToolException(
                            "ENCRYPTED_INPUT",
                            "Unlock '${file.name}' before merging"
                        )
                    }
                }
            } catch (e: InvalidPasswordException) {
                throw PdfToolException(
                    "ENCRYPTED_INPUT",
                    "Unlock '${file.name}' before merging"
                )
            }
            merger.addSource(file)
        }

        merger.mergeDocuments(MemoryUsageSetting.setupTempFileOnly())

        val mergedCount = PDDocument.load(outputFile).use { it.numberOfPages }
        return mapOf(
            "outputPath" to outputFile.absolutePath,
            "pageCount" to mergedCount,
            "fileSizeBytes" to outputFile.length()
        )
    }

    private fun splitPdf(
        inputPath: String,
        outputDir: String,
        baseName: String,
        pages: List<Int>?,
        splitAll: Boolean
    ): List<Map<String, Any>> {
        val inputFile = File(inputPath)
        val outDirectory = File(outputDir).apply { mkdirs() }
        val results = mutableListOf<Map<String, Any>>()

        val srcDoc = try {
            PDDocument.load(inputFile)
        } catch (e: InvalidPasswordException) {
            throw PdfToolException("ENCRYPTED_INPUT", "Unlock this PDF before splitting")
        }

        srcDoc.use { doc ->
            if (doc.isEncrypted) {
                throw PdfToolException("ENCRYPTED_INPUT", "Unlock this PDF before splitting")
            }

            if (splitAll) {
                val splitter = Splitter().apply { setSplitAtPage(1) }
                val splitDocs = splitter.split(doc)
                splitDocs.forEachIndexed { index, singleDoc ->
                    singleDoc.use { pageDoc ->
                        val pageNum = index + 1
                        val outFile = uniqueFile(outDirectory, "${baseName}_page_$pageNum.pdf")
                        pageDoc.save(outFile)
                        results.add(
                            mapOf(
                                "outputPath" to outFile.absolutePath,
                                "pageCount" to 1,
                                "fileSizeBytes" to outFile.length(),
                                "title" to outFile.name
                            )
                        )
                    }
                }
            } else {
                val validPages = (pages ?: emptyList())
                    .filter { it in 1..doc.numberOfPages }
                    .distinct()
                if (validPages.isEmpty()) {
                    throw PdfToolException("INVALID_PAGES", "No valid page numbers selected")
                }

                val outDoc = PDDocument()
                outDoc.use { target ->
                    for (pageNum in validPages) {
                        target.importPage(doc.getPage(pageNum - 1))
                    }
                    val outFile = uniqueFile(outDirectory, "${baseName}_split.pdf")
                    target.save(outFile)
                    results.add(
                        mapOf(
                            "outputPath" to outFile.absolutePath,
                            "pageCount" to validPages.size,
                            "fileSizeBytes" to outFile.length(),
                            "title" to outFile.name
                        )
                    )
                }
            }
        }

        return results
    }

    private fun compressPdf(
        inputPath: String,
        outputPath: String,
        quality: String
    ): Map<String, Any> {
        val inputFile = File(inputPath)
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()

        // Ensure not encrypted before opening with PdfRenderer
        try {
            PDDocument.load(inputFile).use { doc ->
                if (doc.isEncrypted) {
                    throw PdfToolException("ENCRYPTED_INPUT", "Unlock this PDF before compressing")
                }
            }
        } catch (e: InvalidPasswordException) {
            throw PdfToolException("ENCRYPTED_INPUT", "Unlock this PDF before compressing")
        }

        val (renderScale, jpegQuality) = when (quality.lowercase()) {
            "high" -> 1.8f to 0.88f
            "small" -> 1.0f to 0.45f
            else -> 1.35f to 0.68f // medium
        }

        val pfd = ParcelFileDescriptor.open(inputFile, ParcelFileDescriptor.MODE_READ_ONLY)
        pfd.use { descriptor ->
            val renderer = PdfRenderer(descriptor)
            renderer.use { pdfRenderer ->
                val outDoc = PDDocument()
                outDoc.use { targetDoc ->
                    val pageCount = pdfRenderer.pageCount
                    for (i in 0 until pageCount) {
                        val page = pdfRenderer.openPage(i)
                        page.use { pdfPage ->
                            val ptWidth = pdfPage.width.toFloat()
                            val ptHeight = pdfPage.height.toFloat()

                            val bmpWidth = max(1, (ptWidth * renderScale).roundToInt())
                            val bmpHeight = max(1, (ptHeight * renderScale).roundToInt())

                            val bitmap = Bitmap.createBitmap(
                                bmpWidth,
                                bmpHeight,
                                Bitmap.Config.ARGB_8888
                            )
                            try {
                                val canvas = Canvas(bitmap)
                                canvas.drawColor(Color.WHITE)
                                pdfPage.render(
                                    bitmap,
                                    null,
                                    null,
                                    PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY
                                )

                                val outPage = PDPage(PDRectangle(ptWidth, ptHeight))
                                targetDoc.addPage(outPage)
                                val pdImage = JPEGFactory.createFromImage(
                                    targetDoc,
                                    bitmap,
                                    jpegQuality
                                )
                                PDPageContentStream(targetDoc, outPage).use { stream ->
                                    stream.drawImage(pdImage, 0f, 0f, ptWidth, ptHeight)
                                }
                            } finally {
                                bitmap.recycle()
                            }
                        }
                    }

                    targetDoc.save(outputFile)
                    return mapOf(
                        "outputPath" to outputFile.absolutePath,
                        "pageCount" to pageCount,
                        "fileSizeBytes" to outputFile.length()
                    )
                }
            }
        }
    }

    private fun uniqueFile(dir: File, fileName: String): File {
        val dot = fileName.lastIndexOf('.')
        val base = if (dot > 0) fileName.substring(0, dot) else fileName
        val ext = if (dot > 0) fileName.substring(dot) else ""
        var candidate = File(dir, fileName)
        var counter = 1
        while (candidate.exists()) {
            candidate = File(dir, "${base}_$counter$ext")
            counter++
        }
        return candidate
    }
}

private class PdfToolException(val code: String, message: String) : Exception(message)
