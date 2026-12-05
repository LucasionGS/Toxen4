package dev.ionnet.toxen

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Toxen's activity. Extends audio_service's activity so the media service and
 * the UI share one Flutter engine, and answers the permission channel the
 * media session uses.
 */
class MainActivity : AudioServiceActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSIONS_CHANNEL)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "requestNotifications" -> result.success(requestNotifications())
          else -> result.notImplemented()
        }
      }
  }

  /**
   * Asks for POST_NOTIFICATIONS on Android 13+ so the playback notification
   * shows. Returns whether it was already granted; the answer to the dialog
   * isn't awaited, because playback works either way.
   */
  private fun requestNotifications(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
    val permission = Manifest.permission.POST_NOTIFICATIONS
    if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return true
    requestPermissions(arrayOf(permission), NOTIFICATIONS_REQUEST)
    return false
  }

  private companion object {
    const val PERMISSIONS_CHANNEL = "dev.ionnet.toxen/permissions"
    const val NOTIFICATIONS_REQUEST = 4101
  }
}
