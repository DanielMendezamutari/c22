// Spec 009 · Pantalla "Corregir un conteo" (lib/presentation/screens/admin/corregir_conteo_screen.dart).
//
// Textos y comportamiento que se fijan aquí:
// - Filtros de casa: "Todas" + una ficha por casa ACTIVA de GET /sucursales (nunca nombres quemados).
// - Filtros de fecha: "Hoy" (dias=1), "7 días" (dias=7, por defecto), "30 días" (dias=30).
// - Siempre pide /turnos/historial-cortes con incluir_abiertos=1.
// - Tarjeta: "<casa> · <barman>", "Turno #<id>", estado (ABIERTO/CERRADO), horario, conteos, alerta, permiso.
// - Al tocar una tarjeta se abre una hoja: opciones "Conteo inicial"/"Conteo final" (solo las que existen),
//   "Ver lo contado", motivos rápidos, campo de motivo y "Autorizar corrección".
// - "Autorizar corrección" pide confirmación con textoConfirmacion() y botones "Cancelar" / "Sí, autorizar".
// - Con permiso pendiente: muestra el aviso y "Cancelar permiso" en lugar de autorizar.
// - Errores del servidor se muestran con su mensaje. A 360 px nada se desborda.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/config/api_config.dart';
import 'package:puntofrio_app/presentation/providers/auth_provider.dart';
import 'package:puntofrio_app/presentation/screens/admin/corregir_conteo_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/api_programable.dart';

final ahora = DateTime(2026, 12, 8, 22, 30); // martes

const sucursales = [
  {'id': 1, 'nombre': 'Casa22', 'activo': true},
  {'id': 5, 'nombre': 'casa22vip', 'activo': true},
  {'id': 6, 'nombre': 'Casa Corona', 'activo': false},
];

Map<String, Object?> fila(int id, {
  String casa = 'Casa22',
  int sucursalId = 1,
  String barman = 'c22 belen belen',
  String tipo = 'dia',
  String estado = 'cerrado',
  String apertura = '2026-12-08 08:02:00',
  String? cierre = '2026-12-08 19:45:00',
  int inicial = 42,
  int fin = 42,
  bool permiso = false,
  String? permisoTipo,
}) =>
    {
      'id': id, 'sucursal_id': sucursalId, 'sucursal_nombre': casa, 'barman_nombre': barman,
      'tipo_turno': tipo, 'estado': estado, 'fecha_apertura': apertura, 'fecha_cierre': cierre,
      'total_comision_bruta': 0, 'permite_reconteo': permiso, 'reconteo_tipo': permisoTipo,
      'reconteo_motivo': permiso ? 'Contó mal' : null,
      'reconteo_autorizado_at': permiso ? '2026-12-08T20:00:00-04:00' : null,
      'conteo_inicial_productos': inicial, 'conteo_final_productos': fin,
    };

final turnos = [
  fila(214, casa: 'casa22vip', sucursalId: 5, barman: 'jhon requenal', tipo: 'noche', estado: 'abierto',
      apertura: '2026-12-04 20:10:00', cierre: null, inicial: 38, fin: 0),
  fila(230),
  fila(229, casa: 'casa22vip', sucursalId: 5, barman: 'victor segovia', apertura: '2026-12-07 20:00:00',
      cierre: '2026-12-08 03:00:00', permiso: true, permisoTipo: 'cierre'),
];

Future<ApiProgramable> montar(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final config = ApiConfig(prefs);
  final api = ApiProgramable(config)
    ..respuestasGet['/sucursales'] = sucursales
    ..respuestasGet['/turnos/historial-cortes'] = turnos
    ..respuestasGet['/turnos/214/corte-inicial'] = {
      'tipo_turno': 'noche',
      'items': [
        {'producto_id': 101, 'nombre': 'Paceña Lata', 'cantidad_inicial': 24, 'cantidad_final': null},
        {'producto_id': 102, 'nombre': 'Huari Botella', 'cantidad_inicial': 2, 'cantidad_final': null},
      ],
    };

  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(api),
      authProvider.overrideWith((ref) => AuthPrueba(api, config, authAdmin)),
    ],
    child: MaterialApp(home: CorregirConteoScreen(reloj: () => ahora)),
  ));
  await tester.pumpAndSettle();
  return api;
}

Llamada ultimoHistorial(ApiProgramable api) => api.gets.lastWhere((g) => g.base == '/turnos/historial-cortes');

Future<void> abrirTarjeta(WidgetTester tester, String texto) async {
  await tester.ensureVisible(find.textContaining(texto).first);
  await tester.tap(find.textContaining(texto).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('carga con abiertos y 7 días; fichas de casas activas desde /sucursales', (tester) async {
    final api = await montar(tester);

    final pedido = ultimoHistorial(api);
    expect(pedido.parametros['incluir_abiertos'], anyOf('1', 'true'));
    expect(pedido.parametros['dias'], '7');

    expect(find.text('Todas'), findsOneWidget);
    expect(find.text('Casa22'), findsWidgets);
    expect(find.text('casa22vip'), findsWidgets);
    expect(find.text('Casa Corona'), findsNothing, reason: 'casa inactiva');
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('7 días'), findsOneWidget);
    expect(find.text('30 días'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'sin desbordes a 360 px');
  });

  testWidgets('tarjetas agrupadas con fecha, horario, conteos, alerta y permiso', (tester) async {
    await montar(tester);

    expect(find.text('EN CURSO'), findsOneWidget);
    expect(find.text('HOY · MAR 8 DIC'), findsOneWidget);
    expect(find.text('AYER · LUN 7 DIC'), findsOneWidget);

    expect(find.text('casa22vip · jhon requenal'), findsOneWidget);
    expect(find.text('Turno #214'), findsOneWidget);
    expect(find.text('ABIERTO'), findsOneWidget);
    expect(find.text('Noche · abrió vie 4 dic 20:10'), findsOneWidget);
    expect(find.textContaining('abierto hace 4 días'), findsOneWidget);
    expect(find.text('Inicial ✓ 38'), findsOneWidget);

    expect(find.text('Casa22 · c22 belen belen'), findsOneWidget);
    expect(find.text('Día · 08:02 → 19:45'), findsOneWidget);
    expect(find.text('Inicial ✓ 42 · Final ✓ 42'), findsWidgets);

    expect(find.text('🔓 Corrección de cierre pendiente: esperando al barman'), findsOneWidget);
  });

  testWidgets('filtrar por casa y por fecha vuelve a pedir la lista', (tester) async {
    final api = await montar(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'casa22vip'));
    await tester.pumpAndSettle();
    expect(ultimoHistorial(api).parametros['sucursal_id'], '5');

    await tester.tap(find.widgetWithText(ChoiceChip, '30 días'));
    await tester.pumpAndSettle();
    expect(ultimoHistorial(api).parametros['dias'], '30');
    expect(ultimoHistorial(api).parametros['sucursal_id'], '5', reason: 'mantiene la casa elegida');

    await tester.tap(find.widgetWithText(ChoiceChip, 'Todas'));
    await tester.pumpAndSettle();
    expect(ultimoHistorial(api).parametros.containsKey('sucursal_id'), isFalse);
  });

  testWidgets('turno abierto: solo "Conteo inicial", ver lo contado y autorizar con confirmación', (tester) async {
    final api = await montar(tester);
    await abrirTarjeta(tester, 'jhon requenal');

    expect(find.text('Conteo inicial'), findsOneWidget);
    expect(find.text('Conteo final'), findsNothing);

    await tester.tap(find.text('Ver lo contado'));
    await tester.pumpAndSettle();
    expect(api.gets.map((g) => g.base), contains('/turnos/214/corte-inicial'));
    expect(find.textContaining('Paceña Lata'), findsOneWidget);
    expect(find.textContaining('24'), findsWidgets);

    await tester.ensureVisible(find.text('Error al digitar'));
    await tester.tap(find.text('Error al digitar'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Autorizar corrección'));
    await tester.tap(find.text('Autorizar corrección'));
    await tester.pumpAndSettle();
    expect(
      find.text('Vas a permitir que jhon requenal corrija el conteo INICIAL del turno Noche de casa22vip del viernes 4 dic (abrió 20:10).'),
      findsOneWidget,
    );

    final pedidosAntes = api.gets.where((g) => g.base == '/turnos/historial-cortes').length;
    await tester.tap(find.text('Sí, autorizar'));
    await tester.pumpAndSettle();

    final envio = api.posts.single;
    expect(envio.ruta, '/turnos/214/autorizar-reconteo');
    expect((envio.datos as Map)['tipo_corte'], 'apertura');
    expect((envio.datos as Map)['motivo'], 'Error al digitar');
    expect(api.gets.where((g) => g.base == '/turnos/historial-cortes').length, greaterThan(pedidosAntes),
        reason: 'recarga la lista para mostrar el permiso');
  });

  testWidgets('sin motivo no deja autorizar', (tester) async {
    final api = await montar(tester);
    await abrirTarjeta(tester, 'c22 belen belen');

    await tester.tap(find.text('Conteo final'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Autorizar corrección'));
    await tester.tap(find.text('Autorizar corrección'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Escribe o elige el motivo'), findsOneWidget);
    expect(api.posts, isEmpty);
  });

  testWidgets('"Cancelar" en la confirmación no envía nada', (tester) async {
    final api = await montar(tester);
    await abrirTarjeta(tester, 'c22 belen belen');
    await tester.tap(find.text('Conteo final'));
    await tester.ensureVisible(find.text('Producto olvidado'));
    await tester.tap(find.text('Producto olvidado'));
    await tester.ensureVisible(find.text('Autorizar corrección'));
    await tester.tap(find.text('Autorizar corrección'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(api.posts, isEmpty);
  });

  testWidgets('con permiso pendiente ofrece "Cancelar permiso" y no "Autorizar corrección"', (tester) async {
    final api = await montar(tester);
    await abrirTarjeta(tester, 'victor segovia');

    expect(find.text('Autorizar corrección'), findsNothing);
    await tester.ensureVisible(find.text('Cancelar permiso'));
    await tester.tap(find.text('Cancelar permiso'));
    await tester.pumpAndSettle();

    expect(api.posts.single.ruta, '/turnos/229/cancelar-reconteo');
  });

  testWidgets('si el servidor rechaza, muestra su mensaje', (tester) async {
    final api = await montar(tester);
    api.alPost = (ruta, _) async => throw rechazo(ruta, 422, 'Este turno todavía no tiene conteo final.');
    await abrirTarjeta(tester, 'c22 belen belen');
    await tester.tap(find.text('Conteo final'));
    await tester.ensureVisible(find.text('Error al digitar'));
    await tester.tap(find.text('Error al digitar'));
    await tester.ensureVisible(find.text('Autorizar corrección'));
    await tester.tap(find.text('Autorizar corrección'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, autorizar'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Este turno todavía no tiene conteo final.'), findsOneWidget);
  });

  testWidgets('sin conexión al cargar: mensaje y Reintentar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final config = ApiConfig(prefs);
    final api = ApiProgramable(config)
      ..respuestasGet['/sucursales'] = sucursales
      ..respuestasGet['/turnos/historial-cortes'] = sinRed('/turnos/historial-cortes');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api),
        authProvider.overrideWith((ref) => AuthPrueba(api, config, authAdmin)),
      ],
      child: MaterialApp(home: CorregirConteoScreen(reloj: () => ahora)),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('No se pudo cargar'), findsOneWidget);
    api.respuestasGet['/turnos/historial-cortes'] = turnos;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Turno #214'), findsOneWidget);
  });
}
