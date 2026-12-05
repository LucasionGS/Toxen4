package dev.ionnet.toxen

import android.content.Intent
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Toxen's activity. Extends audio_service's activity so the media service and
 * the UI share one Flutter engine.
 *
 * It also delivers `toxen://` links (DL-02) over the `dev.ionnet.toxen/instance`
 * channel that `ChannelAppInstance` reads. `singleTask` in the manifest keeps
 * one activity, so a link opened while Toxen runs arrives in [onNewIntent].
 *
 * [StorageAccess] answers the library folder's "All files access" requests, and
 * [AppUpdates] hands downloaded updates to the package installer.
 */
class MainActivity : AudioServiceActivity() {
  private val storageAccess = StorageAccess(this)
  private val appUpdates = AppUpdates(this)

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    storageAccess.attach(flutterEngine.dartExecutor.binaryMessenger)
    appUpdates.attach(flutterEngine.dartExecutor.binaryMessenger)
    val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, InstanceLinks.CHANNEL)
    channel.setMethodCallHandler { call, result ->
      when (call.method) {
        "getLaunchArguments" -> result.success(InstanceLinks.takeLaunchArguments())
        else -> result.notImplemented()
      }
    }
    InstanceLinks.channel = channel
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    // A restored activity's intent was already delivered before
    if (savedInstanceState == null) deliver(intent)
  }

  override fun onPause() {
    super.onPause()
    storageAccess.onPause()
    appUpdates.onPause()
  }

  override fun onResume() {
    super.onResume()
    storageAccess.onResume()
    appUpdates.onResume()
  }

  override fun onDestroy() {
    storageAccess.onDestroy()
    appUpdates.onDestroy()
    super.onDestroy()
  }

  override fun onRequestPermissionsResult(
    requestCode: Int,
    permissions: Array<String>,
    grantResults: IntArray,
  ) {
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    storageAccess.onRequestPermissionsResult(requestCode)
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    deliver(intent)
  }

  /**
   * Passes the `toxen://` link of [intent] on, if it has one. Reopening Toxen
   * from the recent apps replays the old intent, so that is skipped.
   */
  private fun deliver(intent: Intent?) {
    if (intent == null || intent.action != Intent.ACTION_VIEW) return
    if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
    val data = intent.data ?: return
    if (!data.scheme.equals(InstanceLinks.SCHEME, ignoreCase = true)) return
    InstanceLinks.arrived(listOf(data.toString()))
  }
}

/**
 * Links that arrived for the one Flutter engine, which audio_service caches for
 * the whole process, so this state lives as long as the engine does.
 */
private object InstanceLinks {
  const val CHANNEL = "dev.ionnet.toxen/instance"
  const val SCHEME = "toxen"

  var channel: MethodChannel? = null
  private val launchArguments = mutableListOf<String>()
  private var dartReady = false

  /**
   * The links that arrived before Dart asked. From now on links go straight
   * to Dart.
   */
  fun takeLaunchArguments(): List<String> {
    val arguments = launchArguments.toList()
    launchArguments.clear()
    dartReady = true
    return arguments
  }

  /**
   * Queues [arguments] until Dart asks for them, or forwards them once it has.
   */
  fun arrived(arguments: List<String>) {
    val target = channel
    if (dartReady && target != null) {
      target.invokeMethod("forwardArguments", arguments)
    } else {
      launchArguments.addAll(arguments)
    }
  }
}
