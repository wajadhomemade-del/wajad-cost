/// An error whose message is a translation key, so the UI can localise it.
class AppException implements Exception {
  const AppException(this.key, [this.params = const {}]);

  final String key;
  final Map<String, String> params;

  @override
  String toString() => 'AppException($key, $params)';
}
