// Cliente de API falso y programable para pruebas de pantallas (spec 006).
// - GET: respuesta por ruta (sin query). Si la respuesta es un DioException, se lanza.
// - POST: lo decide `alPost`; por defecto responde 200 {success:true}.
// - Anota cada llamada para verificar rutas, query y payload.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:puntofrio_app/core/config/api_config.dart';
import 'package:puntofrio_app/core/network/api_client.dart';
import 'package:puntofrio_app/presentation/providers/auth_provider.dart';

class Llamada {
  final String ruta;
  final Map<String, dynamic> query;
  final Object? datos;
  Llamada(this.ruta, this.query, this.datos);

  /// Ruta sin query string.
  String get base => ruta.split('?').first;

  /// Query unificada: la de la ruta (`?a=1`) más la de `queryParameters`.
  Map<String, String> get parametros => {
        ...Uri.parse(ruta).queryParameters,
        ...query.map((k, v) => MapEntry(k, '$v')),
      };
}

Response ok(String ruta, Object? data, {int status = 200}) =>
    Response(requestOptions: RequestOptions(path: ruta), statusCode: status, data: data);

DioException sinRed(String ruta) =>
    DioException(requestOptions: RequestOptions(path: ruta), type: DioExceptionType.connectionError);

DioException rechazo(String ruta, int status, String mensaje) => DioException(
      requestOptions: RequestOptions(path: ruta),
      type: DioExceptionType.badResponse,
      response: ok(ruta, {'success': false, 'error': mensaje}, status: status),
    );

class ApiProgramable extends ApiClient {
  ApiProgramable(super.config);

  /// Respuesta `data` (dentro de {success:true,data:…}) o un DioException a lanzar, por ruta base.
  final Map<String, Object?> respuestasGet = {};
  Future<Response> Function(String ruta, Object? datos)? alPost;

  final List<Llamada> gets = [];
  final List<Llamada> posts = [];

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    final llamada = Llamada(path, queryParameters ?? const {}, null);
    gets.add(llamada);
    if (!respuestasGet.containsKey(llamada.base)) {
      return ok(path, {'success': true, 'data': null});
    }
    final r = respuestasGet[llamada.base];
    if (r is DioException) throw r;
    return ok(path, {'success': true, 'data': r});
  }

  @override
  Future<Response> post(String path, {dynamic data}) async {
    posts.add(Llamada(path, const {}, data));
    final f = alPost;
    if (f != null) return f(path, data);
    return ok(path, {'success': true, 'data': <String, Object?>{}});
  }
}

class AuthPrueba extends AuthNotifier {
  AuthPrueba(super.apiClient, super.apiConfig, AuthState inicial) {
    state = inicial;
  }
}

const authBarman = AuthState(
  isAuthenticated: true,
  token: 't',
  usuarioId: 7,
  nombre: 'Barman Prueba',
  rol: 'barman',
  sucursalId: 3,
  sucursalNombre: 'Casa Prueba',
  turnoActivoId: 99,
);

const authAdmin = AuthState(
  isAuthenticated: true,
  token: 't',
  usuarioId: 1,
  nombre: 'Admin Prueba',
  rol: 'admin',
  sucursalId: 0,
  sucursalNombre: 'Todas',
);

