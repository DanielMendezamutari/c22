// Spec 009 · Lógica pura de la pantalla "Corregir un conteo".
//
// Contrato de lib/core/conteo/turnos_correccion.dart:
// - TurnoCorregible.fromJson(): lee una fila de /turnos/historial-cortes.
// - agruparTurnos(): "EN CURSO" primero (abiertos) y luego un grupo por día de apertura:
//   "HOY · MAR 8 DIC", "AYER · LUN 7 DIC", "VIE 4 DIC".
// - lineaHorario(), alertaAbierto(), lineaConteos(), lineaPermiso(): textos de la tarjeta.
// - opcionesCorreccion(): solo los conteos que existen ('apertura', 'cierre').
// - textoConfirmacion(): la frase que confirma la autorización.
// - motivosRapidos: botones de motivo.
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/conteo/turnos_correccion.dart';

Map<String, Object?> fila({
  int id = 230,
  String casa = 'Casa22',
  String barman = 'c22 belen belen',
  String tipo = 'dia',
  String estado = 'cerrado',
  String apertura = '2026-12-08 08:02:00',
  String? cierre = '2026-12-08 19:45:00',
  int inicial = 42,
  int fin = 42,
  bool permiso = false,
  String? permisoTipo,
  String? motivo,
}) =>
    {
      'id': id,
      'sucursal_id': 1,
      'sucursal_nombre': casa,
      'barman_nombre': barman,
      'tipo_turno': tipo,
      'estado': estado,
      'fecha_apertura': apertura,
      'fecha_cierre': cierre,
      'total_comision_bruta': 0,
      'permite_reconteo': permiso,
      'reconteo_tipo': permisoTipo,
      'reconteo_motivo': motivo,
      'reconteo_autorizado_at': permiso ? '2026-12-08T20:00:00-04:00' : null,
      'conteo_inicial_productos': inicial,
      'conteo_final_productos': fin,
    };

TurnoCorregible turno({
  int id = 230,
  String casa = 'Casa22',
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
    TurnoCorregible.fromJson(fila(
      id: id, casa: casa, barman: barman, tipo: tipo, estado: estado, apertura: apertura,
      cierre: cierre, inicial: inicial, fin: fin, permiso: permiso, permisoTipo: permisoTipo,
    ));

final ahora = DateTime(2026, 12, 8, 22, 30); // martes 8 dic 2026

final abiertoViejo = turno(
  id: 214, casa: 'casa22vip', barman: 'jhon requenal', tipo: 'noche', estado: 'abierto',
  apertura: '2026-12-04 20:10:00', cierre: null, inicial: 38, fin: 0,
);

void main() {
  group('fromJson', () {
    test('lee los campos de la fila', () {
      final t = turno();
      expect(t.id, 230);
      expect(t.sucursalNombre, 'Casa22');
      expect(t.barmanNombre, 'c22 belen belen');
      expect(t.tipoTurno, 'dia');
      expect(t.abierto, isFalse);
      expect(t.apertura, DateTime(2026, 12, 8, 8, 2));
      expect(t.cierre, DateTime(2026, 12, 8, 19, 45));
      expect(t.conteoInicial, 42);
      expect(t.conteoFinal, 42);
      expect(t.permisoPendiente, isFalse);
    });

    test('tolera campos que faltan (backend viejo)', () {
      final j = fila()..remove('conteo_inicial_productos')..remove('conteo_final_productos')..remove('reconteo_autorizado_at');
      final t = TurnoCorregible.fromJson(j);
      expect(t.conteoInicial, 0);
      expect(t.conteoFinal, 0);
    });
  });

  group('agruparTurnos', () {
    test('EN CURSO primero; después HOY, AYER y los demás días', () {
      final grupos = agruparTurnos([
        turno(id: 230),
        abiertoViejo,
        turno(id: 229, apertura: '2026-12-07 20:00:00', cierre: '2026-12-08 03:00:00'),
        turno(id: 220, apertura: '2026-12-04 09:00:00', cierre: '2026-12-04 18:00:00'),
      ], ahora);

      expect(grupos.map((g) => g.titulo).toList(), ['EN CURSO', 'HOY · MAR 8 DIC', 'AYER · LUN 7 DIC', 'VIE 4 DIC']);
      expect(grupos[0].turnos.single.id, 214);
      expect(grupos[1].turnos.single.id, 230);
      expect(grupos[2].turnos.single.id, 229, reason: 'un turno de noche va al día en que abrió');
      expect(grupos[3].turnos.single.id, 220);
    });

    test('sin abiertos no hay grupo EN CURSO', () {
      final grupos = agruparTurnos([turno()], ahora);
      expect(grupos.map((g) => g.titulo), isNot(contains('EN CURSO')));
    });
  });

  group('textos de la tarjeta', () {
    test('horario de un turno cerrado', () {
      expect(lineaHorario(turno()), 'Día · 08:02 → 19:45');
    });

    test('horario de un turno abierto', () {
      expect(lineaHorario(abiertoViejo), 'Noche · abrió vie 4 dic 20:10');
    });

    test('alerta de abierto hace mucho', () {
      expect(alertaAbierto(abiertoViejo, ahora), 'abierto hace 4 días');
      final abiertoHace18h = turno(estado: 'abierto', apertura: '2026-12-08 04:30:00', cierre: null);
      expect(alertaAbierto(abiertoHace18h, ahora), 'abierto hace 18 h');
      final abiertoReciente = turno(estado: 'abierto', apertura: '2026-12-08 20:00:00', cierre: null);
      expect(alertaAbierto(abiertoReciente, ahora), isNull, reason: 'menos de 16 h: normal');
      expect(alertaAbierto(turno(), ahora), isNull, reason: 'cerrado: sin alerta');
    });

    test('conteos', () {
      expect(lineaConteos(turno()), 'Inicial ✓ 42 · Final ✓ 42');
      expect(lineaConteos(abiertoViejo), 'Inicial ✓ 38');
      expect(lineaConteos(turno(inicial: 0, fin: 0)), 'Sin conteos');
    });

    test('permiso pendiente', () {
      expect(lineaPermiso(turno()), isNull);
      expect(lineaPermiso(turno(permiso: true, permisoTipo: 'apertura')),
          '🔓 Corrección de apertura pendiente: esperando al barman');
      expect(lineaPermiso(turno(permiso: true, permisoTipo: 'cierre')),
          '🔓 Corrección de cierre pendiente: esperando al barman');
    });
  });

  group('opcionesCorreccion', () {
    test('cerrado con los dos conteos: inicial y final', () {
      expect(opcionesCorreccion(turno()), ['apertura', 'cierre']);
    });

    test('abierto: solo el inicial', () {
      expect(opcionesCorreccion(abiertoViejo), ['apertura']);
    });

    test('sin conteos: ninguna', () {
      expect(opcionesCorreccion(turno(inicial: 0, fin: 0)), isEmpty);
    });
  });

  group('textoConfirmacion', () {
    test('conteo inicial de un turno abierto', () {
      expect(
        textoConfirmacion(abiertoViejo, 'apertura'),
        'Vas a permitir que jhon requenal corrija el conteo INICIAL del turno Noche de casa22vip del viernes 4 dic (abrió 20:10).',
      );
    });

    test('conteo final de un turno cerrado', () {
      expect(
        textoConfirmacion(turno(), 'cierre'),
        'Vas a permitir que c22 belen belen corrija el conteo FINAL del turno Día de Casa22 del martes 8 dic (abrió 08:02).',
      );
    });
  });

  test('motivos rápidos', () {
    expect(motivosRapidos, ['Error al digitar', 'Producto olvidado', 'Contó otra caja']);
  });
}
