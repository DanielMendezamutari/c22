// Spec 006 · Fase 1 · Criterios 6 y 7 en la pantalla de conteo.
// 6: el conteo inicial pide confirmación con resumen antes de enviarse.
// 7: sin internet no se cargan productos inventados; se muestra el error y "Reintentar".
// 10: a 360 px de ancho (celular común) ninguna fila se desborda: un overflow hace fallar la prueba.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/config/api_config.dart';
import 'package:puntofrio_app/core/network/api_client.dart';
import 'package:puntofrio_app/presentation/providers/auth_provider.dart';
import 'package:puntofrio_app/presentation/screens/turnos/corte_inventario_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cliente falso: responde el catálogo o simula que no hay red, y anota los POST.
class ApiFalsa extends ApiClient {
  ApiFalsa(super.config);

  bool sinRed = false;
  final List<String> posts = [];

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async {
    if (sinRed) {
      throw DioException(requestOptions: RequestOptions(path: path), type: DioExceptionType.connectionError);
    }
    if (path.contains('/productos/corte')) {
      return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {
        'success': true,
        'data': [
          {'id': 101, 'nombre': 'Paceña Lata', 'tipo': 'terminado', 'unidad_medida': 'unidad'},
          {'id': 102, 'nombre': 'Huari Botella', 'tipo': 'terminado', 'unidad_medida': 'unidad'},
        ],
      });
    }
    return Response(requestOptions: RequestOptions(path: path), statusCode: 200, data: {'success': true, 'data': null});
  }

  @override
  Future<Response> post(String path, {dynamic data}) async {
    posts.add(path);
    throw DioException(requestOptions: RequestOptions(path: path), type: DioExceptionType.connectionError);
  }
}

class AuthFalso extends AuthNotifier {
  AuthFalso(super.apiClient, super.apiConfig) {
    state = const AuthState(isAuthenticated: true, token: 't', usuarioId: 7, nombre: 'Barman', rol: 'barman', sucursalId: 3, sucursalNombre: 'Casa Prueba');
  }
}

Future<ApiFalsa> montar(WidgetTester tester, {required bool sinRed}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final config = ApiConfig(prefs);
  final api = ApiFalsa(config)..sinRed = sinRed;

  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(api),
      authProvider.overrideWith((ref) => AuthFalso(api, config)),
    ],
    child: const MaterialApp(home: CorteInventarioScreen(tipoOperacion: TipoOperacionCorte.apertura)),
  ));
  await tester.pumpAndSettle();
  return api;
}

void main() {
  group('Criterio 7 · sin internet', () {
    testWidgets('no muestra productos inventados y ofrece Reintentar', (tester) async {
      await montar(tester, sinRed: true);

      expect(find.textContaining('Corona'), findsNothing);
      expect(find.text('No se pudo cargar la lista de productos. Revisa la conexión.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('CONFIRMAR Y ABRIR TURNO'), findsNothing, reason: 'no se puede grabar sin lista');
    });

    testWidgets('Reintentar con red vuelve a cargar la lista real', (tester) async {
      final api = await montar(tester, sinRed: true);

      api.sinRed = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Paceña Lata'), findsWidgets);
      expect(find.text('No se pudo cargar la lista de productos. Revisa la conexión.'), findsNothing);
    });
  });

  group('Criterio 6 · confirmación del conteo inicial', () {
    testWidgets('muestra resumen y "Revisar" vuelve sin enviar', (tester) async {
      final api = await montar(tester, sinRed: false);

      await tester.tap(find.text('CONFIRMAR Y ABRIR TURNO'));
      await tester.pumpAndSettle();

      expect(find.text('¿Grabar conteo inicial?'), findsOneWidget);
      expect(find.textContaining('0 productos con cantidad'), findsOneWidget);
      expect(find.textContaining('2 productos en cero'), findsOneWidget);
      expect(find.textContaining('Turno: Día'), findsOneWidget);

      await tester.tap(find.text('Revisar'));
      await tester.pumpAndSettle();

      expect(find.text('¿Grabar conteo inicial?'), findsNothing);
      expect(api.posts, isEmpty, reason: 'Revisar no envía nada');
    });

    testWidgets('"Grabar conteo" sí envía', (tester) async {
      final api = await montar(tester, sinRed: false);

      await tester.tap(find.text('CONFIRMAR Y ABRIR TURNO'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grabar conteo'));
      await tester.pumpAndSettle();

      expect(api.posts, hasLength(1));
    });
  });
}
