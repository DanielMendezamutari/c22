// Spec 006 · Fase 1 · Criterios 14 y 15: los paneles que llevan a la corrección.
// 14: el panel del barman muestra el aviso de /turnos/reconteo-pendiente y abre la corrección de ESE
//     turno. Si el endpoint nuevo falla (backend viejo), usa el permiso de /turnos/activo.
//     Si el endpoint nuevo responde, manda él (aunque /turnos/activo diga otra cosa).
// 15: "Desbloquear reconteo" del admin pide incluir_abiertos=1 y muestra el turno abierto.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/config/api_config.dart';
import 'package:puntofrio_app/presentation/providers/auth_provider.dart';
import 'package:puntofrio_app/presentation/screens/admin/dashboard_admin_screen.dart';
import 'package:puntofrio_app/presentation/screens/dashboard/dashboard_barman_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/api_programable.dart';

const conteoTurno = {
  'tipo_turno': 'dia',
  'items': [
    {'producto_id': 101, 'nombre': 'Paceña Lata', 'cantidad_inicial': 12, 'cantidad_final': 4, 'ingresos': 0, 'total_disponible': 12},
  ],
};

Future<ApiProgramable> montar(
  WidgetTester tester,
  Widget pantalla,
  AuthState auth,
  void Function(ApiProgramable api) programar, {
  Size tamano = const Size(400, 900),
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final config = ApiConfig(prefs);
  final api = ApiProgramable(config);
  programar(api);

  await tester.binding.setSurfaceSize(tamano);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(api),
      authProvider.overrideWith((ref) => AuthPrueba(api, config, auth)),
    ],
    child: MaterialApp(home: pantalla),
  ));
  await tester.pumpAndSettle();
  return api;
}

Future<void> tocarCorregir(WidgetTester tester) async {
  await tester.ensureVisible(find.text('CORREGIR'));
  await tester.tap(find.text('CORREGIR'));
  await tester.pumpAndSettle();
}

void main() {
  group('Criterio 14 · panel del barman', () {
    testWidgets('muestra la corrección pendiente de un turno cerrado y abre ESE turno', (tester) async {
      final api = await montar(tester, const DashboardBarmanScreen(), authBarman, (api) {
        api.respuestasGet['/turnos/activo'] = null; // sin turno activo: el turno 25 ya se cerró
        api.respuestasGet['/turnos/reconteo-pendiente'] = {
          'turno_id': 25,
          'sucursal_id': 3,
          'estado': 'cerrado',
          'tipo_turno': 'noche',
          'reconteo_tipo': 'cierre',
          'reconteo_motivo': 'Contó mal el cierre',
          'fecha_apertura': '2026-12-07T20:00:00-04:00',
        };
        api.respuestasGet['/turnos/25/corte-inicial'] = conteoTurno;
      });

      expect(find.text('¡RECONTEO AUTORIZADO (CIERRE)!'), findsOneWidget);
      expect(find.text('Contó mal el cierre'), findsOneWidget);

      await tocarCorregir(tester);
      expect(api.gets.map((g) => g.base), contains('/turnos/25/corte-inicial'));
    });

    testWidgets('si /turnos/reconteo-pendiente falla, usa el permiso de /turnos/activo', (tester) async {
      final api = await montar(tester, const DashboardBarmanScreen(), authBarman, (api) {
        api.respuestasGet['/turnos/reconteo-pendiente'] = rechazo('/turnos/reconteo-pendiente', 404, 'Not Found');
        api.respuestasGet['/turnos/activo'] = {
          'id': 40,
          'sucursal_id': 3,
          'estado': 'abierto',
          'tipo_turno': 'dia',
          'permite_reconteo': true,
          'reconteo_tipo': 'apertura',
          'reconteo_motivo': 'Digitó mal la apertura',
        };
        api.respuestasGet['/turnos/40/corte-inicial'] = conteoTurno;
      });

      expect(find.text('¡RECONTEO AUTORIZADO (APERTURA)!'), findsOneWidget);
      expect(find.text('Digitó mal la apertura'), findsOneWidget);

      await tocarCorregir(tester);
      expect(api.gets.map((g) => g.base), contains('/turnos/40/corte-inicial'));
    });

    testWidgets('si el endpoint nuevo responde sin pendientes, no hay aviso aunque /turnos/activo diga otra cosa', (tester) async {
      await montar(tester, const DashboardBarmanScreen(), authBarman, (api) {
        api.respuestasGet['/turnos/reconteo-pendiente'] = null;
        api.respuestasGet['/turnos/activo'] = {
          'id': 40, 'sucursal_id': 3, 'estado': 'abierto', 'tipo_turno': 'dia',
          'permite_reconteo': true, 'reconteo_tipo': 'apertura', 'reconteo_motivo': 'x',
        };
      });

      expect(find.textContaining('RECONTEO AUTORIZADO'), findsNothing);
    });

    testWidgets('si fallan los dos endpoints, el panel funciona y no hay aviso', (tester) async {
      await montar(tester, const DashboardBarmanScreen(), authBarman, (api) {
        api.respuestasGet['/turnos/reconteo-pendiente'] = sinRed('/turnos/reconteo-pendiente');
        api.respuestasGet['/turnos/activo'] = sinRed('/turnos/activo');
      });

      expect(find.byType(DashboardBarmanScreen), findsOneWidget);
      expect(find.textContaining('RECONTEO AUTORIZADO'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Criterio 15 · panel del admin', () {
    testWidgets('"Desbloquear reconteo" pide incluir_abiertos=1 y lista el turno abierto', (tester) async {
      // Pantalla ancha: el panel admin se desborda en celular (pendiente aparte, Fase 2).
      final api = await montar(tester, const DashboardAdminScreen(), authAdmin, tamano: const Size(1200, 1000), (api) {
        api.respuestasGet['/turnos/historial-cortes'] = [
          {
            'id': 30, 'sucursal_id': 3, 'sucursal_nombre': 'Casa Prueba', 'barman_nombre': 'Barman Prueba',
            'tipo_turno': 'dia', 'estado': 'abierto', 'fecha_apertura': '2026-12-08 18:00:00', 'fecha_cierre': null,
            'total_comision_bruta': 0, 'permite_reconteo': false, 'reconteo_tipo': null, 'reconteo_motivo': null,
          },
        ];
      });

      await tester.ensureVisible(find.text('DESBLOQUEAR RECONTEO'));
      await tester.tap(find.text('DESBLOQUEAR RECONTEO'));
      await tester.pumpAndSettle();

      final pedido = api.gets.lastWhere((g) => g.base == '/turnos/historial-cortes');
      expect(pedido.parametros['incluir_abiertos'], anyOf('1', 'true'));
      expect(find.textContaining('#30'), findsWidgets);
      expect(find.textContaining('ABIERTO'), findsWidgets);
    });
  });
}
