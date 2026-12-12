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
                        "reminderOptions" -> result.success(mapOf("mask" to AttendXReminder.mask(this), "lead" to AttendXReminder.lead(this)))
                        "setReminderOptions" -> {
                            val mask = call.argument<Int>("mask") ?: -1
                            val lead = call.argument<Int>("lead") ?: -1
                            if (mask !in 0..7 || lead !in listOf(5, 10, 15, 30)) { result.error("invalid", "Invalid reminder options.", null); return@setMethodCallHandler }
                            if (mask != 0 && Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                if (permissionResult != null) { result.error("busy", "Permission request in progress.", null); return@setMethodCallHandler }
                                requestedMask = mask; requestedLead = lead; permissionResult = result
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 8103)
                            } else { AttendXReminder.set(this, mask, lead); result.success(true) }
                        }
                        "syncReminders" -> {
                            AttendXReminder.sync(this, call.arguments as String); result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) { result.error("device", e.message ?: "Device operation failed", null) }
            }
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
        if (requestCode != 8103) return
        val callback = permissionResult ?: return
        permissionResult = null
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        if (granted) AttendXReminder.set(this, requestedMask, requestedLead)
        callback.success(granted)
    }
}
