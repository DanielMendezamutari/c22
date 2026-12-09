import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ClaveBorradorConteo {
  static const prefijo = 'corte_draft_v2_';

  final int usuarioId;
  final int sucursalId;
  final String tipoOperacion;
  final bool esReconteo;
  final int? turnoId;

  const ClaveBorradorConteo({
    required this.usuarioId,
    required this.sucursalId,
    required this.tipoOperacion,
    required this.esReconteo,
    this.turnoId,
  });

  String get valor => '$prefijo${usuarioId}_${sucursalId}_${tipoOperacion}_'
      '${esReconteo ? 'reconteo' : 'normal'}_${turnoId ?? 'nuevo'}';
}

class BorradorConteo {
  final DateTime guardadoEn;
  final String? tipoTurno;
  final Map<String, double> cantidades;
  final List<Map<String, Object?>> provisionales;

  const BorradorConteo({
    required this.guardadoEn,
    required this.cantidades,
    this.tipoTurno,
    this.provisionales = const [],
  });

  bool estaVencido(DateTime ahora) =>
      ahora.difference(guardadoEn) >= const Duration(hours: 12);

  Map<String, Object?> toJson() => {
        'guardado_en': guardadoEn.toIso8601String(),
        'tipo_turno': tipoTurno,
        'cantidades': cantidades,
        'provisionales': provisionales,
      };

  factory BorradorConteo.fromJson(Map<String, Object?> json) {
    final cantidades = (json['cantidades'] as Map<String, Object?>).map(
      (clave, valor) => MapEntry(clave, (valor as num).toDouble()),
    );
    final provisionales = (json['provisionales'] as List<Object?>)
        .map((item) => Map<String, Object?>.from(item as Map))
        .toList();
    final tipoTurno = json['tipo_turno'] as String?;
    if (tipoTurno != null && tipoTurno != 'dia' && tipoTurno != 'noche') {
      throw const FormatException('Tipo de turno inválido');
    }
    for (final item in provisionales) {
      if (item['nombre_provisional'] is! String || item['cantidad'] is! num) {
        throw const FormatException('Producto provisional inválido');
      }
    }
    return BorradorConteo(
      guardadoEn: DateTime.parse(json['guardado_en'] as String),
      tipoTurno: tipoTurno,
      cantidades: cantidades,
      provisionales: provisionales,
    );
  }
}

List<Map<String, Object?>> aplicarBorrador(
  List<Map<String, Object?>> items,
  BorradorConteo borrador, {
  required bool esApertura,
}) {
  final resultado = items.map((item) => Map<String, Object?>.of(item)).toList();

  void aplicarCantidad(Map<String, Object?> item, double cantidad) {
    item['cantidad'] = cantidad;
    if (esApertura) {
      item['cantidad_inicial'] = cantidad;
      item['total_disponible'] =
          cantidad + ((item['ingresos'] as num?)?.toDouble() ?? 0);
    }
  }

  for (final item in resultado) {
    final clave = 'p_${item['producto_id']}';
    if (item['es_provisional'] != true &&
        borrador.cantidades.containsKey(clave)) {
      aplicarCantidad(item, borrador.cantidades[clave]!);
    }
  }
  for (final provisional in borrador.provisionales) {
    final indice = resultado.indexWhere((item) =>
        item['es_provisional'] == true &&
        item['nombre_provisional'] == provisional['nombre_provisional']);
    final Map<String, Object?> item;
    if (indice >= 0) {
      item = resultado[indice];
    } else {
      item = Map<String, Object?>.of(provisional);
      resultado.insert(0, item);
    }
    aplicarCantidad(item, (provisional['cantidad'] as num).toDouble());
  }
  return resultado;
}

class BorradorConteoStore {
  final SharedPreferences _prefs;
  final DateTime Function() _reloj;

  BorradorConteoStore(this._prefs, {DateTime Function()? reloj})
      : _reloj = reloj ?? DateTime.now;

  Future<void> guardar(
      ClaveBorradorConteo clave, BorradorConteo borrador) async {
    await _prefs.setString(clave.valor, jsonEncode(borrador.toJson()));
  }

  Future<BorradorConteo?> leer(ClaveBorradorConteo clave) async {
    if (!_prefs.containsKey(clave.valor)) return null;
    try {
      final json =
          jsonDecode(_prefs.getString(clave.valor)!) as Map<String, Object?>;
      final borrador = BorradorConteo.fromJson(json);
      if (!borrador.estaVencido(_reloj())) return borrador;
    } catch (_) {
      // Un borrador ilegible no debe impedir cargar los datos del servidor.
    }
    await borrar(clave);
    return null;
  }

  Future<void> borrar(ClaveBorradorConteo clave) async {
    await _prefs.remove(clave.valor);
  }

  Future<void> purgarFormatoAntiguo() async {
    for (final clave in _prefs.getKeys()) {
      if (clave.startsWith('corte_draft_') &&
          !clave.startsWith(ClaveBorradorConteo.prefijo)) {
        await _prefs.remove(clave);
      }
    }
  }
}

class ResumenConteo {
  final int conCantidad;
  final int enCero;

  const ResumenConteo({required this.conCantidad, required this.enCero});

  int get total => conCantidad + enCero;

  factory ResumenConteo.de(List<Map<String, Object?>> items) {
    final conCantidad =
        items.where((item) => ((item['cantidad'] as num?) ?? 0) > 0).length;
    return ResumenConteo(
      conCantidad: conCantidad,
      enCero: items.length - conCantidad,
    );
  }
}
