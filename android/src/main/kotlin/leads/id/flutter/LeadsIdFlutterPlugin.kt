package leads.id.flutter

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import leads.id.sdk.LeadsID
import leads.id.sdk.LeadsIDConfig
import leads.id.sdk.LeadsIDErrorCode
import leads.id.sdk.LeadsIDException
import leads.id.sdk.LeadsIDStatus

/**
 * Thin bridge over the native [LeadsID] singleton.
 *
 * - Commands (Dart -> Kotlin) go through the Pigeon-generated [LeadsIdHostApi].
 * - The reactive `LeadsID.status` StateFlow is streamed to Dart over an
 *   [EventChannel].
 * - The return deep link is intercepted here (cold + warm start) so the host
 *   app does not have to wire it up. Because `handleReturnUri` is a no-op until
 *   `initialize` has set the config, a cold-start URI is buffered and replayed
 *   right after the first [initialize] call.
 */
class LeadsIdFlutterPlugin :
    FlutterPlugin,
    ActivityAware,
    LeadsIdHostApi,
    EventChannel.StreamHandler,
    PluginRegistry.NewIntentListener {

    private lateinit var appContext: Context
    private var eventChannel: EventChannel? = null

    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var statusJob: Job? = null

    private var initialized = false
    private var pendingReturnUri: Uri? = null

    // region FlutterPlugin

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        LeadsIdHostApi.setUp(binding.binaryMessenger, this)
        eventChannel = EventChannel(binding.binaryMessenger, STATUS_CHANNEL).also {
            it.setStreamHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        LeadsIdHostApi.setUp(binding.binaryMessenger, null)
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        statusJob?.cancel()
        statusJob = null
        scope.cancel()
    }

    // endregion

    // region EventChannel.StreamHandler (status StateFlow -> Dart)

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        statusJob?.cancel()
        statusJob = scope.launch {
            // StateFlow replays its current value to a new collector, so Dart
            // receives the latest state immediately on subscribe.
            LeadsID.status.collect { status ->
                events.success(status.toEventMap())
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        statusJob?.cancel()
        statusJob = null
    }

    // endregion

    // region LeadsIdHostApi (commands)

    override fun initialize(config: LeadsIdConfigMessage) {
        LeadsID.initialize(appContext, config.toNative())
        initialized = true
        pendingReturnUri?.let { uri ->
            LeadsID.handleReturnUri(uri)
            pendingReturnUri = null
        }
    }

    override fun openLink(): Boolean {
        val current = activity ?: return false
        return LeadsID.openLink(current)
    }

    override fun handleReturnUri(uri: String): Boolean =
        LeadsID.handleReturnUri(Uri.parse(uri))

    override fun prefetch() = LeadsID.prefetch()

    override fun isLinked(): Boolean = LeadsID.isLinked()

    override fun isReadyToOpen(): Boolean = LeadsID.isReadyToOpen()

    override fun getIdentityToken(): String =
        LeadsID.getIdentityToken().getOrElse { throw it.toFlutterError() }

    override fun getHiddenOffers(
        offers: List<Long>,
        mode: String,
        conversionStatus: String?,
        period: String,
        callback: (Result<List<Long>>) -> Unit,
    ) {
        scope.launch {
            LeadsID.getHiddenOffers(
                offers = offers,
                mode = mode,
                conversionStatus = conversionStatus,
                period = period,
            ).fold(
                onSuccess = { callback(Result.success(it)) },
                onFailure = { callback(Result.failure(it.toFlutterError())) },
            )
        }
    }

    override fun shutdown() {
        LeadsID.shutdown()
        initialized = false
        pendingReturnUri = null
    }

    // endregion

    // region ActivityAware (foreground activity + deep link interception)

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        bindActivity(binding)
        // Cold start: the app may have been launched by the return deep link.
        handleIntent(activity?.intent)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        bindActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        unbindActivity()
    }

    override fun onDetachedFromActivity() {
        unbindActivity()
    }

    override fun onNewIntent(intent: Intent): Boolean {
        // Warm start: config is already set, so handle immediately. Return false
        // so other listeners still receive the intent.
        handleIntent(intent)
        return false
    }

    // endregion

    private fun bindActivity(binding: ActivityPluginBinding) {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = binding
        activity = binding.activity
        binding.addOnNewIntentListener(this)
    }

    private fun unbindActivity() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
        activity = null
    }

    private fun handleIntent(intent: Intent?) {
        val data = intent?.data ?: return
        if (initialized) {
            LeadsID.handleReturnUri(data)
        } else {
            pendingReturnUri = data
        }
    }

    /**
     * Maps a native failure to a Pigeon [FlutterError]. For a [LeadsIDException]
     * the typed `code`/`message` are preserved so Dart can rebuild a
     * `LeadsIdException`; anything else falls back to `Unknown`.
     */
    private fun Throwable.toFlutterError(): FlutterError {
        val error = (this as? LeadsIDException)?.error
        return FlutterError(
            code = error?.code?.name ?: LeadsIDErrorCode.Unknown.name,
            message = error?.message ?: message,
            details = null,
        )
    }

    private fun LeadsIDStatus.toEventMap(): Map<String, Any?> = mapOf(
        "state" to state.name,
        "error" to error?.let {
            mapOf("code" to it.code.name, "message" to it.message)
        },
        "linkInfo" to linkInfo?.let {
            mapOf(
                "appId" to it.appId,
                "linkedAtMs" to it.linkedAtMs,
                "browserId" to it.browserId,
                "identifierType" to it.identifierType,
            )
        },
    )

    private fun LeadsIdConfigMessage.toNative(): LeadsIDConfig {
        val resolvedBootstrapUrl = bootstrapUrl
        return if (resolvedBootstrapUrl == null) {
            LeadsIDConfig(
                appId = appId,
                returnScheme = returnScheme,
                returnHost = returnHost,
                requestTimeoutMs = requestTimeoutMs,
                verifyBrowserUrl = verifyBrowserUrl,
                browserUrlCheckTimeoutMs = browserUrlCheckTimeoutMs,
                allowHttp = allowHttp,
            )
        } else {
            LeadsIDConfig(
                appId = appId,
                returnScheme = returnScheme,
                returnHost = returnHost,
                bootstrapUrl = resolvedBootstrapUrl,
                requestTimeoutMs = requestTimeoutMs,
                verifyBrowserUrl = verifyBrowserUrl,
                browserUrlCheckTimeoutMs = browserUrlCheckTimeoutMs,
                allowHttp = allowHttp,
            )
        }
    }

    private companion object {
        // Kept in sync with LeadsId._statusChannelName on the Dart side.
        const val STATUS_CHANNEL = "leads.id/flutter/status"
    }
}
