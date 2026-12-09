import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/config/api_config.dart';
import 'package:puntofrio_app/core/conteo/borrador_conteo.dart';
import 'package:puntofrio_app/presentation/providers/auth_provider.dart';
import 'package:puntofrio_app/presentation/screens/turnos/corte_inventario_screen.dart';
import 'package:puntofrio_app/presentation/widgets/bottle_fraction_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'corte_inventario_screen_test.dart' show ApiFalsa, AuthFalso;

class ApiCorreccion extends ApiFalsa {
  ApiCorreccion(super.config);

  @override
  Future<Response> get(String path,
      {Map<String, dynamic>? queryParameters}) async {
    if (path == '/turnos/25/corte-inicial') {
      return Response(
        requestOptions: RequestOptions(path: path),
        statusCode: 200,
        data: {
          'success': true,
          'data': {
            'tipo_turno': 'noche',
            'items': [
              {
                'producto_id': 101,
                'nombre': 'Producto de prueba',
                'cantidad_inicial': 12,
                'cantidad_final': 4,
                'ingresos': 2,
                'total_disponible': 14,
              },
            ],
          },
        },
      );
    }
    return super.get(path, queryParameters: queryParameters);
  }
}

void main() {
  for (final esReconteo in [false, true]) {
    testWidgets(
      esReconteo
          ? 'la corrección restaura su cero sin cambiar apertura ni disponible'
          : 'la corrección ignora el borrador normal y precarga el cierre real',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        await BorradorConteoStore(prefs).guardar(
          ClaveBorradorConteo(
            usuarioId: 7,
            sucursalId: 3,
            tipoOperacion: 'cierre',
            esReconteo: esReconteo,
            turnoId: 25,
          ),
          BorradorConteo(
            guardadoEn: DateTime.now(),
            tipoTurno: 'noche',
            cantidades: const {'p_101': 0},
          ),
        );
        final config = ApiConfig(prefs);
        final api = ApiCorreccion(config);
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            apiClientProvider.overrideWithValue(api),
            authProvider.overrideWith((ref) => AuthFalso(api, config)),
          ],
          child: const MaterialApp(
            home: CorteInventarioScreen(
              tipoOperacion: TipoOperacionCorte.cierre,
              turnoId: 25,
              esModoReconteo: true,
              reconteoTipo: 'cierre',
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final selector = tester.widget<BottleFractionSelector>(
            find.byType(BottleFractionSelector));
        expect(selector.value, esReconteo ? 0 : 4);
        expect(selector.cantidadInicial, 12);
        expect(selector.totalDisponible, 14);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
