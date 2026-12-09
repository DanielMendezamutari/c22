// Spec 006 · Fase 1 · Criterios 8 y 9: borrador del conteo por turno.
//
// Contrato que debe cumplir lib/core/conteo/borrador_conteo.dart (lógica pura + guardado):
// - ClaveBorradorConteo: identifica el borrador por barman, casa, modo (apertura/cierre,
//   normal/reconteo) y turno ('nuevo' cuando aún no hay turno: conteo inicial).
// - BorradorConteo: cantidades por 'p_<id>' (incluye ceros), provisionales, tipo de turno y fecha.
// - aplicarBorrador(): devuelve los ítems con las cantidades del borrador, sin tocar la cantidad
//   inicial en el cierre.
// - BorradorConteoStore: guarda/lee/borra en SharedPreferences; descarta borradores de más de 12 h
//   y purga los del formato antiguo ('corte_draft_<sucursal>_<tipo>').
// - ResumenConteo.de(): cuenta productos con cantidad y en cero para la confirmación.
import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/conteo/borrador_conteo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ahora = DateTime(2026, 12, 8, 20, 0);

  ClaveBorradorConteo clave({
    int usuarioId = 7,
    int sucursalId = 3,
    String tipo = 'apertura',
    bool esReconteo = false,
    int? turnoId,
  }) =>
      ClaveBorradorConteo(
        usuarioId: usuarioId,
        sucursalId: sucursalId,
        tipoOperacion: tipo,
        esReconteo: esReconteo,
        turnoId: turnoId,
      );

  Map<String, dynamic> item(int id, {double cantidad = 0, double inicial = 0, double ingresos = 0}) => {
        'producto_id': id,
        'nombre': 'Producto $id',
        'es_provisional': false,
        'cantidad': cantidad,
        'cantidad_inicial': inicial,
        'ingresos': ingresos,
        'total_disponible': inicial + ingresos,
      };

  group('ClaveBorradorConteo', () {
    test('cambia según barman, casa, modo y turno', () {
      final base = clave(turnoId: 10).valor;
      expect(clave(usuarioId: 8, turnoId: 10).valor, isNot(base), reason: 'otro barman');
      expect(clave(sucursalId: 4, turnoId: 10).valor, isNot(base), reason: 'otra casa');
      expect(clave(tipo: 'cierre', turnoId: 10).valor, isNot(base), reason: 'apertura vs cierre');
      expect(clave(esReconteo: true, turnoId: 10).valor, isNot(base), reason: 'normal vs corrección');
      expect(clave(turnoId: 11).valor, isNot(base), reason: 'otro turno');
    });

    test('sin turno (conteo inicial) usa una clave propia y estable', () {
      expect(clave().valor, clave().valor);
      expect(clave().valor, isNot(clave(turnoId: 10).valor));
    });

    test('no choca con el formato antiguo', () {
      expect(clave().valor, isNot('corte_draft_3_apertura'));
      expect(clave().valor.startsWith(ClaveBorradorConteo.prefijo), isTrue);
    });
  });

  group('BorradorConteo', () {
    test('ida y vuelta por JSON conserva ceros, Día/Noche y fecha', () {
      final b = BorradorConteo(
        guardadoEn: ahora,
        tipoTurno: 'noche',
        cantidades: const {'p_1': 0.0, 'p_2': 3.25},
        provisionales: const [
          {'nombre_provisional': 'Gin nuevo', 'es_provisional': true, 'cantidad': 1.5}
        ],
      );
      final copia = BorradorConteo.fromJson(b.toJson());
      expect(copia.guardadoEn, ahora);
      expect(copia.tipoTurno, 'noche');
      expect(copia.cantidades, {'p_1': 0.0, 'p_2': 3.25});
      expect(copia.provisionales.single['nombre_provisional'], 'Gin nuevo');
    });

    test('vence a las 12 horas', () {
      final b = BorradorConteo(guardadoEn: ahora, cantidades: const {});
      expect(b.estaVencido(ahora.add(const Duration(hours: 11, minutes: 59))), isFalse);
      expect(b.estaVencido(ahora.add(const Duration(hours: 12, minutes: 1))), isTrue);
    });
  });

  group('aplicarBorrador', () {
    test('un producto que el barman bajó a 0 vuelve en 0 (no al valor del servidor)', () {
      final items = [item(1, cantidad: 5)]; // en una corrección el servidor precarga 5
      final b = BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 0.0});
      final r = aplicarBorrador(items, b, esApertura: false);
      expect(r.single['cantidad'], 0.0);
    });

    test('en el cierre no cambia la cantidad inicial ni el total disponible', () {
      final items = [item(1, inicial: 10, ingresos: 2)];
      final b = BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 4.0});
      final r = aplicarBorrador(items, b, esApertura: false);
      expect(r.single['cantidad'], 4.0);
      expect(r.single['cantidad_inicial'], 10.0);
      expect(r.single['total_disponible'], 12.0);
    });

    test('en la apertura la cantidad contada es también la inicial', () {
      final items = [item(1, ingresos: 2)];
      final b = BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 6.5});
      final r = aplicarBorrador(items, b, esApertura: true);
      expect(r.single['cantidad'], 6.5);
      expect(r.single['cantidad_inicial'], 6.5);
      expect(r.single['total_disponible'], 8.5);
    });

    test('agrega los productos provisionales sin duplicarlos', () {
      final items = [
        item(1),
        {'producto_id': null, 'nombre': 'Gin nuevo', 'es_provisional': true, 'nombre_provisional': 'Gin nuevo', 'cantidad': 0.0},
      ];
      final b = BorradorConteo(guardadoEn: ahora, cantidades: const {}, provisionales: const [
        {'producto_id': null, 'nombre': 'Gin nuevo', 'es_provisional': true, 'nombre_provisional': 'Gin nuevo', 'cantidad': 2.0},
        {'producto_id': null, 'nombre': 'Ron raro', 'es_provisional': true, 'nombre_provisional': 'Ron raro', 'cantidad': 1.0},
      ]);
      final r = aplicarBorrador(items, b, esApertura: true);
      expect(r.where((i) => i['nombre_provisional'] == 'Gin nuevo').length, 1);
      expect(r.where((i) => i['nombre_provisional'] == 'Ron raro').length, 1);
    });

    test('ignora productos del borrador que ya no están en la lista', () {
      final r = aplicarBorrador([item(1)], BorradorConteo(guardadoEn: ahora, cantidades: const {'p_99': 3.0}), esApertura: true);
      expect(r.length, 1);
      expect(r.single['cantidad'], 0.0);
    });
  });

  group('BorradorConteoStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({
          'corte_draft_3_apertura': '[{"producto_id":1,"cantidad":9}]', // formato antiguo
          'otra_preferencia': 'se queda',
        }));

    test('guarda y lee el borrador de su clave', () async {
      final store = BorradorConteoStore(await SharedPreferences.getInstance(), reloj: () => ahora);
      await store.guardar(clave(), BorradorConteo(guardadoEn: ahora, tipoTurno: 'dia', cantidades: const {'p_1': 2.0}));
      final leido = await store.leer(clave());
      expect(leido?.cantidades, {'p_1': 2.0});
      expect(leido?.tipoTurno, 'dia');
    });

    test('otro barman en el mismo teléfono no ve el borrador', () async {
      final store = BorradorConteoStore(await SharedPreferences.getInstance(), reloj: () => ahora);
      await store.guardar(clave(usuarioId: 7), BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 2.0}));
      expect(await store.leer(clave(usuarioId: 8)), isNull);
    });

    test('la corrección no lee el borrador del conteo normal', () async {
      final store = BorradorConteoStore(await SharedPreferences.getInstance(), reloj: () => ahora);
      await store.guardar(clave(tipo: 'cierre', turnoId: 10), BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 2.0}));
      expect(await store.leer(clave(tipo: 'cierre', turnoId: 10, esReconteo: true)), isNull);
    });

    test('un borrador vencido se descarta y se borra', () async {
      final prefs = await SharedPreferences.getInstance();
      final viejo = ahora.subtract(const Duration(hours: 13));
      await BorradorConteoStore(prefs, reloj: () => viejo)
          .guardar(clave(), BorradorConteo(guardadoEn: viejo, cantidades: const {'p_1': 2.0}));

      final store = BorradorConteoStore(prefs, reloj: () => ahora);
      expect(await store.leer(clave()), isNull);
      expect(prefs.getString(clave().valor), isNull);
    });

    test('borrar elimina el borrador', () async {
      final store = BorradorConteoStore(await SharedPreferences.getInstance(), reloj: () => ahora);
      await store.guardar(clave(), BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 2.0}));
      await store.borrar(clave());
      expect(await store.leer(clave()), isNull);
    });

    test('purga los borradores del formato antiguo y deja lo demás', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = BorradorConteoStore(prefs, reloj: () => ahora);
      await store.guardar(clave(), BorradorConteo(guardadoEn: ahora, cantidades: const {'p_1': 2.0}));
      await store.purgarFormatoAntiguo();
      expect(prefs.getString('corte_draft_3_apertura'), isNull);
      expect(prefs.getString('otra_preferencia'), 'se queda');
      expect(await store.leer(clave()), isNotNull, reason: 'no borra los del formato nuevo');
    });

    test('un borrador corrupto se trata como inexistente', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(clave().valor, '{no es json');
      expect(await BorradorConteoStore(prefs, reloj: () => ahora).leer(clave()), isNull);
    });
  });

  group('ResumenConteo', () {
    test('cuenta productos con cantidad y en cero', () {
      final r = ResumenConteo.de([item(1, cantidad: 2), item(2), item(3, cantidad: 0.25)]);
      expect(r.conCantidad, 2);
      expect(r.enCero, 1);
      expect(r.total, 3);
    });
  });
}
