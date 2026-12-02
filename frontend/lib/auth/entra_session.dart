import 'package:oidc/oidc.dart';
import 'package:oidc_web_core/oidc_web_core.dart';

import '../api/api_client.dart';
import '../config/entra.dart';
import '../models/current_user.dart';

/// Authorization Code + PKCE. El access token vive en el almacén web de la
/// librería, cifrado en esta pestaña; no hay client secret.
class EntraSession {
  EntraSession({ApiClient? api}) : _api = api ?? ApiClient() {
    _api.readAccessToken = _manager.getAccessToken;
    _api.renewAccessToken = _renew;
  }

  final ApiClient _api;

  ApiClient get api => _api;
  bool _started = false;

  static const _options = OidcPlatformSpecificOptions(
    web: OidcPlatformSpecificOptions_Web(
      navigationMode: OidcPlatformSpecificOptions_Web_NavigationMode.samePage,
    ),
  );

  final OidcUserManager _manager = OidcUserManager.lazy(
    discoveryDocumentUri: OidcUtils.getOpenIdConfigWellKnownUri(
      EntraConfig.authority,
    ),
    clientCredentials: const OidcClientAuthentication.none(
      clientId: EntraConfig.webClientId,
    ),
    store: const OidcWebStore(),
    settings: OidcUserManagerSettings(
      redirectUri: EntraConfig.redirectUri,
      postLogoutRedirectUri: EntraConfig.redirectUri,
      scope: ['openid', 'profile', EntraConfig.apiScope],
      options: _options,
    ),
  );

  Future<CurrentUser?> restore() async {
    if (!_started) {
      await _manager.init();
      _started = true;
    }
    if (_manager.currentUser == null) return null;
    return _profile();
  }

  Future<CurrentUser?> signIn() async {
    await restore();
    await _manager.loginAuthorizationCodeFlow(
      promptOverride: const ['select_account'],
      originalUri: EntraConfig.redirectUri,
      options: _options,
    );
    if (_manager.currentUser == null) return null;
    return _profile();
  }

  Future<void> signOut() async {
    await _manager.forgetUser();
  }

  Future<bool> _renew() async {
    try {
      final user = await _manager.refreshToken();
      return user != null;
    } catch (_) {
      await _manager.forgetUser();
      return false;
    }
  }

  Future<CurrentUser> _profile() async {
    try {
      final body = await _api.getJson('/auth/me');
      return CurrentUser.fromJson(body);
    } on ApiException catch (exception) {
      if (exception.isUnauthorized || exception.isForbidden) {
        await _manager.forgetUser();
      }
      rethrow;
    }
  }
}
