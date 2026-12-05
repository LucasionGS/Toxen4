package dev.ionnet.toxen

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.storage.StorageManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * "All files access" for the library folder, over the `dev.ionnet.toxen/storage`
 * channel that `AndroidStorageAccess` in Dart calls.
 *
 * The library is read with `dart:io` paths, so a folder outside app storage
 * needs `MANAGE_EXTERNAL_STORAGE` on Android 11+ and the storage permissions
 * before that. [MainActivity] forwards its lifecycle and permission callbacks
 * here so a request is answered once the user is back.
 */
class StorageAccess(private val activity: Activity) {
  companion object {
    const val CHANNEL = "dev.ionnet.toxen/storage"
    const val PERMISSION_REQUEST = 4710

    private val LEGACY_PERMISSIONS = arrayOf(
      Manifest.permission.READ_EXTERNAL_STORAGE,
      Manifest.permission.WRITE_EXTERNAL_STORAGE,
    )
  }

  private var pending: MethodChannel.Result? = null
  // Whether the settings page was shown, so the next resume is the user coming back
  private var leftForSettings = false
  private var openedSettings = false

  fun attach(messenger: BinaryMessenger) {
    MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "hasAllFilesAccess" -> result.success(hasAccess())
        "requestAllFilesAccess" -> request(result)
        "storageVolumes" -> result.success(volumes())
        else -> result.notImplemented()
      }
    }
  }

  private fun hasAccess(): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      return Environment.isExternalStorageManager()
    }
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
    return LEGACY_PERMISSIONS.all {
      activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }
  }

  private fun request(result: MethodChannel.Result) {
    if (hasAccess()) {
      result.success(true)
      return
    }
    // A second request while one is open answers the first with what is known now
    answer()
    pending = result
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      openSettings()
    } else {
      activity.requestPermissions(LEGACY_PERMISSIONS, PERMISSION_REQUEST)
    }
  }

  /**
   * Opens Toxen's own "All files access" page, or the list of all apps on
   * devices that don't have the per-app page.
   */
  private fun openSettings() {
    val appPage = Intent(
      Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
      Uri.fromParts("package", activity.packageName, null),
    )
    val listPage = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
    for (intent in listOf(appPage, listPage)) {
      try {
        activity.startActivity(intent)
        openedSettings = true
        leftForSettings = false
        return
      } catch (_: ActivityNotFoundException) {
        // Try the next page
      }
    }
    answer()
  }

  /**
   * The root path of each mounted volume, keyed by the volume ID that the
   * folder picker's tree URIs use (`primary`, or the SD card's ID).
   */
  private fun volumes(): Map<String, String> {
    val roots = mutableMapOf<String, String>()
    @Suppress("DEPRECATION")
    roots["primary"] = Environment.getExternalStorageDirectory().absolutePath
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
      val manager = activity.getSystemService(StorageManager::class.java) ?: return roots
      for (volume in manager.storageVolumes) {
        val directory = volume.directory ?: continue
        val id = if (volume.isPrimary) "primary" else volume.uuid ?: continue
        roots[id] = directory.absolutePath
      }
    }
    return roots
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

  fun onRequestPermissionsResult(requestCode: Int) {
    if (requestCode == PERMISSION_REQUEST) answer()
  }

  /**
   * Answers the open request, if any, so Dart never waits on an activity
   * that is gone.
   */
  fun onDestroy() {
    openedSettings = false
    answer()
  }

  private fun answer() {
    val result = pending ?: return
    pending = null
    result.success(hasAccess())
  }
}
