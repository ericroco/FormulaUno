import 'package:flutter/foundation.dart';

sealed class ServerUrlParseResult {
  const ServerUrlParseResult();
}

final class ValidServerUrl extends ServerUrlParseResult {
  const ValidServerUrl(this.url);

  final ServerUrl url;
}

final class InvalidServerUrl extends ServerUrlParseResult {
  const InvalidServerUrl(this.message);

  final String message;
}

@immutable
final class ServerUrl {
  const ServerUrl._(this.value);

  final String value;

  static const _allowedSchemes = {'http', 'https'};
  static const _maxPort = 65535;

  static ServerUrlParseResult parse(String raw, {bool allowCleartext = !kReleaseMode}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const InvalidServerUrl('Escribe la dirección del servidor, por ejemplo http://192.168.1.50:8080');
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !_allowedSchemes.contains(uri.scheme)) {
      return const InvalidServerUrl('La dirección debe empezar con http:// o https://');
    }
    if (uri.scheme == 'http' && !allowCleartext) {
      return const InvalidServerUrl('Esta versión solo acepta https://. Para usar http:// instala la versión de desarrollo');
    }
    if (uri.host.isEmpty) {
      return const InvalidServerUrl('Falta la IP o el nombre del servidor');
    }
    if (uri.hasPort && (uri.port < 1 || uri.port > _maxPort)) {
      return const InvalidServerUrl('El puerto debe estar entre 1 y 65535');
    }
    final hasExtraParts = uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty ||
        (uri.path.isNotEmpty && uri.path != '/');
    if (hasExtraParts) {
      return const InvalidServerUrl('Escribe solo http://, la IP y el puerto, sin rutas ni parámetros');
    }
    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    final port = uri.hasPort ? ':${uri.port}' : '';
    return ValidServerUrl(ServerUrl._('${uri.scheme}://$host$port'));
  }

  Uri endpoint(String path, [Map<String, String> queryParameters = const {}]) {
    final base = Uri.parse('$value$path');
    return queryParameters.isEmpty ? base : base.replace(queryParameters: queryParameters);
  }

  @override
  bool operator ==(Object other) => other is ServerUrl && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
