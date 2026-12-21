sealed class SyncApiException implements Exception {
  const SyncApiException();

  String get userMessage;
}

final class ServerUnreachable extends SyncApiException {
  const ServerUnreachable(this.serverUrl);

  final String serverUrl;

  @override
  String get userMessage =>
      'No se pudo conectar con $serverUrl. Revisa que el celular esté en la misma red Wi-Fi '
      'y que el backend esté encendido. Tus vueltas siguen guardadas como pendientes.';
}

final class ServerRespondedWithError extends SyncApiException {
  const ServerRespondedWithError({required this.statusCode, this.code, this.message});

  final int statusCode;
  final String? code;
  final String? message;

  @override
  String get userMessage {
    if (statusCode >= 500) {
      return 'El servidor no está disponible en este momento ($statusCode). '
          'Tus vueltas siguen guardadas como pendientes.';
    }
    final detail = message == null ? '' : ': $message';
    return 'El servidor rechazó la petición ($statusCode)$detail';
  }
}

final class UnexpectedServerResponse extends SyncApiException {
  const UnexpectedServerResponse(this.detail);

  final String detail;

  @override
  String get userMessage =>
      'El servidor respondió algo inesperado. Revisa que la dirección apunte al backend de Formula Uno.';
}
