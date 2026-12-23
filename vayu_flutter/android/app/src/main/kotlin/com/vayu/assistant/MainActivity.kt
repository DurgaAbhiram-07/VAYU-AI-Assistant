package com.vayu.assistant

import android.Manifest
import android.app.Activity
import android.app.SearchManager
import android.app.WallpaperManager
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.CalendarContract
import android.provider.ContactsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.vayu.assistant/device"
        private const val REQ_PICK_DOCUMENT = 4102
    }

    private var pendingFileResult: MethodChannel.Result? = null
    private var pendingLaunchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureLaunchAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchAction(intent)
    }

    private fun captureLaunchAction(intent: Intent?) {
        if (intent == null) return
        val explicit = intent.getStringExtra("vayu_action")
        if (!explicit.isNullOrBlank()) {
            pendingLaunchAction = explicit
        } else if (intent.action == Intent.ACTION_ASSIST) {
            pendingLaunchAction = "voice"
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vayu.assistant/reminders")
            .setMethodCallHandler { call, result ->
                val owner = call.argument<String>("owner") ?: ""
                val id = call.argument<String>("id") ?: ""
                try {
                    when (call.method) {
                        "schedule" -> result.success(ReminderNotifications.schedule(
                            this, owner, id, call.argument<Number>("at")?.toLong() ?: 0L
                        ))
                        "cancel" -> {
                            ReminderNotifications.cancel(this, owner, id)
                            result.success(true)
                        }
                        "cancelOwner" -> {
                            ReminderNotifications.cancelOwner(this, owner)
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("REMINDER_ERROR", e.message, null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playOrSearchMedia" -> {
                        val app = call.argument<String>("app")?.lowercase(Locale.ROOT)?.trim() ?: ""
                        val query = call.argument<String>("query")?.trim() ?: ""
                        result.success(handlePlayOrSearchMedia(app, query))
                    }
                    "findContactPhone" -> {
                        val name = call.argument<String>("name")?.trim() ?: ""
                        result.success(findContactPhone(name))
                    }
                    "openWhatsAppChat" -> {
                        val phone = call.argument<String>("phone")?.trim()
                        val message = call.argument<String>("message")?.trim() ?: ""
                        result.success(openWhatsAppChat(phone, message))
                    }
                    "openSmsComposer" -> {
                        val phone = call.argument<String>("phone")?.trim()
                        val message = call.argument<String>("message")?.trim() ?: ""
                        result.success(openSmsComposer(phone, message))
                    }
                    "dialContact" -> {
                        val phone = call.argument<String>("phone")?.trim()
                        result.success(dialNumber(phone))
                    }
                    "saveImageToGallery" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "vayu_studio_${System.currentTimeMillis()}.png"
                        val mimeType = call.argument<String>("mimeType") ?: "image/png"
                        result.success(saveImageToGallery(bytes, fileName, mimeType))
                    }
                    "setWallpaper" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        result.success(setWallpaperFromBytes(bytes))
                    }
                    "createCalendarEvent" -> {
                        val title = call.argument<String>("title")?.trim() ?: "V.A.Y.U Event"
                        val description = call.argument<String>("description")?.trim() ?: ""
                        val startTimeMs = call.argument<Number>("startTimeMs")?.toLong() ?: (System.currentTimeMillis() + 3600_000L)
                        val durationMin = call.argument<Number>("durationMinutes")?.toInt() ?: 60
                        result.success(createCalendarEvent(title, description, startTimeMs, durationMin))
                    }
                    "openSystemSetting" -> {
                        val setting = call.argument<String>("setting")?.lowercase(Locale.ROOT)?.trim() ?: ""
                        result.success(openSystemSetting(setting))
                    }
                    "consumePendingLaunchAction" -> {
                        val action = pendingLaunchAction
                        pendingLaunchAction = null
                        result.success(action)
                    }
                    "setKeepScreenOn" -> {
                        val enable = call.argument<Boolean>("enable") == true
                        runOnUiThread {
                            if (enable) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    "pickDocument" -> {
                        if (pendingFileResult != null) {
                            result.success(null)
                        } else {
                            pendingFileResult = result
                            val pickIntent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                            }
                            try {
                                startActivityForResult(pickIntent, REQ_PICK_DOCUMENT)
                            } catch (_: Exception) {
                                pendingFileResult = null
                                result.success(null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_DOCUMENT) {
            val callback = pendingFileResult
            pendingFileResult = null
            if (callback != null) {
                if (resultCode == Activity.RESULT_OK && data?.data != null) {
                    callback.success(readDocumentUri(data.data!!))
                } else {
                    callback.success(null)
                }
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun readDocumentUri(uri: Uri): Map<String, Any?> {
        var displayName = "Selected file"
        var sizeBytes = 0L
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameCol = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeCol = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameCol >= 0) {
                    displayName = cursor.getString(nameCol) ?: displayName
                }
                if (sizeCol >= 0 && !cursor.isNull(sizeCol)) {
                    sizeBytes = cursor.getLong(sizeCol)
                }
            }
        }

        val mime = contentResolver.getType(uri) ?: "application/octet-stream"
        val isImage = mime.startsWith("image/")
        val isPdf = mime == "application/pdf" || displayName.lowercase(Locale.ROOT).endsWith(".pdf")
        val textExts = listOf(".txt", ".md", ".json", ".csv", ".dart", ".py", ".js", ".ts", ".html", ".xml", ".yaml", ".yml", ".log")
        val isTextLike = mime.startsWith("text/") ||
            mime.contains("json") ||
            mime.contains("xml") ||
            textExts.any { displayName.lowercase(Locale.ROOT).endsWith(it) }

        var imageBytes: ByteArray? = null
        var fileBytes: ByteArray? = null
        var textContent: String? = null

        try {
            contentResolver.openInputStream(uri)?.use { stream ->
                if (isImage) {
                    val raw = stream.readBytes()
                    if (raw.size <= 4 * 1024 * 1024) {
                        imageBytes = raw
                    }
                } else if (isPdf) {
                    val raw = stream.readBytes()
                    if (raw.size <= 6 * 1024 * 1024) {
                        fileBytes = raw
                    }
                } else if (isTextLike) {
                    val buffer = ByteArray(16 * 1024)
                    val read = stream.read(buffer)
                    if (read > 0) {
                        textContent = String(buffer, 0, read, Charsets.UTF_8)
                    }
                }
            }
        } catch (_: Exception) {
        }

        return mapOf(
            "name" to displayName,
            "mime" to (if (isPdf) "application/pdf" else mime),
            "size" to sizeBytes,
            "imageBytes" to imageBytes,
            "fileBytes" to fileBytes,
            "textContent" to textContent,
        )
    }

    private fun tryLaunch(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (intent.resolveActivity(packageManager) != null) {
                startActivity(intent)
                true
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun handlePlayOrSearchMedia(app: String, query: String): Map<String, Any> {
        if (query.isEmpty()) {
            return mapOf("ok" to false, "detail" to "Empty query")
        }

        val encoded = Uri.encode(query)

        if (app.contains("youtube music")) {
            val ytMusicPkg = "com.google.android.apps.youtube.music"
            val playIntent = Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH).apply {
                setPackage(ytMusicPkg)
                putExtra(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
                putExtra(SearchManager.QUERY, query)
            }
            if (tryLaunch(playIntent)) {
                return mapOf("ok" to true, "mode" to "play", "detail" to "Playing \"$query\" on YouTube Music.")
            }
            val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://music.youtube.com/search?q=$encoded"))
            if (tryLaunch(webIntent)) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Opened YouTube Music for \"$query\".")
            }
        }

        if (app.contains("spotify")) {
            val spotifyPkg = "com.spotify.music"
            val playIntent = Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH).apply {
                setPackage(spotifyPkg)
                putExtra(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
                putExtra(SearchManager.QUERY, query)
            }
            if (tryLaunch(playIntent)) {
                return mapOf("ok" to true, "mode" to "play", "detail" to "Playing \"$query\" on Spotify.")
            }
            val deepLink = Intent(Intent.ACTION_VIEW, Uri.parse("spotify:search:$encoded")).apply {
                setPackage(spotifyPkg)
            }
            if (tryLaunch(deepLink)) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Opened Spotify search for \"$query\".")
            }
            val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://open.spotify.com/search/$encoded"))
            if (tryLaunch(webIntent)) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Opened Spotify for \"$query\".")
            }
        }

        if (app.contains("maps")) {
            val mapsPkg = "com.google.android.apps.maps"
            val geoIntent = Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q=$encoded")).apply {
                setPackage(mapsPkg)
            }
            if (tryLaunch(geoIntent)) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Opened Google Maps for \"$query\".")
            }
            val webMaps = Intent(Intent.ACTION_VIEW, Uri.parse("https://maps.google.com/?q=$encoded"))
            if (tryLaunch(webMaps)) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Opened Maps for \"$query\".")
            }
        }

        if (app.isEmpty() || app.contains("youtube")) {
            val ytPkg = "com.google.android.youtube"
            val playIntent = Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH).apply {
                setPackage(ytPkg)
                putExtra(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
                putExtra(SearchManager.QUERY, query)
            }
            if (tryLaunch(playIntent)) {
                return mapOf("ok" to true, "mode" to "play", "detail" to "Playing \"$query\" on YouTube.")
            }

            val searchIntent = Intent(Intent.ACTION_SEARCH).apply {
                setPackage(ytPkg)
                putExtra(SearchManager.QUERY, query)
            }
            if (tryLaunch(searchIntent)) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Searched YouTube for \"$query\".")
            }

            val ytWebUrl = Uri.parse("https://www.youtube.com/results?search_query=$encoded")
            val ytWebWithPkg = Intent(Intent.ACTION_VIEW, ytWebUrl).apply {
                setPackage(ytPkg)
            }
            if (tryLaunch(ytWebWithPkg) || tryLaunch(Intent(Intent.ACTION_VIEW, ytWebUrl))) {
                return mapOf("ok" to true, "mode" to "search", "detail" to "Opened YouTube search for \"$query\".")
            }
        }

        // Generic browser / Chrome search fallback
        val googleUrl = Uri.parse("https://www.google.com/search?q=$encoded")
        if (tryLaunch(Intent(Intent.ACTION_VIEW, googleUrl))) {
            return mapOf("ok" to true, "mode" to "search", "detail" to "Searched \"$query\".")
        }

        return mapOf("ok" to false, "detail" to "Could not search or play \"$query\".")
    }

    private fun findContactPhone(name: String): Map<String, String>? {
        if (name.isEmpty()) return null
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_CONTACTS,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) return null

        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER,
        )
        val selection = "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?"
        val selectionArgs = arrayOf("%$name%")

        var bestName: String? = null
        var bestRawNumber: String? = null
        var bestScore = Int.MAX_VALUE
        val targetLower = name.lowercase(Locale.ROOT)

        contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            null,
        )?.use { cursor ->
            val nameIdx = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val numIdx = cursor.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (cursor.moveToNext()) {
                val cName = cursor.getString(nameIdx)?.trim() ?: continue
                val cNum = cursor.getString(numIdx)?.trim() ?: continue
                if (cNum.isEmpty()) continue
                val cLower = cName.lowercase(Locale.ROOT)
                val score = when {
                    cLower == targetLower -> 0
                    cLower.startsWith(targetLower) -> 1
                    else -> 2 + cLower.length
                }
                if (score < bestScore) {
                    bestScore = score
                    bestName = cName
                    bestRawNumber = cNum
                }
            }
        }

        val raw = bestRawNumber ?: return null
        val normalized = normalizePhoneForWhatsApp(raw)
        if (normalized.isEmpty()) return null

        return mapOf(
            "displayName" to (bestName ?: name),
            "phone" to normalized,
            "rawNumber" to raw,
        )
    }

    private fun normalizePhoneForWhatsApp(raw: String): String {
        val cleaned = raw.replace(Regex("[^0-9+]"), "")
        if (cleaned.isEmpty()) return ""
        val noPlus = cleaned.removePrefix("+")
        val digitsOnly = noPlus.replace(Regex("^0+"), "")
        // If stored as a local 10-digit Indian mobile number, add 91 country code for wa.me
        if (digitsOnly.length == 10 && Locale.getDefault().country.equals("IN", ignoreCase = true)) {
            return "91$digitsOnly"
        }
        if (digitsOnly.length == 10) {
            return "91$digitsOnly"
        }
        return digitsOnly
    }

    private fun openWhatsAppChat(phone: String?, message: String): Map<String, Any> {
        val encodedText = Uri.encode(message)
        val cleanPhone = phone?.replace(Regex("[^0-9]"), "") ?: ""

        if (cleanPhone.isNotEmpty()) {
            val waUri = Uri.parse("https://api.whatsapp.com/send?phone=$cleanPhone&text=$encodedText")
            for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
                val targeted = Intent(Intent.ACTION_VIEW, waUri).apply { setPackage(pkg) }
                if (tryLaunch(targeted)) {
                    return mapOf("ok" to true, "direct" to true)
                }
            }
            if (tryLaunch(Intent(Intent.ACTION_VIEW, waUri))) {
                return mapOf("ok" to true, "direct" to true)
            }
        }

        // Fallback: open WhatsApp with the message pre-filled so the user picks the recipient and taps Send
        for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                setPackage(pkg)
                putExtra(Intent.EXTRA_TEXT, message)
            }
            if (tryLaunch(sendIntent)) {
                return mapOf("ok" to true, "direct" to false)
            }
        }

        return mapOf("ok" to false, "direct" to false)
    }

    private fun openSmsComposer(phone: String?, message: String): Boolean {
        val target = phone?.replace(Regex("[^0-9+]"), "") ?: ""
        val uri = if (target.isNotEmpty()) Uri.parse("smsto:$target") else Uri.parse("smsto:")
        val intent = Intent(Intent.ACTION_SENDTO, uri).apply {
            if (message.isNotEmpty()) {
                putExtra("sms_body", message)
            }
        }
        return tryLaunch(intent)
    }

    private fun dialNumber(phone: String?): Boolean {
        val target = phone?.replace(Regex("[^0-9+]"), "") ?: ""
        val uri = if (target.isNotEmpty()) Uri.parse("tel:$target") else Uri.parse("tel:")
        return tryLaunch(Intent(Intent.ACTION_DIAL, uri))
    }

    private fun saveImageToGallery(bytes: ByteArray?, fileName: String, mimeType: String): Boolean {
        if (bytes == null || bytes.isEmpty()) return false
        return try {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/VAYU Studio")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }
            val collection = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            val uri = contentResolver.insert(collection, values) ?: return false
            contentResolver.openOutputStream(uri)?.use { stream ->
                stream.write(bytes)
                stream.flush()
            } ?: return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun setWallpaperFromBytes(bytes: ByteArray?): Boolean {
        if (bytes == null || bytes.isEmpty()) return false
        return try {
            val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return false
            WallpaperManager.getInstance(applicationContext).setBitmap(bmp)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun createCalendarEvent(title: String, description: String, startMs: Long, durationMin: Int): Boolean {
        val endMs = startMs + (durationMin.coerceIn(15, 720) * 60_000L)
        val intent = Intent(Intent.ACTION_INSERT).apply {
            data = CalendarContract.Events.CONTENT_URI
            putExtra(CalendarContract.Events.TITLE, title)
            if (description.isNotEmpty()) {
                putExtra(CalendarContract.Events.DESCRIPTION, description)
            }
            putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMs)
            putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMs)
        }
        return tryLaunch(intent)
    }

    private fun openSystemSetting(setting: String): Boolean {
        val action = when {
            setting.contains("wifi") || setting.contains("wi-fi") -> Settings.ACTION_WIFI_SETTINGS
            setting.contains("bluetooth") -> Settings.ACTION_BLUETOOTH_SETTINGS
            setting.contains("display") || setting.contains("brightness") -> Settings.ACTION_DISPLAY_SETTINGS
            setting.contains("sound") || setting.contains("volume") -> Settings.ACTION_SOUND_SETTINGS
            setting.contains("location") || setting.contains("gps") -> Settings.ACTION_LOCATION_SOURCE_SETTINGS
            setting.contains("battery") -> Settings.ACTION_BATTERY_SAVER_SETTINGS
            else -> Settings.ACTION_SETTINGS
        }
        return tryLaunch(Intent(action))
    }
}
