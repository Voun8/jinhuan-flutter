package com.jinhuan.jinhuan_app

import android.app.Dialog
import android.content.ContentValues
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.view.Gravity
import android.view.ViewGroup
import android.view.Window
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.MediaController
import android.widget.ProgressBar
import android.widget.VideoView
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jinhuan/media_save")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "playVideo" -> {
            val url = call.argument<String>("url")
            if (url.isNullOrBlank()) {
              result.error("INVALID_URL", "无效的视频地址", null)
              return@setMethodCallHandler
            }
            runOnUiThread {
              showNativeVideoDialog(url)
              result.success(true)
            }
          }

          "saveVideoFile" -> {
            val path = call.argument<String>("path")
            val filename = call.argument<String>("filename")
              ?: call.argument<String>("name")
              ?: "jinhuan_${System.currentTimeMillis()}.mp4"
            val mime = call.argument<String>("mime")
              ?: if (filename.endsWith(".mov", ignoreCase = true)) {
                "video/quicktime"
              } else {
                "video/mp4"
              }
            if (path.isNullOrBlank()) {
              result.error("INVALID_ARGS", "视频文件路径为空", null)
              return@setMethodCallHandler
            }
            Thread {
              try {
                val srcFile = File(path)
                if (!srcFile.exists()) {
                  runOnUiThread { result.error("NOT_FOUND", "视频临时文件不存在", null) }
                  return@Thread
                }
                val values = ContentValues().apply {
                  put(MediaStore.Video.Media.DISPLAY_NAME, filename)
                  put(MediaStore.Video.Media.MIME_TYPE, mime)
                  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(
                      MediaStore.Video.Media.RELATIVE_PATH,
                      "${Environment.DIRECTORY_MOVIES}/Jinhuan"
                    )
                    put(MediaStore.Video.Media.IS_PENDING, 1)
                  }
                }
                val resolver = applicationContext.contentResolver
                val uri = resolver.insert(
                  MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                  values
                ) ?: throw IllegalStateException("无法创建相册视频条目")

                try {
                  resolver.openOutputStream(uri)?.use { out ->
                    srcFile.inputStream().use { input ->
                      input.copyTo(out, bufferSize = 64 * 1024)
                    }
                  } ?: throw IllegalStateException("无法写入视频文件")
                } catch (writeError: Exception) {
                  resolver.delete(uri, null, null)
                  throw writeError
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                  values.clear()
                  values.put(MediaStore.Video.Media.IS_PENDING, 0)
                  resolver.update(uri, values, null, null)
                }
                runOnUiThread { result.success(true) }
              } catch (e: Exception) {
                runOnUiThread {
                  result.error("SAVE_FAILED", e.message ?: "保存视频失败", null)
                }
              }
            }.start()
          }

          "saveImage" -> {
            val bytes = call.argument<ByteArray>("bytes")
            val filename = call.argument<String>("filename")
              ?: call.argument<String>("name")
              ?: "jinhuan_${System.currentTimeMillis()}.jpg"
            val mime = call.argument<String>("mime") ?: "image/jpeg"
            if (bytes == null || bytes.isEmpty()) {
              result.error("INVALID_ARGS", "图片数据为空", null)
              return@setMethodCallHandler
            }
            Thread {
              try {
                val values = ContentValues().apply {
                  put(MediaStore.Images.Media.DISPLAY_NAME, filename)
                  put(MediaStore.Images.Media.MIME_TYPE, mime)
                  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(
                      MediaStore.Images.Media.RELATIVE_PATH,
                      "${Environment.DIRECTORY_PICTURES}/Jinhuan"
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                  }
                }
                val resolver = applicationContext.contentResolver
                val uri = resolver.insert(
                  MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                  values
                ) ?: throw IllegalStateException("无法创建相册条目")
                try {
                  resolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IllegalStateException("无法写入相册文件")
                } catch (writeError: Exception) {
                  resolver.delete(uri, null, null)
                  throw writeError
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                  values.clear()
                  values.put(MediaStore.Images.Media.IS_PENDING, 0)
                  resolver.update(uri, values, null, null)
                }
                runOnUiThread { result.success(true) }
              } catch (e: Exception) {
                runOnUiThread {
                  result.error("SAVE_FAILED", e.message ?: "保存失败", null)
                }
              }
            }.start()
          }

          else -> result.notImplemented()
        }
      }

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jinhuan/app_updater")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "getAppInfo" -> {
            try {
              val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                  packageName,
                  android.content.pm.PackageManager.PackageInfoFlags.of(0)
                )
              } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
              }
              val buildNumber = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pkgInfo.longVersionCode.toInt()
              } else {
                @Suppress("DEPRECATION")
                pkgInfo.versionCode
              }
              result.success(
                mapOf(
                  "versionName" to (pkgInfo.versionName ?: "0.0.0"),
                  "buildNumber" to buildNumber,
                  "packageName" to packageName,
                  "cacheDir" to cacheDir.absolutePath,
                  "canInstallApk" to canRequestPackageInstallsCompat()
                )
              )
            } catch (e: Exception) {
              result.error("INFO_FAILED", e.message ?: "读取版本信息失败", null)
            }
          }

          "canInstallApk" -> {
            result.success(canRequestPackageInstallsCompat())
          }

          "openInstallSettings" -> {
            try {
              if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val intent = Intent(
                  Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                  Uri.parse("package:$packageName")
                ).apply {
                  addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
              }
              result.success(true)
            } catch (e: Exception) {
              result.error("SETTINGS_FAILED", e.message ?: "无法打开安装权限设置", null)
            }
          }

          "installApk" -> {
            val path = call.argument<String>("path")
            if (path.isNullOrBlank()) {
              result.error("INVALID_ARGS", "APK 路径为空", null)
              return@setMethodCallHandler
            }
            val apkFile = File(path)
            if (!apkFile.exists() || apkFile.length() <= 0L) {
              result.error("NOT_FOUND", "安装包文件不存在或已损坏", null)
              return@setMethodCallHandler
            }
            if (!canRequestPackageInstallsCompat()) {
              if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val permIntent = Intent(
                  Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                  Uri.parse("package:$packageName")
                ).apply {
                  addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(permIntent)
              }
              result.success("NEED_PERMISSION")
              return@setMethodCallHandler
            }
            try {
              val uri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                apkFile
              )
              val installIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
              }
              startActivity(installIntent)
              result.success("LAUNCHED")
            } catch (e: Exception) {
              result.error("INSTALL_FAILED", e.message ?: "调起系统安装器失败", null)
            }
          }

          else -> result.notImplemented()
        }
      }
  }

  private fun canRequestPackageInstallsCompat(): Boolean {
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      packageManager.canRequestPackageInstalls()
    } else {
      true
    }
  }

  private fun showNativeVideoDialog(url: String) {
    val dialog = Dialog(this, android.R.style.Theme_Black_NoTitleBar_Fullscreen)
    dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)

    val root = FrameLayout(this).apply {
      setBackgroundColor(Color.BLACK)
      layoutParams = ViewGroup.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.MATCH_PARENT
      )
    }

    val spinner = ProgressBar(this).apply {
      layoutParams = FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
        Gravity.CENTER
      )
    }

    val videoView = VideoView(this).apply {
      layoutParams = FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
        Gravity.CENTER
      )
    }

    val controller = MediaController(this)
    controller.setAnchorView(videoView)
    videoView.setMediaController(controller)
    videoView.setVideoURI(Uri.parse(url))
    videoView.setOnPreparedListener { mp ->
      spinner.visibility = android.view.View.GONE
      mp.isLooping = false
      videoView.start()
    }
    videoView.setOnErrorListener { _, _, _ ->
      spinner.visibility = android.view.View.GONE
      android.widget.Toast.makeText(this, "视频流加载失败，请重试", android.widget.Toast.LENGTH_SHORT).show()
      dialog.dismiss()
      true
    }

    val closeBtn = ImageButton(this).apply {
      setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
      setBackgroundColor(Color.parseColor("#66000000"))
      val density = resources.displayMetrics.density
      val pad = (10 * density).toInt()
      setPadding(pad, pad, pad, pad)
      layoutParams = FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
        Gravity.TOP or Gravity.END
      ).apply {
        val margin = (18 * density).toInt()
        setMargins(margin, (36 * density).toInt(), margin, margin)
      }
      setOnClickListener {
        videoView.stopPlayback()
        dialog.dismiss()
      }
    }

    root.addView(videoView)
    root.addView(spinner)
    root.addView(closeBtn)
    dialog.setContentView(root)
    dialog.setOnDismissListener { videoView.stopPlayback() }
    dialog.show()
  }
}
