package com.example.tarazyar

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private var workbookRequest: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tarazyar/workbook")
            .setMethodCallHandler { call, result ->
                when {
                    call.method != "pick" -> result.notImplemented()
                    workbookRequest != null -> result.error("busy", null, null)
                    else -> {
                        workbookRequest = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
                            }
                            startActivityForResult(intent, WORKBOOK_REQUEST_CODE)
                        } catch (_: Exception) {
                            workbookRequest = null
                            result.error("open", null, null)
                        }
                    }
                }
            }
    }

    @Deprecated("FlutterActivity forwards activity results through this callback.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != WORKBOOK_REQUEST_CODE) return
        val result = workbookRequest ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            workbookRequest = null
            result.success(null)
            return
        }

        // فایل فقط در حافظه خوانده می‌شود و قبل از رشد بافر سقف اندازه کنترل می‌شود.
        Thread {
            try {
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val output = ByteArrayOutputStream()
                    val buffer = ByteArray(8192)
                    var count = input.read(buffer)
                    while (count != -1) {
                        if (output.size() + count > MAX_WORKBOOK_BYTES) {
                            throw WorkbookTooLarge()
                        }
                        output.write(buffer, 0, count)
                        count = input.read(buffer)
                    }
                    output.toByteArray()
                } ?: error("File could not be opened")
                runOnUiThread {
                    workbookRequest = null
                    result.success(bytes)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    workbookRequest = null
                    result.error(if (error is WorkbookTooLarge) "size" else "open", null, null)
                }
            }
        }.start()
    }

    private class WorkbookTooLarge : Exception()

    companion object {
        private const val WORKBOOK_REQUEST_CODE = 761
        private const val MAX_WORKBOOK_BYTES = 2 * 1024 * 1024
    }
}
