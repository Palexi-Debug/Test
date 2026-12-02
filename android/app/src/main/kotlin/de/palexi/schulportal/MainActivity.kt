package de.palexi.schulportal

import android.content.Intent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException


class MainActivity: FlutterFragmentActivity() {
    private val createFileCode = 1404
    private var filePath = ""

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val json = call.argument<String>("json")
                    if (json != null) {
                        ScheduleWidgetProvider.save(applicationContext, json)
                        ScheduleWidgetProvider.refreshAll(applicationContext)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "keepOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }
                "exitInfo" -> {
                    // Warum wurde der Prozess zuletzt beendet? (Android 11+)
                    val out = ArrayList<Map<String, Any?>>()
                    try {
                        if (android.os.Build.VERSION.SDK_INT >= 30) {
                            val am = getSystemService(android.content.Context.ACTIVITY_SERVICE)
                                as android.app.ActivityManager
                            val list = am.getHistoricalProcessExitReasons(packageName, 0, 3)
                            for (i in list) {
                                var trace = ""
                                // Nur bei "keine Reaktion" ist die Spur lesbarer Text.
                                if (i.reason == android.app.ApplicationExitInfo.REASON_ANR) {
                                    try {
                                        val st = i.traceInputStream
                                        if (st != null) {
                                            trace = st.bufferedReader().use { r ->
                                                r.readLines().take(60).joinToString("\n")
                                            }
                                        }
                                    } catch (e: Exception) {
                                    }
                                }
                                out.add(
                                    mapOf(
                                        "reason" to i.reason,
                                        "status" to i.status,
                                        "description" to (i.description ?: ""),
                                        "time" to i.timestamp,
                                        "importance" to i.importance,
                                        "trace" to trace,
                                    )
                                )
                            }
                        }
                    } catch (e: Exception) {
                    }
                    result.success(out)
                }
                "isInstalled" -> {
                    val pkg = call.argument<String>("package") ?: ""
                    val found = try {
                        packageManager.getPackageInfo(pkg, 0)
                        true
                    } catch (e: Exception) {
                        false
                    }
                    result.success(found)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STORAGE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveFile" -> {
                    filePath = call.argument<String>("filePath").toString()
                    createFile(call.argument<String>("fileName").toString(), call.argument<String>("mimeType").toString())
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            createFileCode -> {
                data?.data?.let { uri ->
                    try {
                        contentResolver.openFileDescriptor(uri, "w")?.use {
                            FileInputStream(filePath).use { inputStream ->
                                FileOutputStream(it.fileDescriptor).use { outputStream ->
                                    inputStream.copyTo(outputStream)
                                }
                            }
                        }
                    } catch (e: FileNotFoundException) {
                        e.printStackTrace()
                    } catch (e: IOException) {
                        e.printStackTrace()
                    }
                }
            }
        }
    }

    private fun createFile(fileName: String, mimeType: String) {
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        startActivityForResult(intent, createFileCode)
    }

    companion object {
        private const val STORAGE_CHANNEL = "io.github.lanis-mobile/storage"
        private const val WIDGET_CHANNEL = "de.palexi.schulportal/widget"
        private const val SCREEN_CHANNEL = "de.palexi.schulportal/screen"
    }
}
