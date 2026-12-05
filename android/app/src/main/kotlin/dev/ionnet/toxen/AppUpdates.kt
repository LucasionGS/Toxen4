package dev.ionnet.toxen

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Self-update for APKs installed from GitHub releases (DIST-01), over the
 * `dev.ionnet.toxen/updates` channel that `AndroidUpdatePlatform` in Dart
 * calls. Dart downloads and checks the APK in [updateFolder]; this hands it to
 * Android's package installer through [UpdateFileProvider], which always asks
 * the user to confirm.
 *
 * Installing needs "Install unknown apps" for Toxen. Without it the settings
 * page opens, and the install continues once the user is back, which is why
 * [MainActivity] forwards its lifecycle here as it does for [StorageAccess].
 */
class AppUpdates(private val activity: Activity) {
  companion object {
    const val CHANNEL = "dev.ionnet.toxen/updates"
    const val FOLDER = "updates"
    const val APK_MIME_TYPE = "application/vnd.android.package-archive"

    // A download nobody installed within a day is stale: the next check fetches the newest one anyway
    private const val STALE_AFTER_MS = 24L * 60 * 60 * 1000
  }

  /** The APK waiting for the user to allow installs, and the call to answer. */
  private class PendingInstall(val file: File, val result: MethodChannel.Result)

  private var pending: PendingInstall? = null
  // Whether the settings page was shown, so the next resume is the user coming back
  private var leftForSettings = false
  private var openedSettings = false

  private val updateFolder: File
    get() = File(activity.cacheDir, FOLDER)

  fun attach(messenger: BinaryMessenger) {
    removeStaleDownloads()
    MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "updateFolder" -> {
          val folder = updateFolder
          if (folder.isDirectory || folder.mkdirs()) {
            result.success(folder.absolutePath)
          } else {
            result.error("noFolder", "Couldn't create ${folder.absolutePath}", null)
          }
        }
        "isMeteredNetwork" -> result.success(isMetered())
        "installPackage" -> install(call.argument<String>("path"), result)
        else -> result.notImplemented()
      }
    }
  }

  private fun isMetered(): Boolean {
    val manager = activity.getSystemService(ConnectivityManager::class.java) ?: return false
    return manager.isActiveNetworkMetered
  }

  private fun canInstall(): Boolean =
    Build.VERSION.SDK_INT < Build.VERSION_CODES.O || activity.packageManager.canRequestPackageInstalls()

  private fun install(path: String?, result: MethodChannel.Result) {
    val file = apkInUpdateFolder(path)
    if (file == null) {
      result.error("invalidPath", "Only a downloaded APK in the update folder can be installed", null)
      return
    }
    if (canInstall()) {
      launchInstaller(file, result)
      return
    }
    // A second request while one waits replaces it; the first gets a no
    decline()
    pending = PendingInstall(file, result)
    openSettings()
  }

  /**
   * [path] as a file, when it is an existing APK directly inside [updateFolder].
   * Nothing else is ever shared with the installer.
   */
  private fun apkInUpdateFolder(path: String?): File? {
    if (path == null) return null
    val file = File(path).canonicalFile
    if (file.parentFile != updateFolder.canonicalFile) return null
    if (!file.name.endsWith(".apk") || !file.isFile) return null
    return file
  }

  private fun launchInstaller(file: File, result: MethodChannel.Result) {
    try {
      val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
      val intent = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(uri, APK_MIME_TYPE)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
      }
      activity.startActivity(intent)
      result.success(true)
    } catch (_: ActivityNotFoundException) {
      result.error("noInstaller", "This device has no package installer for APK files", null)
    } catch (error: IllegalArgumentException) {
      result.error("invalidPath", error.message, null)
    }
  }

  /** Opens "Install unknown apps" for Toxen, or answers no when the page doesn't exist. */
  private fun openSettings() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      try {
        activity.startActivity(
          Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.fromParts("package", activity.packageName, null),
          ),
        )
        openedSettings = true
        leftForSettings = false
        return
      } catch (_: ActivityNotFoundException) {
        // Answered below
      }
    }
    answer()
  }

  private fun removeStaleDownloads() {
    val cutoff = System.currentTimeMillis() - STALE_AFTER_MS
    updateFolder.listFiles()?.forEach { if (it.lastModified() < cutoff) it.deleteRecursively() }
  }

  fun onPause() {
    if (openedSettings) leftForSettings = true
  }

  fun onResume() {
    if (!openedSettings || !leftForSettings) return
    openedSettings = false
    leftForSettings = false
    answer()
  }

  /**
   * Answers the open request, if any, so Dart never waits on an activity
   * that is gone.
   */
  fun onDestroy() {
    openedSettings = false
    decline()
  }

  /** Continues the waiting install when the user allowed it, or answers no. */
  private fun answer() {
    val waiting = pending ?: return
    pending = null
    if (canInstall()) {
      launchInstaller(waiting.file, waiting.result)
    } else {
      waiting.result.success(false)
    }
  }

  private fun decline() {
    val waiting = pending ?: return
    pending = null
    waiting.result.success(false)
  }
}

/**
 * Shares downloaded updates from the cache's `updates` folder with the package
 * installer (`res/xml/update_paths.xml`). A subclass, so its manifest entry
 * can't clash with a plugin's own `FileProvider`.
 */
class UpdateFileProvider : FileProvider()
