package `in`.attendx.attendx

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingFile: MethodChannel.Result? = null
    private var payload: String? = null
    private var permissionResult: MethodChannel.Result? = null
    private var requestedMask = 0
    private var requestedLead = 10

    private var dailyPending = false

    // One contextual Android prompt after a semester has eligible classes.
    // Never ask again automatically after dismissal or refusal.
    private fun askForDailyPermission() {
        if (!dailyPending || !hasWindowFocus() || isFinishing || isDestroyed ||
            Build.VERSION.SDK_INT < 33 || permissionResult != null ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        val prefs = getSharedPreferences("attendx_reminder", MODE_PRIVATE)
        if (prefs.getBoolean("asked", false)) return
        prefs.edit().putBoolean("asked", true).apply()
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 8104)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) askForDailyPermission()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "in.attendx.attendx/device")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "saveFile", "openFile" -> {
                            if (pendingFile != null) { result.error("busy", "A file picker is already open.", null); return@setMethodCallHandler }
                            val saving = call.method == "saveFile"
                            payload = if (saving) call.argument<String>("contents") else null
                            if (saving && payload == null) { result.error("invalid", "Missing backup.", null); return@setMethodCallHandler }
                            pendingFile = result
                            val picker = Intent(if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = if (saving) "application/json" else "*/*"
                                if (saving) putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "AttendX.json")
                            }
                            try { startActivityForResult(picker, if (saving) 8101 else 8102) }
                            catch (e: Exception) { pendingFile = null; payload = null; throw e }
                        }
                        "appInfo" -> {
                            @Suppress("DEPRECATION")
                            val info = packageManager.getPackageInfo(packageName, 0)
                            @Suppress("DEPRECATION")
                            val build = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                            result.success(mapOf("version" to (info.versionName ?: "unknown"), "build" to build, "debug" to ((applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0)))
                        }
                        "claimDailyUpdateCheck" -> {
                            val prefs = getSharedPreferences("attendx_ui", MODE_PRIVATE)
                            val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date())
                            val allowed = prefs.getString("update_check_day", "") != today
                            if (allowed) prefs.edit().putString("update_check_day", today).apply()
                            result.success(allowed)
                        }
                        "openPublicLink" -> {
                            val url = android.net.Uri.parse(call.arguments as String)
                            val report = url.toString() == "https://attendx-web.pages.dev/contact#bug"
                            val release = Regex("""https://github[.]com/amritesh-ak/AttendX/releases/download/v[0-9]+[.][0-9]+[.][0-9]+/AttendX[.]apk""")
                            require(report || release.matches(url.toString()))
                            startActivity(Intent(Intent.ACTION_VIEW, url)); result.success(null)
                        }
                        "reminderOptions" -> result.success(mapOf("mask" to AttendXReminder.mask(this), "lead" to AttendXReminder.lead(this)))
                        "setReminderOptions" -> {
                            val mask = call.argument<Int>("mask") ?: -1
                            val lead = call.argument<Int>("lead") ?: -1
                            if (mask !in 0..7 || lead !in listOf(5, 10, 15, 30)) { result.error("invalid", "Invalid reminder options.", null); return@setMethodCallHandler }
                            if ((mask and 5 and AttendXReminder.mask(this).inv()) != 0 && Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                if (permissionResult != null) { result.error("busy", "Permission request in progress.", null); return@setMethodCallHandler }
                                requestedMask = mask; requestedLead = lead; permissionResult = result
                                getSharedPreferences("attendx_reminder", MODE_PRIVATE).edit().putBoolean("asked", true).apply()
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 8103)
                            } else { AttendXReminder.set(this, mask, lead); result.success(true) }
                        }
                        "readSetting" -> {
                            require(call.arguments == "theme")
                            result.success(getSharedPreferences("attendx_ui", MODE_PRIVATE).getString("theme", "system"))
                        }
                        "writeSetting" -> {
                            val value = call.argument<String>("value") ?: error("Missing theme")
                            require(call.argument<String>("key") == "theme" && value in listOf("system", "light", "dark"))
                            getSharedPreferences("attendx_ui", MODE_PRIVATE).edit().putString("theme", value).apply()
                            result.success(null)
                        }
                        "catalogCacheTime" -> {
                            val file = catalogFile(call.arguments as String)
                            result.success(if (file.isFile && file.length() <= 500_000) file.lastModified() else null)
                        }
                        "readCatalogCache" -> {
                            val file = catalogFile(call.arguments as String)
                            result.success(if (file.isFile && file.length() <= 500_000) file.readText(Charsets.UTF_8) else null)
                        }
                        "writeCatalogCache" -> {
                            val value = call.argument<String>("value") ?: error("Missing catalog")
                            require(value.toByteArray(Charsets.UTF_8).size <= 500_000)
                            val file = catalogFile(call.argument<String>("url") ?: error("Missing URL"))
                            val temp = java.io.File(file.parentFile, file.name + ".tmp")
                            temp.writeText(value, Charsets.UTF_8)
                            if (!temp.renameTo(file)) { temp.delete(); error("Cache write failed") }
                            file.parentFile?.listFiles()?.filter { it.extension == "json" }?.sortedByDescending { it.lastModified() }?.drop(12)?.forEach { it.delete() }
                            result.success(null)
                        }
                        "testNotification" -> result.success(AttendXReminder.test(this))
                        "syncReminders" -> {
                            dailyPending = AttendXReminder.sync(this, call.arguments as String)
                            askForDailyPermission()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) { result.error("device", e.message ?: "Device operation failed", null) }
            }
    }

    private fun catalogFile(url: String): java.io.File {
        require(url.startsWith("https://") && url.length <= 4096)
        val dir = java.io.File(filesDir, "catalog_cache")
        dir.mkdirs()
        val key = java.security.MessageDigest.getInstance("SHA-256").digest(url.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it.toInt() and 0xff) }
        return java.io.File(dir, "$key.json")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    @Deprecated("Activity result API used for compatibility with FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 8101 && requestCode != 8102) return
        val callback = pendingFile ?: return
        val text = payload
        pendingFile = null; payload = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { callback.success(if (requestCode == 8101) false else null); return }
        // File providers may be slow; do not block Flutter's UI thread.
        Thread {
            try {
                val value: Any = if (requestCode == 8101) {
                    val output = contentResolver.openOutputStream(uri, "wt") ?: error("Cannot open output file")
                    output.use { it.write((text ?: error("Missing backup")).toByteArray(Charsets.UTF_8)) }
                    true
                } else {
                    val input = contentResolver.openInputStream(uri) ?: error("Cannot open backup")
                    input.use {
                        val buffer = ByteArray(8192); val bytes = java.io.ByteArrayOutputStream()
                        while (true) {
                            val n = it.read(buffer); if (n < 0) break
                            if (bytes.size() + n > 12_000_000) error("Backup exceeds 12 MB")
                            bytes.write(buffer, 0, n)
                        }
                        bytes.toString("UTF-8")
                    }
                }
                runOnUiThread { callback.success(value) }
            } catch (e: Exception) { runOnUiThread { callback.error("file", e.message ?: "File operation failed", null) } }
        }.start()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 8104) {
            if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) AttendXReminder.schedule(this)
            return
        }
        if (requestCode != 8103) return
        val callback = permissionResult ?: return
        permissionResult = null
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        if (granted) AttendXReminder.set(this, requestedMask, requestedLead)
        callback.success(granted)
    }
}
