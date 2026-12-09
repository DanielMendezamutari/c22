// Spec 011 · El barman corrige su conteo inicial mientras su turno está abierto; el admin ve el reporte.
// D3: motivo obligatorio con atajos. D5: reporte en "Corregir un conteo" y contador en el panel admin.
// D6: en el menú "CORTE INVENTARIO", con turno abierto, aparece "Corregir mi conteo inicial".
// Además: al corregir, el diálogo nunca dice "Cierre de Turno".
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/config/api_config.dart';
import 'package:puntofrio_app/presentation/providers/auth_provider.dart';
import 'package:puntofrio_app/presentation/screens/admin/corregir_conteo_screen.dart';
import 'package:puntofrio_app/presentation/screens/admin/dashboard_admin_screen.dart';
import 'package:puntofrio_app/presentation/screens/dashboard/dashboard_barman_screen.dart';
import 'package:puntofrio_app/presentation/screens/turnos/corte_inventario_screen.dart';
import 'package:puntofrio_app/presentation/widgets/bottle_fraction_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/api_programable.dart';

const catalogo = [
  {'id': 101, 'nombre': 'Paceña Lata', 'tipo': 'terminado', 'unidad_medida': 'unidad'},
];

const conteoTurno = {
  'tipo_turno': 'noche',
  'items': [
    {'producto_id': 101, 'nombre': 'Paceña Lata', 'cantidad': 12, 'cantidad_inicial': 12, 'cantidad_final': 0, 'ingresos': 0, 'total_disponible': 12},
  ],
};

const pantallaAutocorreccion = CorteInventarioScreen(
  tipoOperacion: TipoOperacionCorte.apertura,
  turnoId: 99,
  esAutocorreccion: true,
);

Future<void> asentarCorto(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<ApiProgramable> montar(
  WidgetTester tester,
  Widget pantalla,
  AuthState auth,
  void Function(ApiProgramable api) programar, {
  Size tamano = const Size(360, 800),
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final config = ApiConfig(prefs);
  final api = ApiProgramable(config)
    ..respuestasGet['/productos/corte'] = catalogo
    ..respuestasGet['/turnos/99/corte-inicial'] = conteoTurno;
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
  await asentarCorto(tester);
  return api;
}

Future<void> sumarUno(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byType(BottleFractionSelector).first, matching: find.byIcon(Icons.add)).first);
  await asentarCorto(tester);
}

Future<void> tocarGrabarCorreccion(WidgetTester tester) async {
  await tester.ensureVisible(find.text('GRABAR CORRECCIÓN'));
  await tester.tap(find.text('GRABAR CORRECCIÓN'));
  await asentarCorto(tester);
}

Map<String, Object?> turnoAdmin({int correccionesBarman = 0}) => {
      'id': 214, 'sucursal_id': 3, 'sucursal_nombre': 'casa22vip', 'barman_nombre': 'jhon requenal',
      'tipo_turno': 'noche', 'estado': 'abierto', 'fecha_apertura': '2026-12-08 20:10:00', 'fecha_cierre': null,
      'permite_reconteo': false, 'reconteo_tipo': null, 'reconteo_motivo': null, 'reconteo_autorizado_at': null,
      'conteo_inicial_productos': 42, 'conteo_final_productos': 0, 'correcciones_barman': correccionesBarman,
    };

void main() {
  group('D6 · menú del barman', () {
    testWidgets('con turno abierto aparece "Corregir mi conteo inicial" y abre la corrección de su turno', (tester) async {
      final api = await montar(tester, const DashboardBarmanScreen(), authBarman, tamano: const Size(400, 900), (api) {
        api.respuestasGet['/turnos/activo'] = {'id': 99, 'sucursal_id': 3, 'estado': 'abierto', 'tipo_turno': 'noche', 'permite_reconteo': false};
        api.respuestasGet['/turnos/reconteo-pendiente'] = null;
      });

      await tester.tap(find.text('CORTE INVENTARIO'));
      await asentarCorto(tester);
      expect(find.text('Corregir mi conteo inicial'), findsOneWidget);

      await tester.tap(find.text('Corregir mi conteo inicial'));
      await asentarCorto(tester);
      expect(find.byType(CorteInventarioScreen), findsOneWidget);
      expect(tester.widget<CorteInventarioScreen>(find.byType(CorteInventarioScreen)).esAutocorreccion, isTrue);
      expect(api.gets.map((g) => g.base), contains('/turnos/99/corte-inicial'));
    });

    testWidgets('sin turno abierto no aparece', (tester) async {
      await montar(tester, const DashboardBarmanScreen(), const AuthState(
        isAuthenticated: true, token: 't', usuarioId: 7, nombre: 'Barman Prueba', rol: 'barman', sucursalId: 3,
      ), tamano: const Size(400, 900), (api) {
        api.respuestasGet['/turnos/activo'] = null;
        api.respuestasGet['/turnos/reconteo-pendiente'] = null;
      });

      await tester.tap(find.text('CORTE INVENTARIO'));
      await asentarCorto(tester);
      expect(find.text('Corregir mi conteo inicial'), findsNothing);
    });
  });

  group('Pantalla de autocorrección', () {
    testWidgets('precarga lo grabado y no muestra textos de cierre', (tester) async {
      await montar(tester, pantallaAutocorreccion, authBarman, (_) {});

      expect(tester.widget<BottleFractionSelector>(find.byType(BottleFractionSelector)).value, 12);
      expect(find.text('GRABAR CORRECCIÓN'), findsOneWidget);
      expect(find.textContaining('CERRAR TURNO'), findsNothing);
      expect(find.textContaining('ABRIR TURNO'), findsNothing);
    });

    testWidgets('pide motivo, envía a autocorreccion-inicial y avisa que el admin lo verá', (tester) async {
      final api = await montar(tester, pantallaAutocorreccion, authBarman, (api) {
        api.alPost = (ruta, _) async => ok(ruta, {
              'success': true,
              'data': {'cambios_realizados': [{'producto_id': 101, 'nombre_producto': 'Paceña Lata', 'valor_anterior': 12, 'valor_nuevo': 13, 'diferencia': 1}]},
            });
      });
      await sumarUno(tester); // 12 → 13
      await tocarGrabarCorreccion(tester);

      expect(find.text('¿Grabar corrección del conteo inicial?'), findsOneWidget);
      expect(find.textContaining('Cierre de Turno'), findsNothing);
      for (final m in ['Error al digitar', 'Producto olvidado', 'Contó otra caja']) {
        expect(find.text(m), findsOneWidget);
      }
      // Sin motivo no deja grabar.
      await tester.tap(find.text('Grabar corrección'));
      await asentarCorto(tester);
      expect(api.posts, isEmpty);

      await tester.tap(find.text('Producto olvidado'));
      await asentarCorto(tester);
      await tester.tap(find.text('Grabar corrección'));
      await asentarCorto(tester);

      expect(api.posts, hasLength(1));
      final envio = api.posts.single;
      expect(envio.ruta, '/turnos/99/autocorreccion-inicial');
      final datos = envio.datos as Map;
      expect(datos['motivo'], 'Producto olvidado');
      final items = (datos['corte_corregido'] as List).cast<Map>();
      expect(items.singleWhere((i) => i['producto_id'] == 101)['cantidad'], 13.0);
      expect(find.textContaining('El administrador verá esta corrección'), findsOneWidget);
    });

    testWidgets('si el turno ya se cerró muestra el mensaje del servidor', (tester) async {
      const mensaje = 'Tu turno ya está cerrado. Pide al administrador que autorice la corrección.';
      final api = await montar(tester, pantallaAutocorreccion, authBarman, (api) {
        api.alPost = (ruta, _) async => throw rechazo(ruta, 409, mensaje);
      });
      await sumarUno(tester);
      await tocarGrabarCorreccion(tester);
      await tester.tap(find.text('Error al digitar'));
      await asentarCorto(tester);
      await tester.tap(find.text('Grabar corrección'));
      await asentarCorto(tester);

      expect(api.posts, hasLength(1));
      expect(find.text(mensaje), findsOneWidget);
    });
  });

  group('Corrección autorizada por el admin', () {
    testWidgets('corregir un cierre autorizado no dice "Cierre de Turno"', (tester) async {
      await montar(
        tester,
        const CorteInventarioScreen(tipoOperacion: TipoOperacionCorte.cierre, turnoId: 99, esModoReconteo: true, reconteoTipo: 'cierre'),
        authBarman,
        (_) {},
      );
      await tester.ensureVisible(find.text('CONFIRMAR Y RE-SELLAR RECONTEO'));
      await tester.tap(find.text('CONFIRMAR Y RE-SELLAR RECONTEO'));
      await asentarCorto(tester);

      expect(find.textContaining('Cierre de Turno'), findsNothing);
      expect(find.text('Grabar corrección'), findsOneWidget);
    });
  });

  group('D5 · reporte para el admin', () {
    testWidgets('la tarjeta muestra cuántas veces corrigió el barman y el detalle', (tester) async {
      final api = await montar(tester, CorregirConteoScreen(reloj: () => DateTime(2026, 12, 8, 23)), authAdmin, (api) {
        api.respuestasGet['/sucursales'] = [{'id': 3, 'nombre': 'casa22vip', 'activo': true}];
        api.respuestasGet['/turnos/historial-cortes'] = [turnoAdmin(correccionesBarman: 2)];
        api.respuestasGet['/turnos/214/correcciones'] = [
          {
            'id': 1, 'origen': 'barman', 'tipo_corte': 'apertura', 'usuario_nombre': 'jhon requenal', 'admin_nombre': null,
            'motivo': 'Error al digitar', 'fecha': '2026-12-08T21:05:00-04:00',
            'cambios': [{'producto_id': 101, 'nombre_producto': 'Ron', 'valor_anterior': 3, 'valor_nuevo': 5, 'diferencia': 2}],
          },
          {
            'id': 2, 'origen': 'admin', 'tipo_corte': 'apertura', 'usuario_nombre': 'jhon requenal', 'admin_nombre': 'Daniel Admin',
            'motivo': 'Contó otra caja', 'fecha': '2026-12-08T22:00:00-04:00',
            'cambios': [{'producto_id': 102, 'nombre_producto': 'Gin', 'valor_anterior': 4, 'valor_nuevo': 3.5, 'diferencia': -0.5}],
          },
        ];
      });

      expect(find.text('✏️ El barman corrigió (2)'), findsOneWidget);
      await tester.ensureVisible(find.text('✏️ El barman corrigió (2)'));
      await tester.tap(find.text('✏️ El barman corrigió (2)'));
      await asentarCorto(tester);

      expect(api.gets.map((g) => g.base), contains('/turnos/214/correcciones'));
      expect(find.text('Ron: 3 → 5'), findsOneWidget);
      expect(find.text('Gin: 4 → 3,5'), findsOneWidget);
      expect(find.textContaining('Error al digitar'), findsOneWidget);
      expect(find.textContaining('Corrección propia del barman'), findsOneWidget);
      expect(find.textContaining('Con permiso de Daniel Admin'), findsOneWidget);
      expect(find.textContaining('21:05'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin autocorrecciones no aparece la marca', (tester) async {
      await montar(tester, CorregirConteoScreen(reloj: () => DateTime(2026, 12, 8, 23)), authAdmin, (api) {
        api.respuestasGet['/sucursales'] = [{'id': 3, 'nombre': 'casa22vip', 'activo': true}];
        api.respuestasGet['/turnos/historial-cortes'] = [turnoAdmin()];
      });

      expect(find.textContaining('El barman corrigió'), findsNothing);
    });

    testWidgets('el panel del admin muestra las correcciones de hoy', (tester) async {
      final api = await montar(tester, const DashboardAdminScreen(), authAdmin, tamano: const Size(1200, 1000), (api) {
        api.respuestasGet['/turnos/correcciones-hoy'] = {'total': 3, 'turnos': 2};
      });

      expect(api.gets.map((g) => g.base), contains('/turnos/correcciones-hoy'));
      expect(find.text('Correcciones de hoy: 3'), findsOneWidget);
    });
  });
}
