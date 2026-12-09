/// Datos y textos del historial para autorizar correcciones de inventario.
class TurnoCorregible {
  final int id;
  final int sucursalId;
  final String sucursalNombre;
  final String barmanNombre;
  final String tipoTurno;
  final String estado;
  final DateTime apertura;
  final DateTime? cierre;
  final int conteoInicial;
  final int conteoFinal;
  final int correccionesBarman;
  final bool permisoPendiente;
  final String? permisoTipo;
  final String? motivo;
  final DateTime? autorizadoAt;

  TurnoCorregible.fromJson(Map<String, Object?> json)
      : id = (json['id'] as num).toInt(),
        sucursalId = (json['sucursal_id'] as num).toInt(),
        sucursalNombre = json['sucursal_nombre'] as String? ?? '',
        barmanNombre = json['barman_nombre'] as String? ?? '',
        tipoTurno = json['tipo_turno'] as String? ?? '',
        estado = json['estado'] as String? ?? '',
        // El historial entrega hora de Bolivia sin zona: conservar la hora local.
        apertura = DateTime.parse(json['fecha_apertura'] as String),
        cierre = _fechaOpcional(json['fecha_cierre']),
        conteoInicial =
            (json['conteo_inicial_productos'] as num?)?.toInt() ?? 0,
        conteoFinal = (json['conteo_final_productos'] as num?)?.toInt() ?? 0,
        correccionesBarman = (json['correcciones_barman'] as num?)?.toInt() ?? 0,
        permisoPendiente = json['permite_reconteo'] == true,
        permisoTipo = json['reconteo_tipo'] as String?,
        motivo = json['reconteo_motivo'] as String?,
        autorizadoAt = _fechaOpcional(json['reconteo_autorizado_at']);

  bool get abierto => estado == 'abierto';
  String get nombreTipo => tipoTurno == 'dia' ? 'Día' : 'Noche';
}

DateTime? _fechaOpcional(Object? valor) =>
    valor is String ? DateTime.tryParse(valor) : null;

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _diasCompletos = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String _hora(DateTime fecha) =>
    '${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
String _fechaCorta(DateTime fecha) =>
    '${_dias[fecha.weekday - 1]} ${fecha.day} ${_meses[fecha.month - 1]}';
DateTime _dia(DateTime fecha) => DateTime(fecha.year, fecha.month, fecha.day);

class GrupoTurnosCorreccion {
  final String titulo;
  final List<TurnoCorregible> turnos;

  GrupoTurnosCorreccion(this.titulo, this.turnos);
}

List<GrupoTurnosCorreccion> agruparTurnos(
  List<TurnoCorregible> turnos,
  DateTime ahora,
) {
  final ordenados = [...turnos]..sort((a, b) {
      if (a.abierto != b.abierto) return a.abierto ? -1 : 1;
      final porFecha = b.apertura.compareTo(a.apertura);
      return porFecha != 0 ? porFecha : b.id.compareTo(a.id);
    });
  final grupos = <GrupoTurnosCorreccion>[];
  final hoy = _dia(ahora);
  final ayer = DateTime(hoy.year, hoy.month, hoy.day - 1);
  DateTime? diaAnterior;
  for (final turno in ordenados) {
    final dia = _dia(turno.apertura);
    if (turno.abierto) {
      if (grupos.isEmpty) grupos.add(GrupoTurnosCorreccion('EN CURSO', []));
    } else if (dia != diaAnterior) {
      final prefijo = dia == hoy ? 'HOY · ' : (dia == ayer ? 'AYER · ' : '');
      grupos.add(GrupoTurnosCorreccion(
        '$prefijo${_fechaCorta(dia).toUpperCase()}',
        [],
      ));
      diaAnterior = dia;
    }
    grupos.last.turnos.add(turno);
  }
  return grupos;
}

String lineaHorario(TurnoCorregible turno) => turno.abierto
    ? '${turno.nombreTipo} · abrió ${_fechaCorta(turno.apertura)} ${_hora(turno.apertura)}'
    : '${turno.nombreTipo} · ${_hora(turno.apertura)} → ${turno.cierre == null ? 'Sin hora de cierre' : _hora(turno.cierre!)}';

String? alertaAbierto(TurnoCorregible turno, DateTime ahora) {
  if (!turno.abierto) return null;
  final tiempo = ahora.difference(turno.apertura);
  if (tiempo.inHours < 16) return null;
  if (tiempo.inDays > 0) {
    return 'abierto hace ${tiempo.inDays} ${tiempo.inDays == 1 ? 'día' : 'días'}';
  }
  return 'abierto hace ${tiempo.inHours} h';
}

String lineaConteos(TurnoCorregible turno) {
  final conteos = [
    if (turno.conteoInicial > 0) 'Inicial ✓ ${turno.conteoInicial}',
    if (turno.conteoFinal > 0) 'Final ✓ ${turno.conteoFinal}',
  ];
  return conteos.isEmpty ? 'Sin conteos' : conteos.join(' · ');
}

String? lineaPermiso(TurnoCorregible turno) => turno.permisoPendiente
    ? '🔓 Corrección de ${turno.permisoTipo ?? 'conteo'} pendiente: esperando al barman'
    : null;

List<String> opcionesCorreccion(TurnoCorregible turno) => [
      if (turno.conteoInicial > 0) 'apertura',
      if (turno.conteoFinal > 0) 'cierre',
    ];

String textoConfirmacion(TurnoCorregible turno, String tipo) =>
    'Vas a permitir que ${turno.barmanNombre} corrija el conteo ${tipo == 'apertura' ? 'INICIAL' : 'FINAL'} '
    'del turno ${turno.nombreTipo} de ${turno.sucursalNombre} del '
    '${_diasCompletos[turno.apertura.weekday - 1]} ${turno.apertura.day} '
    '${_meses[turno.apertura.month - 1]} (abrió ${_hora(turno.apertura)}).';

const motivosRapidos = [
  'Error al digitar',
  'Producto olvidado',
  'Contó otra caja',
];

String cantidadCorreccion(Object? valor) {
  final numero = valor is num ? valor : num.tryParse('$valor');
  if (numero == null) return '—';
  return numero.toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');
}

String horaCorreccion(Object? valor) {
  final fecha = valor is String ? DateTime.tryParse(valor) : null;
  if (fecha == null) return 'Sin hora';
  // ISO con zona se convierte a UTC-4; los datos sin zona ya son hora de La Paz.
  final local = fecha.isUtc ? fecha.subtract(const Duration(hours: 4)) : fecha;
  return _hora(local);
}

String origenCorreccion(Map<String, Object?> correccion) =>
    correccion['origen'] == 'barman'
        ? 'Corrección propia del barman'
        : 'Con permiso de ${correccion['admin_nombre'] ?? 'administrador no disponible'}';

String lineaCambioCorreccion(Map<String, Object?> cambio) =>
    '${cambio['nombre_producto'] ?? 'Producto'}: '
    '${cantidadCorreccion(cambio['valor_anterior'])} → '
    '${cantidadCorreccion(cambio['valor_nuevo'])}';
