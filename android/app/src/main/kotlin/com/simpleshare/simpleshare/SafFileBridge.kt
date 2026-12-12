package com.simpleshare.simpleshare

import android.app.Activity
import android.app.DownloadManager
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Intent
import android.database.Cursor
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Size
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Storage Access Framework (SAF) bridge for Android document/folder picking,
 * nested directory creation, thumbnail loading, and bounded chunked streaming.
 */
class SafFileBridge(private val activity: Activity) {
    companion object {
        const val CHANNEL_NAME = "com.simpleshare/file_platform"
        private const val REQ_PICK_FILES = 9101
        private const val REQ_PICK_MEDIA = 9102
        private const val REQ_PICK_FOLDER = 9103
        private const val REQ_PICK_DEST_FOLDER = 9104
        private const val MAX_CHUNK_BYTES = 1048576 // 1 MiB bounded buffer ceiling
        private const val PART_SUFFIX = ".simpleshare.part"
        private const val DEFAULT_TREE_URI = "default://simpleshare"
    }

    private val defaultLocalDir: File by lazy {
        val base = activity.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: activity.filesDir
        File(base, "SimpleShare").apply { mkdirs() }
    }

    private val contentResolver: ContentResolver = activity.contentResolver
    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val nextStreamId = AtomicInteger(1)

    private val readStreams = ConcurrentHashMap<Int, InputStream>()
    private val writeStreams = ConcurrentHashMap<Int, ActiveWriteStream>()

    private var pendingPickerResult: MethodChannel.Result? = null
    private var pendingPickerCode: Int = 0

    private data class ActiveWriteStream(
        val outputStream: OutputStream,
        val digest: MessageDigest,
        val partUri: Uri,
        val parentDirUri: Uri,
        val baseName: String,
        var finalizedHex: String? = null,
        val isDefaultMediaStore: Boolean = false,
        val mediaRelativePath: String = "",
        val localPartFile: File? = null,
        val localTargetFile: File? = null,
    )

    fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFiles" -> launchFilePicker(
                allowMultiple = call.argument<Boolean>("allowMultiple") ?: true,
                mediaOnly = false,
                requestCode = REQ_PICK_FILES,
                result = result,
            )
            "pickMedia" -> launchFilePicker(
                allowMultiple = call.argument<Boolean>("allowMultiple") ?: true,
                mediaOnly = true,
                requestCode = REQ_PICK_MEDIA,
                result = result,
            )
            "pickFolder" -> launchTreePicker(REQ_PICK_FOLDER, writable = false, result = result)
            "pickDestinationFolder" -> launchTreePicker(REQ_PICK_DEST_FOLDER, writable = true, result = result)
            "canAccessTreeUri" -> {
                val uriStr = call.argument<String>("treeUri")
                result.success(canAccessTreeUri(uriStr))
            }
            "getTreeDisplayName" -> {
                val uriStr = call.argument<String>("treeUri")
                result.success(getTreeDisplayName(uriStr))
            }
            "getThumbnail" -> {
                val uriStr = call.argument<String>("uri") ?: ""
                val maxSize = call.argument<Int>("maxSize") ?: 128
                runAsync(result) { loadThumbnailBytes(uriStr, maxSize) }
            }
            "openRead" -> {
                val uriStr = call.argument<String>("uri") ?: ""
                val offset = (call.argument<Number>("offset") ?: 0L).toLong()
                runAsync(result) { openReadStream(uriStr, offset) }
            }
            "readChunk" -> {
                val streamId = call.argument<Int>("streamId") ?: -1
                val maxBytes = call.argument<Int>("maxBytes") ?: MAX_CHUNK_BYTES
                runAsync(result) { readChunkBytes(streamId, maxBytes) }
            }
            "closeRead" -> {
                val streamId = call.argument<Int>("streamId") ?: -1
                runAsync(result) {
                    closeReadStream(streamId)
                    true
                }
            }
            "getPartialLength" -> {
                val treeUri = call.argument<String>("treeUri") ?: ""
                val relativePath = call.argument<String>("relativePath") ?: ""
                runAsync(result) { getPartialLength(treeUri, relativePath) }
            }
            "createDirectory" -> {
                val treeUri = call.argument<String>("treeUri") ?: ""
                val relativePath = call.argument<String>("relativePath") ?: ""
                runAsync(result) {
                    if (treeUri == DEFAULT_TREE_URI) {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            File(defaultLocalDir, relativePath).mkdirs()
                        }
                    } else {
                        ensureDirectoryPath(Uri.parse(treeUri), relativePath)
                    }
                    true
                }
            }
            "openWrite" -> {
                val treeUri = call.argument<String>("treeUri") ?: ""
                val relativePath = call.argument<String>("relativePath") ?: ""
                val appendOffset = (call.argument<Number>("appendOffset") ?: 0L).toLong()
                runAsync(result) { openWriteStream(treeUri, relativePath, appendOffset) }
            }
            "writeChunk" -> {
                val streamId = call.argument<Int>("streamId") ?: -1
                val data = call.argument<ByteArray>("data") ?: ByteArray(0)
                runAsync(result) {
                    writeChunkBytes(streamId, data)
                    true
                }
            }
            "getWriteSha256" -> {
                val streamId = call.argument<Int>("streamId") ?: -1
                runAsync(result) { getWriteSha256Hex(streamId) }
            }
            "finalizeWrite" -> {
                val streamId = call.argument<Int>("streamId") ?: -1
                val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                val conflictPolicy = call.argument<String>("conflictPolicy") ?: "rename"
                runAsync(result) { finalizeWriteStream(streamId, mimeType, conflictPolicy) }
            }
            "abortWrite" -> {
                val streamId = call.argument<Int>("streamId") ?: -1
                runAsync(result) {
                    abortWriteStream(streamId)
                    true
                }
            }
            "checkConflict" -> {
                val treeUri = call.argument<String>("treeUri") ?: ""
                val relativePath = call.argument<String>("relativePath") ?: ""
                runAsync(result) { checkConflict(treeUri, relativePath) }
            }
            "openFolder" -> {
                val treeUri = call.argument<String>("treeUri")
                result.success(openFolderInSystem(treeUri))
            }
            "openDocumentUri" -> {
                val uriStr = call.argument<String>("uri")
                val mimeType = call.argument<String>("mimeType")
                result.success(openDocumentInSystem(uriStr, mimeType))
            }
            else -> result.notImplemented()
        }
    }

    private fun <T> runAsync(result: MethodChannel.Result, block: () -> T) {
        executor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: SecurityException) {
                mainHandler.post { result.error("PERMISSION_REVOKED", e.message ?: "Access revoked", null) }
            } catch (e: Exception) {
                mainHandler.post { result.error("SAF_IO_ERROR", e.message ?: "SAF error", null) }
            }
        }
    }

    private fun launchFilePicker(
        allowMultiple: Boolean,
        mediaOnly: Boolean,
        requestCode: Int,
        result: MethodChannel.Result,
    ) {
        if (pendingPickerResult != null) {
            result.error("PICKER_BUSY", "Another picker is already active.", null)
            return
        }
        pendingPickerResult = result
        pendingPickerCode = requestCode

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, allowMultiple)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            type = "*/*"
            if (mediaOnly) {
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "video/*"))
            }
        }
        activity.startActivityForResult(intent, requestCode)
    }

    private fun launchTreePicker(
        requestCode: Int,
        writable: Boolean,
        result: MethodChannel.Result,
    ) {
        if (pendingPickerResult != null) {
            result.error("PICKER_BUSY", "Another picker is already active.", null)
            return
        }
        pendingPickerResult = result
        pendingPickerCode = requestCode

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (writable) {
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            }
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        activity.startActivityForResult(intent, requestCode)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val result = pendingPickerResult ?: return false
        if (requestCode != pendingPickerCode) return false
        pendingPickerResult = null
        pendingPickerCode = 0

        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(null)
            return true
        }

        when (requestCode) {
            REQ_PICK_FILES, REQ_PICK_MEDIA -> {
                val uris = mutableListOf<Uri>()
                val clip = data.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) {
                        clip.getItemAt(i).uri?.let { uris.add(it) }
                    }
                } else {
                    data.data?.let { uris.add(it) }
                }
                executor.execute {
                    val items = uris.mapNotNull { uri ->
                        try {
                            contentResolver.takePersistableUriPermission(
                                uri,
                                Intent.FLAG_GRANT_READ_URI_PERMISSION,
                            )
                        } catch (_: Exception) {
                            // Some providers grant temporary read access without persistable flag.
                        }
                        queryDocumentMetadata(uri)
                    }
                    mainHandler.post { result.success(items) }
                }
                return true
            }
            REQ_PICK_FOLDER -> {
                val treeUri = data.data
                if (treeUri == null) {
                    result.success(null)
                    return true
                }
                executor.execute {
                    try {
                        contentResolver.takePersistableUriPermission(
                            treeUri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        )
                    } catch (_: Exception) {
                    }
                    val collected = traverseTree(treeUri)
                    mainHandler.post { result.success(collected) }
                }
                return true
            }
            REQ_PICK_DEST_FOLDER -> {
                val treeUri = data.data
                if (treeUri == null) {
                    result.success(null)
                    return true
                }
                try {
                    contentResolver.takePersistableUriPermission(
                        treeUri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                    )
                } catch (_: Exception) {
                }
                val name = getTreeDisplayName(treeUri.toString()) ?: "Selected Folder"
                result.success(mapOf("uri" to treeUri.toString(), "name" to name))
                return true
            }
        }
        return false
    }

    private fun queryDocumentMetadata(uri: Uri): Map<String, Any?>? {
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(
                uri,
                arrayOf(
                    OpenableColumns.DISPLAY_NAME,
                    OpenableColumns.SIZE,
                    DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                ),
                null,
                null,
                null,
            )
            if (cursor != null && cursor.moveToFirst()) {
                val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
                val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "file" else "file"
                val size = if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) cursor.getLong(sizeIdx) else 0L
                val modified = if (modIdx >= 0 && !cursor.isNull(modIdx)) cursor.getLong(modIdx) else null
                mapOf(
                    "uri" to uri.toString(),
                    "name" to name,
                    "size" to size,
                    "mimeType" to contentResolver.getType(uri),
                    "lastModified" to modified,
                )
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            cursor?.close()
        }
    }

    private fun traverseTree(treeUri: Uri): Map<String, Any?> {
        val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootDocUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, rootDocId)
        val rootName = querySingleString(
            rootDocUri,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        ) ?: "SharedFolder"

        val entries = mutableListOf<Map<String, Any?>>()
        var skippedCount = 0

        fun walk(parentDocId: String, relativePrefix: String) {
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
            var cursor: Cursor? = null
            try {
                cursor = contentResolver.query(
                    childrenUri,
                    arrayOf(
                        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                        DocumentsContract.Document.COLUMN_MIME_TYPE,
                        DocumentsContract.Document.COLUMN_SIZE,
                        DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                    ),
                    null,
                    null,
                    null,
                )
                if (cursor == null) {
                    skippedCount++
                    return
                }
                val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

                while (cursor.moveToNext()) {
                    val docId = cursor.getString(idIdx) ?: continue
                    val name = cursor.getString(nameIdx) ?: continue
                    val mime = cursor.getString(mimeIdx) ?: "application/octet-stream"
                    val relPath = "$relativePrefix/$name"

                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                        entries.add(
                            mapOf(
                                "type" to "directory",
                                "relativePath" to relPath,
                                "name" to name,
                            ),
                        )
                        walk(docId, relPath)
                    } else {
                        val size = if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) cursor.getLong(sizeIdx) else 0L
                        val modified = if (modIdx >= 0 && !cursor.isNull(modIdx)) cursor.getLong(modIdx) else null
                        val fileUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                        entries.add(
                            mapOf(
                                "type" to "file",
                                "uri" to fileUri.toString(),
                                "relativePath" to relPath,
                                "name" to name,
                                "size" to size,
                                "mimeType" to mime,
                                "lastModified" to modified,
                            ),
                        )
                    }
                }
            } catch (_: Exception) {
                skippedCount++
            } finally {
                cursor?.close()
            }
        }

        entries.add(
            mapOf(
                "type" to "directory",
                "relativePath" to rootName,
                "name" to rootName,
            ),
        )
        walk(rootDocId, rootName)

        return mapOf(
            "treeUri" to treeUri.toString(),
            "folderName" to rootName,
            "entries" to entries,
            "skippedCount" to skippedCount,
        )
    }

    private fun canAccessTreeUri(uriStr: String?): Boolean {
        if (uriStr.isNullOrBlank()) return false
        if (uriStr == DEFAULT_TREE_URI) return true
        return try {
            val uri = Uri.parse(uriStr)
            val rootDocId = DocumentsContract.getTreeDocumentId(uri)
            val rootUri = DocumentsContract.buildDocumentUriUsingTree(uri, rootDocId)
            val name = querySingleString(rootUri, DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            name != null
        } catch (_: Exception) {
            false
        }
    }

    private fun getTreeDisplayName(uriStr: String?): String? {
        if (uriStr.isNullOrBlank()) return null
        if (uriStr == DEFAULT_TREE_URI) {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                "Downloads/SimpleShare"
            } else {
                "SimpleShare"
            }
        }
        return try {
            val uri = Uri.parse(uriStr)
            val rootDocId = DocumentsContract.getTreeDocumentId(uri)
            val rootUri = DocumentsContract.buildDocumentUriUsingTree(uri, rootDocId)
            querySingleString(rootUri, DocumentsContract.Document.COLUMN_DISPLAY_NAME)
        } catch (_: Exception) {
            null
        }
    }

    private fun loadThumbnailBytes(uriStr: String, maxSize: Int): ByteArray? {
        return try {
            val uri = Uri.parse(uriStr)
            val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                contentResolver.loadThumbnail(uri, Size(maxSize, maxSize), null)
            } else {
                @Suppress("DEPRECATION")
                DocumentsContract.getDocumentThumbnail(
                    contentResolver,
                    uri,
                    android.graphics.Point(maxSize, maxSize),
                    null,
                )
            }
            if (bitmap == null) return null
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 75, out)
            bitmap.recycle()
            out.toByteArray()
        } catch (_: Exception) {
            null
        }
    }

    private fun openReadStream(uriStr: String, offset: Long): Int {
        val uri = Uri.parse(uriStr)
        val stream = contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Unable to open SAF input stream.")
        if (offset > 0) {
            var remaining = offset
            val skipBuf = ByteArray(16384)
            while (remaining > 0) {
                val skipped = stream.skip(remaining)
                if (skipped > 0) {
                    remaining -= skipped
                } else {
                    val read = stream.read(skipBuf, 0, minOf(skipBuf.size.toLong(), remaining).toInt())
                    if (read <= 0) break
                    remaining -= read
                }
            }
        }
        val id = nextStreamId.getAndIncrement()
        readStreams[id] = stream
        return id
    }

    private fun readChunkBytes(streamId: Int, maxBytes: Int): ByteArray? {
        val stream = readStreams[streamId] ?: return null
        val bounded = minOf(maxBytes, MAX_CHUNK_BYTES)
        val buffer = ByteArray(bounded)
        val count = stream.read(buffer)
        if (count <= 0) return null
        return if (count == bounded) buffer else buffer.copyOf(count)
    }

    private fun closeReadStream(streamId: Int) {
        readStreams.remove(streamId)?.let {
            try {
                it.close()
            } catch (_: Exception) {
            }
        }
    }

    private fun ensureDirectoryPath(treeUri: Uri, relativeDir: String): Uri {
        var currentDocId = DocumentsContract.getTreeDocumentId(treeUri)
        val segments = relativeDir.split('/').filter { it.isNotBlank() }
        for (segment in segments) {
            val existing = findChildDocument(treeUri, currentDocId, segment)
            currentDocId = if (existing != null && existing.second == DocumentsContract.Document.MIME_TYPE_DIR) {
                existing.first
            } else {
                val parentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, currentDocId)
                val createdUri = DocumentsContract.createDocument(
                    contentResolver,
                    parentUri,
                    DocumentsContract.Document.MIME_TYPE_DIR,
                    segment,
                ) ?: throw IllegalStateException("Failed to create folder: $segment")
                DocumentsContract.getDocumentId(createdUri)
            }
        }
        return DocumentsContract.buildDocumentUriUsingTree(treeUri, currentDocId)
    }

    private fun getPartialLength(treeUriStr: String, relativePath: String): Long {
        if (treeUriStr == DEFAULT_TREE_URI) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return 0L
            val partFile = File(defaultLocalDir, "$relativePath$PART_SUFFIX")
            return if (partFile.exists()) partFile.length() else 0L
        }
        val treeUri = Uri.parse(treeUriStr)
        val parts = relativePath.split('/').filter { it.isNotBlank() }
        if (parts.isEmpty()) return 0L
        var currentDocId = DocumentsContract.getTreeDocumentId(treeUri)
        for (i in 0 until parts.size - 1) {
            val child = findChildDocument(treeUri, currentDocId, parts[i]) ?: return 0L
            currentDocId = child.first
        }
        val partName = "${parts.last()}$PART_SUFFIX"
        val partChild = findChildDocument(treeUri, currentDocId, partName) ?: return 0L
        val partUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, partChild.first)
        return querySingleLong(partUri, DocumentsContract.Document.COLUMN_SIZE) ?: 0L
    }

    private fun checkConflict(treeUriStr: String, relativePath: String): Boolean {
        if (treeUriStr == DEFAULT_TREE_URI) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                return findDefaultMediaStoreUri(relativePath) != null
            }
            return File(defaultLocalDir, relativePath).exists()
        }
        val treeUri = Uri.parse(treeUriStr)
        val parts = relativePath.split('/').filter { it.isNotBlank() }
        if (parts.isEmpty()) return false
        var currentDocId = DocumentsContract.getTreeDocumentId(treeUri)
        for (i in 0 until parts.size - 1) {
            val child = findChildDocument(treeUri, currentDocId, parts[i]) ?: return false
            currentDocId = child.first
        }
        return findChildDocument(treeUri, currentDocId, parts.last()) != null
    }

    private fun findDefaultMediaStoreUri(relativePath: String): Uri? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val parts = relativePath.split('/').filter { it.isNotBlank() }
        if (parts.isEmpty()) return null
        val fileName = parts.last()
        val parentRel = if (parts.size > 1) parts.subList(0, parts.size - 1).joinToString("/") else ""
        val relDir = if (parentRel.isNotEmpty()) {
            "${Environment.DIRECTORY_DOWNLOADS}/SimpleShare/$parentRel/"
        } else {
            "${Environment.DIRECTORY_DOWNLOADS}/SimpleShare/"
        }
        val selection = "${MediaStore.Downloads.DISPLAY_NAME} = ? AND ${MediaStore.Downloads.RELATIVE_PATH} = ?"
        val args = arrayOf(fileName, relDir)
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                arrayOf(MediaStore.Downloads._ID),
                selection,
                args,
                null,
            )
            if (cursor != null && cursor.moveToFirst()) {
                val id = cursor.getLong(0)
                Uri.withAppendedPath(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id.toString())
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            cursor?.close()
        }
    }

    private fun openWriteStream(
        treeUriStr: String,
        relativePath: String,
        appendOffset: Long,
    ): Int {
        if (treeUriStr == DEFAULT_TREE_URI) {
            val parts = relativePath.split('/').filter { it.isNotBlank() }
            val fileName = parts.last()
            val parentRel = if (parts.size > 1) parts.subList(0, parts.size - 1).joinToString("/") else ""
            val digest = MessageDigest.getInstance("SHA-256")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val relDir = if (parentRel.isNotEmpty()) {
                    "${Environment.DIRECTORY_DOWNLOADS}/SimpleShare/$parentRel/"
                } else {
                    "${Environment.DIRECTORY_DOWNLOADS}/SimpleShare/"
                }
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                    put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream")
                    put(MediaStore.Downloads.RELATIVE_PATH, relDir)
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val itemUri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("Unable to create Downloads/SimpleShare file for $fileName")
                val rawStream = contentResolver.openOutputStream(itemUri, "w")
                    ?: throw IllegalStateException("Unable to open Downloads/SimpleShare output stream.")
                val outStream = BufferedOutputStream(rawStream, 262144)
                val streamId = nextStreamId.getAndIncrement()
                writeStreams[streamId] = ActiveWriteStream(
                    outputStream = outStream,
                    digest = digest,
                    partUri = itemUri,
                    parentDirUri = MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    baseName = fileName,
                    isDefaultMediaStore = true,
                    mediaRelativePath = relativePath,
                )
                return streamId
            } else {
                val targetFile = File(defaultLocalDir, relativePath)
                targetFile.parentFile?.mkdirs()
                val partFile = File(defaultLocalDir, "$relativePath$PART_SUFFIX")
                partFile.parentFile?.mkdirs()
                if (partFile.exists()) partFile.delete()
                val outStream = BufferedOutputStream(FileOutputStream(partFile), 262144)
                val streamId = nextStreamId.getAndIncrement()
                writeStreams[streamId] = ActiveWriteStream(
                    outputStream = outStream,
                    digest = digest,
                    partUri = Uri.fromFile(partFile),
                    parentDirUri = Uri.fromFile(defaultLocalDir),
                    baseName = fileName,
                    localPartFile = partFile,
                    localTargetFile = targetFile,
                )
                return streamId
            }
        }
        val treeUri = Uri.parse(treeUriStr)
        val parts = relativePath.split('/').filter { it.isNotBlank() }
        val fileName = parts.last()
        val parentRel = if (parts.size > 1) parts.subList(0, parts.size - 1).joinToString("/") else ""
        val parentDirUri = ensureDirectoryPath(treeUri, parentRel)
        val parentDocId = DocumentsContract.getDocumentId(parentDirUri)
        val partName = "$fileName$PART_SUFFIX"

        val existingPart = findChildDocument(treeUri, parentDocId, partName)
        val partUri: Uri
        val mode: String
        val digest = MessageDigest.getInstance("SHA-256")
        if (appendOffset > 0 && existingPart != null) {
            partUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, existingPart.first)
            // Hash the verified existing partial prefix before appending resumed bytes.
            var hashedPrefix = 0L
            contentResolver.openInputStream(partUri)?.use { inStream ->
                val buf = ByteArray(131072)
                while (hashedPrefix < appendOffset) {
                    val toRead = minOf(buf.size.toLong(), appendOffset - hashedPrefix).toInt()
                    val count = inStream.read(buf, 0, toRead)
                    if (count <= 0) break
                    digest.update(buf, 0, count)
                    hashedPrefix += count
                }
            } ?: throw IllegalStateException("Unable to read existing SAF partial file for resume.")
            if (hashedPrefix != appendOffset) {
                throw IllegalStateException(
                    "Existing SAF partial length ($hashedPrefix) is smaller than resume offset ($appendOffset).",
                )
            }
            mode = "wa"
        } else {
            if (existingPart != null) {
                val oldUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, existingPart.first)
                DocumentsContract.deleteDocument(contentResolver, oldUri)
            }
            partUri = DocumentsContract.createDocument(
                contentResolver,
                parentDirUri,
                "application/octet-stream",
                partName,
            ) ?: throw IllegalStateException("Unable to create staging file $partName")
            mode = "w"
        }

        val rawStream = contentResolver.openOutputStream(partUri, mode)
            ?: throw IllegalStateException("Unable to open SAF output stream.")
        val outStream = BufferedOutputStream(rawStream, 262144)

        val streamId = nextStreamId.getAndIncrement()
        writeStreams[streamId] = ActiveWriteStream(
            outputStream = outStream,
            digest = digest,
            partUri = partUri,
            parentDirUri = parentDirUri,
            baseName = fileName,
        )
        return streamId
    }

    private fun writeChunkBytes(streamId: Int, data: ByteArray) {
        val active = writeStreams[streamId]
            ?: throw IllegalStateException("Write stream $streamId is closed.")
        if (data.isNotEmpty()) {
            active.digest.update(data)
            active.outputStream.write(data)
        }
    }

    private fun getWriteSha256Hex(streamId: Int): String {
        val active = writeStreams[streamId]
            ?: throw IllegalStateException("Write stream $streamId is closed.")
        active.outputStream.flush()
        active.finalizedHex?.let { return it }
        val bytes = active.digest.digest()
        val hex = bytes.joinToString("") { "%02x".format(it) }
        active.finalizedHex = hex
        return hex
    }

    private fun finalizeWriteStream(
        streamId: Int,
        mimeType: String,
        conflictPolicy: String = "rename",
    ): String {
        val active = writeStreams.remove(streamId)
            ?: throw IllegalStateException("Write stream $streamId is closed.")
        active.outputStream.flush()
        active.outputStream.close()

        if (active.isDefaultMediaStore && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val existing = findDefaultMediaStoreUri(active.mediaRelativePath)
            if (existing != null && existing != active.partUri) {
                if (conflictPolicy == "skip") {
                    try { contentResolver.delete(active.partUri, null, null) } catch (_: Exception) {}
                    return existing.toString()
                } else if (conflictPolicy == "replace") {
                    try { contentResolver.delete(existing, null, null) } catch (_: Exception) {}
                }
            }
            val doneValues = ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
            }
            contentResolver.update(active.partUri, doneValues, null, null)
            return active.partUri.toString()
        }

        val localPart = active.localPartFile
        val localTarget = active.localTargetFile
        if (localPart != null && localTarget != null) {
            var target: File = localTarget
            if (target.exists()) {
                when (conflictPolicy) {
                    "skip" -> {
                        localPart.delete()
                        return Uri.fromFile(target).toString()
                    }
                    "replace" -> target.delete()
                    else -> {
                        val name = target.name
                        val dot = name.lastIndexOf('.')
                        val base = if (dot > 0) name.substring(0, dot) else name
                        val ext = if (dot > 0) name.substring(dot) else ""
                        var idx = 1
                        while (target.exists()) {
                            target = File(target.parentFile, "$base ($idx)$ext")
                            idx++
                        }
                    }
                }
            }
            localPart.renameTo(target)
            return Uri.fromFile(target).toString()
        }

        val parentDocId = DocumentsContract.getDocumentId(active.parentDirUri)
        val treeUri = DocumentsContract.buildTreeDocumentUri(
            active.partUri.authority,
            DocumentsContract.getTreeDocumentId(active.partUri),
        )
        val existingTarget = findChildDocument(treeUri, parentDocId, active.baseName)
        if (existingTarget != null) {
            when (conflictPolicy) {
                "skip" -> {
                    try {
                        DocumentsContract.deleteDocument(contentResolver, active.partUri)
                    } catch (_: Exception) {
                    }
                    return DocumentsContract.buildDocumentUriUsingTree(treeUri, existingTarget.first).toString()
                }
                "replace" -> {
                    val existingUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, existingTarget.first)
                    DocumentsContract.deleteDocument(contentResolver, existingUri)
                    val renamedUri = DocumentsContract.renameDocument(
                        contentResolver,
                        active.partUri,
                        active.baseName,
                    )
                    return (renamedUri ?: active.partUri).toString()
                }
            }
        }
        val resolvedName = resolveConflictName(treeUri, parentDocId, active.baseName)
        val renamedUri = DocumentsContract.renameDocument(
            contentResolver,
            active.partUri,
            resolvedName,
        )
        return (renamedUri ?: active.partUri).toString()
    }

    private fun abortWriteStream(streamId: Int) {
        val active = writeStreams.remove(streamId) ?: return
        try {
            active.outputStream.close()
        } catch (_: Exception) {
        }
        if (active.localPartFile != null) {
            try { active.localPartFile.delete() } catch (_: Exception) {}
            return
        }
        if (active.isDefaultMediaStore) {
            try { contentResolver.delete(active.partUri, null, null) } catch (_: Exception) {}
            return
        }
        try {
            DocumentsContract.deleteDocument(contentResolver, active.partUri)
        } catch (_: Exception) {
        }
    }

    private fun resolveConflictName(treeUri: Uri, parentDocId: String, desiredName: String): String {
        if (findChildDocument(treeUri, parentDocId, desiredName) == null) {
            return desiredName
        }
        val dotIndex = desiredName.lastIndexOf('.')
        val stem = if (dotIndex > 0) desiredName.substring(0, dotIndex) else desiredName
        val ext = if (dotIndex > 0) desiredName.substring(dotIndex) else ""
        var counter = 1
        while (counter < 1000) {
            val candidate = "$stem ($counter)$ext"
            if (findChildDocument(treeUri, parentDocId, candidate) == null) {
                return candidate
            }
            counter++
        }
        return "${stem}_${System.currentTimeMillis()}$ext"
    }

    private fun findChildDocument(
        treeUri: Uri,
        parentDocId: String,
        targetName: String,
    ): Pair<String, String>? {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(
                childrenUri,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                ),
                null,
                null,
                null,
            ) ?: return null
            val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            while (cursor.moveToNext()) {
                val name = cursor.getString(nameIdx)
                if (name == targetName) {
                    return Pair(cursor.getString(idIdx), cursor.getString(mimeIdx) ?: "")
                }
            }
            null
        } finally {
            cursor?.close()
        }
    }

    private fun querySingleString(uri: Uri, column: String): String? {
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(uri, arrayOf(column), null, null, null)
            if (cursor != null && cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(column)
                if (idx >= 0) cursor.getString(idx) else null
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            cursor?.close()
        }
    }

    private fun querySingleLong(uri: Uri, column: String): Long? {
        var cursor: Cursor? = null
        return try {
            cursor = contentResolver.query(uri, arrayOf(column), null, null, null)
            if (cursor != null && cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(column)
                if (idx >= 0 && !cursor.isNull(idx)) cursor.getLong(idx) else null
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            cursor?.close()
        }
    }

    fun resolveSharedUris(uris: List<Uri>): List<Map<String, Any?>> {
        return uris.mapNotNull { queryDocumentMetadata(it) }
    }

    private fun openDocumentInSystem(uriStr: String?, mimeType: String?): Boolean {
        if (uriStr.isNullOrBlank()) return false
        return try {
            val docUri = Uri.parse(uriStr)
            val resolvedMime = mimeType ?: contentResolver.getType(docUri) ?: "*/*"
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(docUri, resolvedMime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openFolderInSystem(treeUriStr: String?): Boolean {
        if (treeUriStr.isNullOrBlank()) return false
        if (treeUriStr == DEFAULT_TREE_URI) {
            return try {
                val intent = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                activity.startActivity(intent)
                true
            } catch (_: Exception) {
                false
            }
        }
        return try {
            val treeUri = Uri.parse(treeUriStr)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(treeUri, DocumentsContract.Document.MIME_TYPE_DIR)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun dispose() {
        for (id in readStreams.keys.toList()) {
            closeReadStream(id)
        }
        for (id in writeStreams.keys.toList()) {
            abortWriteStream(id)
        }
        executor.shutdown()
    }
}
