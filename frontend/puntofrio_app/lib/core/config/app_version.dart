/// Versión de la app que se envía al backend en cada petición (`X-App-Version`).
///
/// Debe coincidir con `version:` de pubspec.yaml; `test/core/app_version_test.dart`
/// falla en CI si se desfasan.
class AppVersion {
  static const String cliente = 'puntofrio_app';
  static const String actual = '1.7.0+10';
}
