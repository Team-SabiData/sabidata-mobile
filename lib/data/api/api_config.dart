/// Configuration de l'accès au backend SabiData.
class ApiConfig {
  /// URL de base de l'API.
  ///
  /// Priorité :
  /// 1. `--dart-define=API_BASE_URL=https://…` (prod / CI)
  /// 2. défaut LAN ci-dessous (dev local)
  ///
  /// Exemples :
  /// ```bash
  /// flutter run --dart-define=API_BASE_URL=https://sabidata-backend.up.railway.app
  /// flutter run   # utilise le défaut LAN
  /// ```
  /// Émulateur Android : `http://10.0.2.2:3000`
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.11.124:3000',
  );

  /// Version applicative envoyée au backend (`X-App-Version`).
  ///
  /// Surchargable au build : `--dart-define=APP_VERSION=1.2.0`.
  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );

  static Map<String, String> get baseHeaders => {'X-App-Version': appVersion};
}
