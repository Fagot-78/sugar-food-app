/// Конфигурация приложения.
/// Файл НЕ должен коммититься в публичный репозиторий,
/// если содержит реальные секреты.
class AppConfig {
  /// Адрес сервера синхронизации и базы продуктов
  static const String serverBaseUrl = 'http://192.168.1.92:8888';

  /// Токен авторизации для сервера синхронизации
  static const String syncToken = 'sugar-app-token-2024';

  /// URL для загрузки локальной базы продуктов
  static const String productsDbUrl = '$serverBaseUrl/products.db.gz';
}
