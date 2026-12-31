package dev.merdan.wallet

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hosts the Flutter UI and a small MethodChannel used by BackupService to write
 * durable, survives-uninstall backups into the public Downloads folder.
 *
 * On API >= 29 this goes through MediaStore (no storage permission needed); on
 * API <= 28 it writes the file directly, which needs WRITE_EXTERNAL_STORAGE
 * (declared with maxSdkVersion=28) granted at runtime on API 23-28 — see
 * [ensureStoragePermission], called when the user turns backups on. Backups land in
 * Download/Gapjyk/ with date-based names, so lexical-descending order is
 * newest-first — which is how [pruneDownloads] keeps only the most recent files.
 *
 * A fragment activity because the app lock's system prompt needs one.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "dev.merdan.wallet/backup"
    private val privacyChannelName = "dev.merdan.wallet/privacy"

    /** `FlutterShellArgs.ARG_KEY_TOGGLE_IMPELLER`, which is not public. */
    private val impellerExtra = "enable-impeller"

    /** Subfolder under public Downloads. Environment.DIRECTORY_DOWNLOADS is
     *  "Download", so the on-disk path is Download/Gapjyk. */
    private val relativeDir = Environment.DIRECTORY_DOWNLOADS + "/Gapjyk"
    private val mimeXlsx =
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

    /** Matches BackupService's file names; pruning touches nothing else. */
    private val backupPrefix = "gapjyk-backup-"
    private val backupSuffix = ".xlsx"

    private val storagePermissionRequest = 4242

    /** Reply for an in-flight storage permission request, if any. */
    private var pendingPermissionResult: MethodChannel.Result? = null

    /**
     * Draws with Skia where Impeller would use OpenGL: there it compiles every
     * shader before the first frame, which held the first launch after each
     * install or update for about 2 seconds. Phones on Vulkan keep Impeller.
     */
    override fun onCreate(savedInstanceState: Bundle?) {
        // A fragment activity takes the engine's arguments from the intent.
        // One already there was given by hand, to compare the two.
        if (impellerUsesOpenGl() && !intent.hasExtra(impellerExtra)) {
            intent.putExtra(impellerExtra, false)
        }
        super.onCreate(savedInstanceState)
    }

    /** The main cases in Flutter's `android_context_dynamic_impeller.cc`. */
    private fun impellerUsesOpenGl(): Boolean =
        Build.MANUFACTURER.equals("HUAWEI", ignoreCase = true) ||
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
                Build.HARDWARE.startsWith("mt", ignoreCase = true))

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            privacyChannelName,
        ).setMethodCallHandler { call, result ->
            if (call.method == "hideFromRecents") {
                hideFromRecents(call.arguments as Boolean)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName,
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "writeDownload" -> {
                        val fileName = call.argument<String>("fileName")!!
                        val bytes = call.argument<ByteArray>("bytes")!!
                        result.success(writeDownload(fileName, bytes))
                    }
                    "ensureStoragePermission" -> ensureStoragePermission(result)
                    "pruneDownloads" -> {
                        pruneDownloads(call.argument<Int>("keep") ?: 14)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("backup_error", e.message, null)
            }
        }
    }

    /**
     * Leaves the app's picture out of the recent-apps list. Before Android 13
     * only FLAG_SECURE does that, which blocks screenshots as well.
     */
    private fun hideFromRecents(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    /**
     * Replies true when the durable copy can be written: always on API >= 29
     * (MediaStore) and API < 23 (granted at install); otherwise once
     * WRITE_EXTERNAL_STORAGE is granted, prompting the user if needed. It used
     * to be declared but never requested, so on Android 6-9 every durable
     * write failed.
     */
    private fun ensureStoragePermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ||
            Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        // A newer request supersedes one still waiting on the dialog.
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
            storagePermissionRequest,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != storagePermissionRequest) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    /**
     * Writes [bytes] to Download/Gapjyk/[fileName], replacing any same-named
     * file so same-day backups overwrite instead of piling up as "name (1)".
     * Returns the resulting location (content uri or file path).
     */
    private fun writeDownload(fileName: String, bytes: ByteArray): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
            // Drop any existing same-name entry first; MediaStore would
            // otherwise de-duplicate by appending " (1)" to the display name.
            resolver.delete(
                collection,
                "${MediaStore.Downloads.DISPLAY_NAME}=? AND " +
                    "${MediaStore.Downloads.RELATIVE_PATH}=?",
                arrayOf(fileName, "$relativeDir/"),
            )
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeXlsx)
                put(MediaStore.Downloads.RELATIVE_PATH, relativeDir)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(collection, values)
                ?: throw IllegalStateException("MediaStore insert returned null")
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Could not open output stream")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri.toString()
        }
        // API <= 28: direct file write under public Downloads.
        val dir = File(
            Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_DOWNLOADS,
            ),
            "Gapjyk",
        )
        if (!dir.exists()) dir.mkdirs()
        val file = File(dir, fileName)
        file.writeBytes(bytes)
        return file.absolutePath
    }

    /**
     * Keeps only the newest [keep] Gapjyk backups. Filenames are date-based, so
     * sorting by display name descending yields newest-first and everything
     * past [keep] is deleted.
     */
    private fun pruneDownloads(keep: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
            val projection = arrayOf(MediaStore.Downloads._ID)
            val selection = "${MediaStore.Downloads.RELATIVE_PATH}=? AND " +
                "${MediaStore.Downloads.DISPLAY_NAME} LIKE ?"
            val args = arrayOf("$relativeDir/", "$backupPrefix%$backupSuffix")
            val sort = "${MediaStore.Downloads.DISPLAY_NAME} DESC"
            val ids = mutableListOf<Long>()
            resolver.query(collection, projection, selection, args, sort)
                ?.use { cursor ->
                    val idCol =
                        cursor.getColumnIndexOrThrow(MediaStore.Downloads._ID)
                    while (cursor.moveToNext()) ids.add(cursor.getLong(idCol))
                }
            ids.drop(keep).forEach { id ->
                resolver.delete(
                    ContentUris.withAppendedId(collection, id),
                    null,
                    null,
                )
            }
            return
        }
        val dir = File(
            Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_DOWNLOADS,
            ),
            "Gapjyk",
        )
        // Only our backups: anything else the user keeps in the folder stays.
        val files = dir.listFiles()
            ?.filter {
                it.isFile && it.name.startsWith(backupPrefix) &&
                    it.name.endsWith(backupSuffix)
            }
            ?.sortedByDescending { it.name } ?: return
        files.drop(keep).forEach { it.delete() }
    }
}
