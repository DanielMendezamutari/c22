// Spec 006 · Fase 1 · Criterios 11, 12 y 13: qué pasa al enviar un conteo.
// 11: la corrección se envía al turno de la corrección y al terminar bien borra su borrador.
// 12: si el envío falla, se avisa ("Sin conexión" o el mensaje del servidor) y el borrador se conserva.
// 13: tocar dos veces "Grabar"/"Confirmar" produce un solo envío.
import 'dart:async';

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

import '../helpers/api_programable.dart';

const catalogo = [
  {'id': 101, 'nombre': 'Paceña Lata', 'tipo': 'terminado', 'unidad_medida': 'unidad'},
];

const conteoTurno = {
  'tipo_turno': 'noche',
  'items': [
    {
      'producto_id': 101,
      'nombre': 'Paceña Lata',
      'cantidad': 12,
      'cantidad_inicial': 12,
      'cantidad_final': 4,
      'ingresos': 2,
      'total_disponible': 14,
    },
  ],
};

/// Los tres modos de envío de la pantalla.
enum Modo { aperturaNormal, cierreNormal, correccionApertura }

class Montaje {
  final ApiProgramable api;
  final SharedPreferences prefs;
  Montaje(this.api, this.prefs);
}

ClaveBorradorConteo claveDe(Modo modo) => switch (modo) {
      Modo.aperturaNormal =>
        const ClaveBorradorConteo(usuarioId: 7, sucursalId: 3, tipoOperacion: 'apertura', esReconteo: false),
      Modo.cierreNormal =>
        const ClaveBorradorConteo(usuarioId: 7, sucursalId: 3, tipoOperacion: 'cierre', esReconteo: false, turnoId: 99),
      Modo.correccionApertura =>
        const ClaveBorradorConteo(usuarioId: 7, sucursalId: 3, tipoOperacion: 'apertura', esReconteo: true, turnoId: 25),
    };

Widget pantallaDe(Modo modo) => switch (modo) {
      Modo.aperturaNormal => const CorteInventarioScreen(tipoOperacion: TipoOperacionCorte.apertura),
      Modo.cierreNormal => const CorteInventarioScreen(tipoOperacion: TipoOperacionCorte.cierre, turnoId: 99),
      Modo.correccionApertura => const CorteInventarioScreen(
          tipoOperacion: TipoOperacionCorte.apertura,
          turnoId: 25,
          esModoReconteo: true,
          reconteoTipo: 'apertura',
        ),
    };

Future<Montaje> montar(WidgetTester tester, Widget pantalla, {Map<String, Object> prefsIniciales = const {}}) async {
  SharedPreferences.setMockInitialValues(prefsIniciales);
  final prefs = await SharedPreferences.getInstance();
  final config = ApiConfig(prefs);
  final api = ApiProgramable(config)
    ..respuestasGet['/productos/corte'] = catalogo
    ..respuestasGet['/turnos/25/corte-inicial'] = conteoTurno
    ..respuestasGet['/turnos/99/corte-inicial'] = conteoTurno;

  await tester.binding.setSurfaceSize(const Size(360, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWithValue(api),
      authProvider.overrideWith((ref) => AuthPrueba(api, config, authBarman)),
    ],
    child: MaterialApp(home: pantalla),
  ));
  await asentar(tester);
  return Montaje(api, prefs);
}

/// Botón principal de la pantalla según el modo.
String botonPrincipal(Modo modo) => switch (modo) {
      Modo.aperturaNormal => 'CONFIRMAR Y ABRIR TURNO',
      Modo.cierreNormal => 'CONFIRMAR Y CERRAR TURNO',
      Modo.correccionApertura => 'CONFIRMAR Y RE-SELLAR RECONTEO',
    };

/// Toca el botón principal y acepta el diálogo de confirmación si aparece.
Future<void> grabar(WidgetTester tester, Modo modo) async {
  await tester.tap(find.text(botonPrincipal(modo)));
  await asentar(tester);
  for (final aceptar in ['Grabar conteo', 'Grabar conteo final', 'Grabar corrección']) {
    if (find.text(aceptar).evaluate().isNotEmpty) {
      await tester.tap(find.text(aceptar));
      await asentar(tester);
    }
  }
}

/// Suma 1 al primer producto con el botón "+" de su tarjeta.
Future<void> sumarUno(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byType(BottleFractionSelector).first, matching: find.byIcon(Icons.add)).first);
  await asentar(tester);
}

Future<BorradorConteo?> leerBorrador(Montaje m, Modo modo) =>
    BorradorConteoStore(m.prefs).leer(claveDe(modo));

void main() {
  // ── Criterio 11 ──────────────────────────────────────────────────────────────
  group('Criterio 11 · la corrección va al turno correcto', () {
    testWidgets('corrección de apertura del turno 25 (el turno activo es otro: 99)', (tester) async {
      final m = await montar(tester, pantallaDe(Modo.correccionApertura));
      await sumarUno(tester); // 12 → 13
      expect((await leerBorrador(m, Modo.correccionApertura))?.cantidades['p_101'], 13.0,
          reason: 'el borrador de la corrección se guarda mientras cuenta');

      await grabar(tester, Modo.correccionApertura);

      expect(m.api.posts, hasLength(1));
      final envio = m.api.posts.single;
      expect(envio.ruta, '/turnos/25/aplicar-reconteo');
      final datos = envio.datos as Map;
      expect(datos['tipo'], 'apertura');
      final items = (datos['corte_corregido'] as List).cast<Map>();
      expect(items.singleWhere((i) => i['producto_id'] == 101)['cantidad'], 13.0);

      expect(await leerBorrador(m, Modo.correccionApertura), isNull, reason: 'al terminar bien se borra el borrador');
    });

    testWidgets('corrección de cierre del turno 25 usa el borrador de esa corrección', (tester) async {
      const clave = ClaveBorradorConteo(usuarioId: 7, sucursalId: 3, tipoOperacion: 'cierre', esReconteo: true, turnoId: 25);
      SharedPreferences.setMockInitialValues({});
      final previas = await SharedPreferences.getInstance();
      await BorradorConteoStore(previas).guardar(clave, BorradorConteo(guardadoEn: DateTime.now(), cantidades: const {'p_101': 3.0}));

      final m = await montar(
        tester,
        const CorteInventarioScreen(tipoOperacion: TipoOperacionCorte.cierre, turnoId: 25, esModoReconteo: true, reconteoTipo: 'cierre'),
        prefsIniciales: {clave.valor: previas.getString(clave.valor)!},
      );
      // El aviso "Borrador local recuperado" tapa el botón inferior unos segundos: esperar a que se vaya.
      await tester.pump(const Duration(seconds: 4));
      await asentar(tester);

      await tester.tap(find.text('CONFIRMAR Y RE-SELLAR RECONTEO'));
      await asentar(tester);
      for (final aceptar in ['Grabar conteo final', 'Grabar corrección']) {
        if (find.text(aceptar).evaluate().isNotEmpty) {
          await tester.tap(find.text(aceptar));
          await asentar(tester);
        }
      }

      expect(m.api.posts.single.ruta, '/turnos/25/aplicar-reconteo');
      final datos = m.api.posts.single.datos as Map;
      expect(datos['tipo'], 'cierre');
      expect((datos['corte_corregido'] as List).cast<Map>().single['cantidad'], 3.0);
      expect(await BorradorConteoStore(m.prefs).leer(clave), isNull);
    });
  });

  // ── Criterio 12 ──────────────────────────────────────────────────────────────
  group('Criterio 12 · si el envío falla, el conteo no se pierde', () {
    for (final modo in Modo.values) {
      testWidgets('${modo.name}: sin conexión avisa y conserva el borrador', (tester) async {
        final m = await montar(tester, pantallaDe(modo));
        await sumarUno(tester);
        final antes = (await leerBorrador(m, modo))?.cantidades['p_101'];
        expect(antes, isNotNull, reason: 'el cambio quedó en el borrador');

        m.api.alPost = (ruta, _) async => throw sinRed(ruta);
        await grabar(tester, modo);

        expect(m.api.posts, hasLength(1));
        expect(find.textContaining('Sin conexión'), findsOneWidget);
        expect(find.textContaining('DioException'), findsNothing, reason: 'nada de mensajes técnicos');
        expect((await leerBorrador(m, modo))?.cantidades['p_101'], antes, reason: 'el borrador se conserva');
      });

      testWidgets('${modo.name}: rechazo del servidor muestra su mensaje y conserva el borrador', (tester) async {
        final m = await montar(tester, pantallaDe(modo));
        await sumarUno(tester);
        final antes = (await leerBorrador(m, modo))?.cantidades['p_101'];

        const mensaje = 'Solo el barman de este turno o un administrador puede aplicar esta corrección.';
        m.api.alPost = (ruta, _) async => throw rechazo(ruta, 403, mensaje);
        await grabar(tester, modo);

        expect(find.textContaining(mensaje), findsOneWidget);
        expect((await leerBorrador(m, modo))?.cantidades['p_101'], antes);
      });
    }
  });

  // ── Criterio 13 ──────────────────────────────────────────────────────────────
  group('Criterio 13 · doble toque = un solo envío', () {
    testWidgets('corrección (sin diálogo): dos toques seguidos, un envío', (tester) async {
      final m = await montar(tester, pantallaDe(Modo.correccionApertura));
      final respuesta = Completer<Response>();
      m.api.alPost = (ruta, _) => respuesta.future;

      final boton = find.text(botonPrincipal(Modo.correccionApertura));
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await tester.pump();

      respuesta.complete(ok('/turnos/25/aplicar-reconteo', {'success': true, 'data': <String, Object?>{}}));
      await asentar(tester);
      expect(m.api.posts, hasLength(1));
    });

    testWidgets('cierre: dos toques abren un solo diálogo y hay un solo envío', (tester) async {
      final m = await montar(tester, pantallaDe(Modo.cierreNormal));
      final respuesta = Completer<Response>();
      m.api.alPost = (ruta, _) => respuesta.future;

      final boton = find.text(botonPrincipal(Modo.cierreNormal));
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await asentar(tester);

      expect(find.text('Grabar conteo final'), findsOneWidget, reason: 'un solo diálogo de confirmación');
      await tester.tap(find.text('Grabar conteo final'));
      await tester.pump(const Duration(milliseconds: 300));

      respuesta.complete(ok('/turnos/99/cerrar', {'success': true, 'data': <String, Object?>{}}));
      await asentar(tester);
      expect(m.api.posts, hasLength(1));
    });

    testWidgets('apertura: dos toques abren un solo diálogo y hay un solo envío', (tester) async {
      final m = await montar(tester, pantallaDe(Modo.aperturaNormal));
      final respuesta = Completer<Response>();
      m.api.alPost = (ruta, _) => respuesta.future;

      final boton = find.text(botonPrincipal(Modo.aperturaNormal));
      await tester.tap(boton);
      await tester.tap(boton, warnIfMissed: false);
      await asentar(tester);

      expect(find.text('Grabar conteo'), findsOneWidget, reason: 'un solo diálogo de confirmación');
      await tester.tap(find.text('Grabar conteo'));
      await tester.pump(const Duration(milliseconds: 300));

      respuesta.complete(ok('/turnos/abrir', {'success': true, 'data': {'turno_id': 120}}, status: 201));
      await asentar(tester);
      expect(m.api.posts, hasLength(1));
    });
  });
}

/// Avanza 2 s de tiempo simulado. No usa pumpAndSettle porque tras grabar la pantalla deja
/// una rueda de carga animándose detrás del diálogo de éxito y nunca "se asienta".
Future<void> asentar(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
