/// Flutter wrapper around the native LeadsID Android SDK.
///
/// The plugin is a thin bridge: all protocol logic (identifier resolution,
/// the signed bootstrap request, browser URL verification and Chrome Custom
/// Tabs) stays in the native AAR. Dart only forwards commands and observes
/// state.
///
/// Typical usage:
///
/// ```dart
/// await LeadsId.instance.initialize(const LeadsIdConfig(
///   appId: 'sample-app',
///   returnScheme: 'leadsidsample',
///   returnHost: 'linked',
/// ));
///
/// LeadsId.instance.status.listen((status) {
///   switch (status.state) {
///     case LeadsIdState.readyToOpen:
///       LeadsId.instance.openLink();
///     case LeadsIdState.linked:
///       // already linked
///     case LeadsIdState.failed:
///       debugPrint(status.error?.message);
///     default:
///       break;
///   }
/// });
/// ```
///
/// The return deep link is intercepted by the plugin automatically (cold and
/// warm start), so most apps never need to call [LeadsId.handleReturnUri]
/// themselves. The host app must still declare the matching `<intent-filter>`
/// and use `android:launchMode="singleTop"` — see the README.
library leads_id_flutter;

import 'dart:async';

import 'package:flutter/services.dart';

import 'src/leads_id_models.dart';
import 'src/messages.g.dart';

export 'src/leads_id_models.dart';

/// Entry point for the LeadsID SDK. Use [LeadsId.instance].
class LeadsId {
  LeadsId._();

  /// Singleton, mirroring the native `LeadsID` object.
  static final LeadsId instance = LeadsId._();

  /// Name of the EventChannel that streams the native `LeadsID.status`
  /// StateFlow. Kept in sync with `LeadsIdFlutterPlugin.STATUS_CHANNEL`.
  static const String _statusChannelName = 'leads.id/flutter/status';

  final LeadsIdHostApi _api = LeadsIdHostApi();
  final EventChannel _statusChannel = const EventChannel(_statusChannelName);
  final StreamController<LeadsIdStatus> _statusController =
      StreamController<LeadsIdStatus>.broadcast();

  StreamSubscription<dynamic>? _statusSubscription;
  LeadsIdStatus _currentStatus = const LeadsIdStatus(state: LeadsIdState.idle);

  /// Reactive SDK status, mirroring the native `status: StateFlow`.
  ///
  /// The native side replays the current value as soon as it is observed, so a
  /// fresh listener immediately receives the latest state. Late subscribers can
  /// read [currentStatus] for the most recent snapshot before listening.
  Stream<LeadsIdStatus> get status {
    _ensureListening();
    return _statusController.stream;
  }

  /// Most recent status snapshot. Mirrors the native `getStatus()`.
  LeadsIdStatus get currentStatus => _currentStatus;

  /// Convenience for `currentStatus.state`. Mirrors the native `getState()`.
  LeadsIdState get state => _currentStatus.state;

  /// Convenience for `currentStatus.linkInfo`. Mirrors `getLinkInfo()`.
  LeadsIdLinkInfo? get linkInfo => _currentStatus.linkInfo;

  void _ensureListening() {
    _statusSubscription ??= _statusChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        final status =
            LeadsIdStatus.fromMap(Map<Object?, Object?>.from(event as Map));
        _currentStatus = status;
        _statusController.add(status);
      },
      onError: _statusController.addError,
    );
  }

  /// Mirrors `LeadsID.initialize(context, config)`. Starts link preparation and
  /// begins observing status. Safe to call from app/activity start.
  Future<void> initialize(LeadsIdConfig config) {
    _ensureListening();
    return _api.initialize(
      LeadsIdConfigMessage(
        appId: config.appId,
        returnScheme: config.returnScheme,
        returnHost: config.returnHost,
        bootstrapUrl: config.bootstrapUrl,
        requestTimeoutMs: config.requestTimeoutMs,
        verifyBrowserUrl: config.verifyBrowserUrl,
        browserUrlCheckTimeoutMs: config.browserUrlCheckTimeoutMs,
        allowHttp: config.allowHttp,
      ),
    );
  }

  /// Mirrors `LeadsID.openLink(activity)`. Call only when [state] is
  /// [LeadsIdState.readyToOpen]. Returns whether the Custom Tab was opened.
  Future<bool> openLink() => _api.openLink();

  /// Mirrors `LeadsID.handleReturnUri(uri)`. The plugin already intercepts the
  /// return deep link automatically; call this only if your app routes deep
  /// links itself. Returns `true` for an expected `status=linked` return.
  Future<bool> handleReturnUri(String uri) => _api.handleReturnUri(uri);

  /// Mirrors `LeadsID.prefetch()`.
  Future<void> prefetch() => _api.prefetch();

  /// Mirrors `LeadsID.isLinked()`.
  Future<bool> isLinked() => _api.isLinked();

  /// Mirrors `LeadsID.isReadyToOpen()` — whether the link is prepared and
  /// `openLink()` may be called.
  Future<bool> isReadyToOpen() => _api.isReadyToOpen();

  /// Alias for [isReadyToOpen], mirroring the native `LeadsID.isReady()`.
  Future<bool> isReady() => isReadyToOpen();

  /// Mirrors `LeadsID.getIdentityToken()`. Returns a compact, URL-safe identity
  /// token for apps that open the Leads.ID showcase themselves. Performs no
  /// network I/O.
  ///
  /// Throws [LeadsIdException] if the SDK is not initialized, the user is not
  /// linked, or the stored identifier is missing. The token is not a secret
  /// auth token — do not treat it as proof of authorization.
  Future<String> getIdentityToken() async {
    try {
      return await _api.getIdentityToken();
    } on PlatformException catch (exception) {
      throw LeadsIdException.fromPlatformException(exception);
    }
  }

  /// Mirrors `LeadsID.getHiddenOffers(...)`. After a successful link, returns
  /// the offer ids that should be hidden for the current user. Uses the native
  /// SDK's default `hideOffersUrl`.
  ///
  /// [offers] is the candidate offer id list; [mode], [conversionStatus] and
  /// [period] mirror the native request parameters and default to the native
  /// values. Throws [LeadsIdException] on failure (e.g. not linked, network
  /// error, or an invalid response).
  Future<List<int>> getHiddenOffers({
    required List<int> offers,
    String mode = 'conversions',
    String? conversionStatus,
    String period = '3m',
  }) async {
    try {
      return await _api.getHiddenOffers(offers, mode, conversionStatus, period);
    } on PlatformException catch (exception) {
      throw LeadsIdException.fromPlatformException(exception);
    }
  }

  /// Mirrors `LeadsID.shutdown()`.
  Future<void> shutdown() => _api.shutdown();
}
