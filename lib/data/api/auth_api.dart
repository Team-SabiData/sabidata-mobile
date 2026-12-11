import '../auth/auth_session.dart';
import '../prefs/dialect_prefs.dart';
import 'api_client.dart';

/// Auth mobile : email/mot de passe + téléphone/OTP.
class AuthApi {
  final ApiClient _client;
  AuthApi([ApiClient? client]) : _client = client ?? ApiClient();

  /// Route de destination après une authentification réussie.
  static String nextRoute() =>
      AuthSession.instance.profileComplete ? '/dashboard' : '/profile-setup';

  Future<void> login(String email, String password) async {
    final data = await _client.post('/api/auth/login', {'email': email, 'password': password});
    final map = data as Map;
    AuthSession.instance.setTokens(map['access'] as String?, map['refresh'] as String?);
    if (map['user'] != null) {
      AuthSession.instance.setProfile(Map<String, dynamic>.from(map['user'] as Map));
    }
    await DialectPrefs.clearUser();
    await refreshMe();
  }

  Future<void> register(String name, String email, String password) async {
    final data = await _client.post('/api/auth/register', {
      'name': name,
      'email': email,
      'password': password,
    });
    final map = data as Map;
    AuthSession.instance.setTokens(map['access'] as String?, map['refresh'] as String?);
    if (map['user'] != null) {
      AuthSession.instance.setProfile(Map<String, dynamic>.from(map['user'] as Map));
    }
    await DialectPrefs.clearUser();
    await refreshMe();
  }

  Future<void> requestOtp(String phone) async {
    await _client.post('/api/auth/otp', {'phone': phone});
  }

  /// Recharge le profil courant (points/niveau à jour) depuis GET /api/me.
  Future<void> refreshMe() async {
    final data = await _client.get('/api/me');
    final map = Map<String, dynamic>.from(data as Map);
    final language = map['language']?.toString();
    final dialect = map['dialect']?.toString();
    final region = map['region']?.toString();
    // Après reconnexion, le cache local est vide : on le remplit avec le profil serveur.
    if (language != null && language.isNotEmpty && DialectPrefs.langs.isEmpty) {
      await DialectPrefs.save(
        lang: language,
        dialect: dialect,
        region: region,
        langs: [language],
      );
    }
    AuthSession.instance.setProfile(map);
  }

  /// Enregistre le profil linguistique côté serveur puis rafraîchit /me.
  Future<void> saveProfile({
    required String language,
    required String dialect,
    required String region,
    required bool commercialConsent,
  }) async {
    await _client.post('/api/me/profile', {
      'language': language, 'dialect': dialect, 'region': region,
      'commercialConsent': commercialConsent,
    });
    await refreshMe();
  }

  Future<void> verifyOtp(String phone, String code) async {
    final data = await _client.post('/api/auth/verify', {'phone': phone, 'code': code});
    final map = data as Map;
    AuthSession.instance.setTokens(map['access'] as String?, map['refresh'] as String?);
    if (map['user'] != null) {
      AuthSession.instance.setProfile(Map<String, dynamic>.from(map['user'] as Map));
    }
    await DialectPrefs.clearUser();
    await refreshMe();
  }

  /// PATCH /api/me — met à jour le nom d'affichage.
  Future<void> updateName(String name) async {
    await _client.patch('/api/me', {'name': name});
    await refreshMe();
  }

  /// POST /api/me/contact — demande de changement email OU téléphone.
  /// Retourne { challengeId, sentTo, expiresAt }.
  /// Un seul champ à la fois (email XOR phone).
  Future<Map<String, dynamic>> requestContactChange({String? email, String? phone}) async {
    final body = <String, dynamic>{};
    if (email != null) body['email'] = email;
    if (phone != null) body['phone'] = phone;
    final data = await _client.post('/api/me/contact', body);
    return Map<String, dynamic>.from(data as Map);
  }

  /// POST /api/me/contact/confirm — confirme le changement par OTP.
  /// Body : { challengeId, code } (code = 6 chiffres).
  Future<void> confirmContactChange(String challengeId, String code) async {
    await _client.post('/api/me/contact/confirm', {'challengeId': challengeId, 'code': code});
    await refreshMe();
  }

  /// POST /api/auth/logout — révoque toutes les sessions (refresh + access).
  /// Le backend ignore silencieusement si le refresh est absent/invalide.
  Future<void> logout(String refreshToken) async {
    await _client.post('/api/auth/logout', {'refreshToken': refreshToken});
  }
}
