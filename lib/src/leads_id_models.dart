// Public, platform-agnostic data models for the LeadsID Flutter SDK.
//
// These mirror the native LeadsIDStatus / LeadsIDState / LeadsIDError /
// LeadsIDLinkInfo / LeadsIDConfig types one to one, but expose idiomatic Dart
// naming and never leak generated Pigeon types to callers.

import 'package:flutter/services.dart';

/// SDK lifecycle state. Mirrors native `LeadsIDState`.
enum LeadsIdState {
  /// SDK has not been started, or was stopped via [shutdown].
  idle,

  /// SDK is preparing the browser link.
  initializing,

  /// Link is ready; the app may call `openLink()`.
  readyToOpen,

  /// User is already linked; no browser needs to be opened.
  linked,

  /// SDK failed to prepare the link. See [LeadsIdStatus.error].
  failed,
}

/// Failure reason. Mirrors native `LeadsIDErrorCode`.
enum LeadsIdErrorCode {
  identifierResolveFailed,
  bootstrapFailed,
  invalidBrowserUrl,
  browserUrlUnavailable,
  browserUrlCheckTimeout,

  /// SDK was not initialized (or was shut down). Surfaced by
  /// [LeadsId.getIdentityToken] / [LeadsId.getHiddenOffers].
  notInitialized,

  /// The user is not linked yet. Surfaced by [LeadsId.getIdentityToken] /
  /// [LeadsId.getHiddenOffers].
  notLinked,

  /// `getHiddenOffers` was called but the native `hideOffersUrl` is not
  /// configured.
  hideOffersUrlNotConfigured,

  /// The linked identifier snapshot could not be found in storage.
  linkedIdentifierMissing,

  /// The hidden-offers network request failed.
  hideOffersRequestFailed,

  /// The hidden-offers response could not be parsed.
  invalidHideOffersResponse,

  unknown,
}

LeadsIdState _stateFromNative(String? name) {
  switch (name) {
    case 'Idle':
      return LeadsIdState.idle;
    case 'Initializing':
      return LeadsIdState.initializing;
    case 'ReadyToOpen':
      return LeadsIdState.readyToOpen;
    case 'Linked':
      return LeadsIdState.linked;
    case 'Failed':
      return LeadsIdState.failed;
    default:
      return LeadsIdState.idle;
  }
}

LeadsIdErrorCode _errorCodeFromNative(String? name) {
  switch (name) {
    case 'IdentifierResolveFailed':
      return LeadsIdErrorCode.identifierResolveFailed;
    case 'BootstrapFailed':
      return LeadsIdErrorCode.bootstrapFailed;
    case 'InvalidBrowserUrl':
      return LeadsIdErrorCode.invalidBrowserUrl;
    case 'BrowserUrlUnavailable':
      return LeadsIdErrorCode.browserUrlUnavailable;
    case 'BrowserUrlCheckTimeout':
      return LeadsIdErrorCode.browserUrlCheckTimeout;
    case 'NotInitialized':
      return LeadsIdErrorCode.notInitialized;
    case 'NotLinked':
      return LeadsIdErrorCode.notLinked;
    case 'HideOffersUrlNotConfigured':
      return LeadsIdErrorCode.hideOffersUrlNotConfigured;
    case 'LinkedIdentifierMissing':
      return LeadsIdErrorCode.linkedIdentifierMissing;
    case 'HideOffersRequestFailed':
      return LeadsIdErrorCode.hideOffersRequestFailed;
    case 'InvalidHideOffersResponse':
      return LeadsIdErrorCode.invalidHideOffersResponse;
    default:
      return LeadsIdErrorCode.unknown;
  }
}

/// Error details when [LeadsIdStatus.state] is [LeadsIdState.failed].
class LeadsIdError {
  const LeadsIdError({required this.code, required this.message});

  final LeadsIdErrorCode code;
  final String message;

  factory LeadsIdError.fromMap(Map<Object?, Object?> map) {
    return LeadsIdError(
      code: _errorCodeFromNative(map['code'] as String?),
      message: (map['message'] as String?) ?? '',
    );
  }

  @override
  String toString() => 'LeadsIdError(code: $code, message: $message)';
}

/// Thrown by the command APIs that mirror the native `Result`-returning methods
/// ([LeadsId.getIdentityToken], [LeadsId.getHiddenOffers]) when the native call
/// fails. Mirrors native `LeadsIDException`.
class LeadsIdException implements Exception {
  const LeadsIdException(this.error);

  /// Typed failure details (code + message).
  final LeadsIdError error;

  /// Builds a [LeadsIdException] from the [PlatformException] raised by the
  /// generated Pigeon channel. The native host encodes the failure as a
  /// `PlatformException` whose `code` is the native `LeadsIDErrorCode` name.
  factory LeadsIdException.fromPlatformException(PlatformException exception) {
    return LeadsIdException(
      LeadsIdError(
        code: _errorCodeFromNative(exception.code),
        message: exception.message ?? '',
      ),
    );
  }

  @override
  String toString() =>
      'LeadsIdException(code: ${error.code}, message: ${error.message})';
}

/// Details of a successful link. Mirrors native `LeadsIDLinkInfo`.
class LeadsIdLinkInfo {
  const LeadsIdLinkInfo({
    required this.appId,
    required this.linkedAtMs,
    this.browserId,
    this.identifierType,
  });

  /// App id the link was stored for.
  final String appId;

  /// Link timestamp, in Unix milliseconds.
  final int linkedAtMs;

  /// Browser id, if the backend returned it in the deep link.
  final String? browserId;

  /// Identifier type, if the backend returned it in the deep link.
  final String? identifierType;

  factory LeadsIdLinkInfo.fromMap(Map<Object?, Object?> map) {
    return LeadsIdLinkInfo(
      appId: (map['appId'] as String?) ?? '',
      linkedAtMs: (map['linkedAtMs'] as num?)?.toInt() ?? 0,
      browserId: map['browserId'] as String?,
      identifierType: map['identifierType'] as String?,
    );
  }

  @override
  String toString() => 'LeadsIdLinkInfo(appId: $appId, linkedAtMs: $linkedAtMs, '
      'browserId: $browserId, identifierType: $identifierType)';
}

/// Snapshot of the SDK. Mirrors native `LeadsIDStatus`.
class LeadsIdStatus {
  const LeadsIdStatus({required this.state, this.error, this.linkInfo});

  final LeadsIdState state;
  final LeadsIdError? error;
  final LeadsIdLinkInfo? linkInfo;

  factory LeadsIdStatus.fromMap(Map<Object?, Object?> map) {
    final dynamic error = map['error'];
    final dynamic linkInfo = map['linkInfo'];
    return LeadsIdStatus(
      state: _stateFromNative(map['state'] as String?),
      error: error is Map
          ? LeadsIdError.fromMap(Map<Object?, Object?>.from(error))
          : null,
      linkInfo: linkInfo is Map
          ? LeadsIdLinkInfo.fromMap(Map<Object?, Object?>.from(linkInfo))
          : null,
    );
  }

  @override
  String toString() =>
      'LeadsIdStatus(state: $state, error: $error, linkInfo: $linkInfo)';
}

/// Configuration for [LeadsId.initialize]. Mirrors native `LeadsIDConfig`,
/// including its defaults.
class LeadsIdConfig {
  const LeadsIdConfig({
    required this.appId,
    required this.returnScheme,
    required this.returnHost,
    this.bootstrapUrl,
    this.requestTimeoutMs = 3000,
    this.verifyBrowserUrl = true,
    this.browserUrlCheckTimeoutMs = 3000,
    this.allowHttp = false,
  });

  /// App id sent to the backend. Must not be blank.
  final String appId;

  /// Return deep link scheme. Must match the `<data android:scheme>` declared
  /// in the host app's manifest. Must not be blank.
  final String returnScheme;

  /// Return deep link host. Must match the `<data android:host>` declared in
  /// the host app's manifest. Must not be blank.
  final String returnHost;

  /// Bootstrap endpoint. When omitted, the native Android SDK applies its own
  /// default `LeadsIDConfig.bootstrapUrl`.
  final String? bootstrapUrl;

  /// Bootstrap request timeout, in milliseconds.
  final int requestTimeoutMs;

  /// Whether to HEAD-check the browser URL before opening it. Keep `true` in
  /// production.
  final bool verifyBrowserUrl;

  /// Timeout for the browser URL HEAD check, in milliseconds.
  final int browserUrlCheckTimeoutMs;

  /// Allow plain `http` URLs. Only for local development.
  final bool allowHttp;
}
