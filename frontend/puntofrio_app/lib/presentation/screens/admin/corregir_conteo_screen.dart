import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/conteo/turnos_correccion.dart';
import '../../providers/auth_provider.dart';

Map<String, Object?> _mapa(Object? valor) =>
    Map<String, Object?>.from(valor as Map);

Object? _datos(Object? respuesta) {
  final sobre = _mapa(respuesta);
  if (sobre['success'] != true) {
    throw Exception(sobre['error'] ?? 'No se pudo completar la operación.');
  }
  return sobre['data'];
}

List<Map<String, Object?>> _filas(Object? datos) =>
    datos is List ? datos.map(_mapa).toList() : [];

String _mensajeError(Object error) {
  if (error is DioException) {
    final respuesta = error.response?.data;
    if (respuesta is Map) {
      final mensaje = respuesta['error'] ?? respuesta['message'];
      if (mensaje is String && mensaje.isNotEmpty) return mensaje;
    }
    return 'No se pudo conectar con el servidor. Revisa tu conexión.';
  }
  return error.toString().replaceFirst('Exception: ', '');
}

class CorregirConteoScreen extends ConsumerStatefulWidget {
  final DateTime Function()? reloj;

  const CorregirConteoScreen({super.key, this.reloj});

  @override
  ConsumerState<CorregirConteoScreen> createState() =>
      _CorregirConteoScreenState();
}

class _CorregirConteoScreenState extends ConsumerState<CorregirConteoScreen> {
  List<Map<String, Object?>> _sucursales = [];
  List<TurnoCorregible> _turnos = [];
  int? _sucursalId;
  int _dias = 7;
  int _peticion = 0;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarSucursales();
    _cargarTurnos();
  }

  Future<void> _cargarSucursales() async {
    try {
      final respuesta = await ref.read(apiClientProvider).get('/sucursales');
      final sucursales = _filas(_datos(respuesta.data))
          .where((s) => s['activo'] == true || s['activo'] == 1)
          .toList();
      if (mounted) setState(() => _sucursales = sucursales);
    } catch (_) {
      // El historial sigue disponible con el filtro Todas.
      if (mounted) setState(() => _sucursales = []);
    }
  }

  Future<void> _cargarTurnos() async {
    final peticion = ++_peticion;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final respuesta = await ref.read(apiClientProvider).get(
        '/turnos/historial-cortes',
        queryParameters: {
          'incluir_abiertos': 1,
          'dias': _dias,
          if (_sucursalId != null) 'sucursal_id': _sucursalId,
        },
      );
      final turnos =
          _filas(_datos(respuesta.data)).map(TurnoCorregible.fromJson).toList();
      if (!mounted || peticion != _peticion) return;
      setState(() => _turnos = turnos);
    } catch (e) {
      if (!mounted || peticion != _peticion) return;
      setState(
          () => _error = 'No se pudo cargar el historial. ${_mensajeError(e)}');
    } finally {
      if (mounted && peticion == _peticion) {
        setState(() => _cargando = false);
      }
    }
  }

  Future<void> _abrirTurno(TurnoCorregible turno) async {
    final actualizado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HojaCorreccion(turno: turno),
    );
    if (actualizado == true && mounted) await _cargarTurnos();
  }

  Future<void> _verCorrecciones(TurnoCorregible turno) async {
    try {
      final respuesta = await ref.read(apiClientProvider).get('/turnos/${turno.id}/correcciones');
      final correcciones = _filas(_datos(respuesta.data));
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Correcciones del turno #${turno.id}', style: Theme.of(ctx).textTheme.titleLarge),
                for (final correccion in correcciones) ...[
                  const Divider(),
                  Text(horaCorreccion(correccion['fecha'])),
                  Text(correccion['motivo'] as String? ?? ''),
                  Text(origenCorreccion(correccion)),
                  for (final cambio in _filas(correccion['cambios']))
                    Text(lineaCambioCorreccion(cambio)),
                ],
                if (correcciones.isEmpty) const Text('Sin correcciones registradas.'),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cerrar'),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_mensajeError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ahora = (widget.reloj ?? DateTime.now)();
    final grupos = agruparTurnos(_turnos, ahora);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Corregir un conteo'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando ? null : _cargarTurnos,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Todas'),
                        selected: _sucursalId == null,
                        onSelected: (_) {
                          setState(() => _sucursalId = null);
                          _cargarTurnos();
                        },
                      ),
                      for (final sucursal in _sucursales)
                        ChoiceChip(
                          label: Text(sucursal['nombre'] as String? ?? ''),
                          selected: _sucursalId == sucursal['id'],
                          onSelected: (_) {
                            setState(() =>
                                _sucursalId = (sucursal['id'] as num).toInt());
                            _cargarTurnos();
                          },
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final dias in [1, 7, 30])
                        ChoiceChip(
                          label: Text(dias == 1 ? 'Hoy' : '$dias días'),
                          selected: _dias == dias,
                          onSelected: (_) {
                            setState(() => _dias = dias);
                            _cargarTurnos();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: _cargando
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!),
                                TextButton(
                                  onPressed: _cargarTurnos,
                                  child: const Text('Reintentar'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _cargarTurnos,
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (grupos.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text(
                                        'No hay turnos para estos filtros.'),
                                  ),
                                for (final grupo in grupos) ...[
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Text(grupo.titulo,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall),
                                  ),
                                  for (final turno in grupo.turnos)
                                    _tarjeta(turno, ahora),
                                ],
                              ],
                            ),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(TurnoCorregible turno, DateTime ahora) {
    final alerta = alertaAbierto(turno, ahora);
    final permiso = lineaPermiso(turno);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _abrirTurno(turno),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${turno.sucursalNombre} · ${turno.barmanNombre}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                children: [
                  Text('Turno #${turno.id}'),
                  Text(turno.estado.toUpperCase(),
                      style: TextStyle(
                        color: turno.abierto ? Colors.orange : null,
                        fontWeight: FontWeight.bold,
                      )),
                ],
              ),
              const SizedBox(height: 4),
              Text(lineaHorario(turno)),
              Text(lineaConteos(turno)),
              if (alerta != null)
                Text(alerta, style: const TextStyle(color: Colors.orange)),
              if (permiso != null) Text(permiso),
              if (turno.correccionesBarman > 0)
                TextButton(
                  onPressed: () => _verCorrecciones(turno),
                  child: Text('✏️ El barman corrigió (${turno.correccionesBarman})'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HojaCorreccion extends ConsumerStatefulWidget {
  final TurnoCorregible turno;

  const _HojaCorreccion({required this.turno});

  @override
  ConsumerState<_HojaCorreccion> createState() => _HojaCorreccionState();
}

class _HojaCorreccionState extends ConsumerState<_HojaCorreccion> {
  final _motivo = TextEditingController();
  late final List<String> _opciones;
  String? _tipo;
  String? _error;
  String? _errorConteo;
  String? _errorMotivo;
  List<Map<String, Object?>>? _conteo;
  bool _cargandoConteo = false;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _opciones = opcionesCorreccion(widget.turno);
    _tipo = _opciones.isEmpty ? null : _opciones.first;
    if (_opciones.contains(widget.turno.permisoTipo)) {
      _tipo = widget.turno.permisoTipo;
    }
  }

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _verConteo() async {
    setState(() {
      _cargandoConteo = true;
      _errorConteo = null;
    });
    try {
      final respuesta = await ref
          .read(apiClientProvider)
          .get('/turnos/${widget.turno.id}/corte-inicial');
      final datos = _mapa(_datos(respuesta.data));
      final conteo = _filas(datos['items']);
      if (mounted) setState(() => _conteo = conteo);
    } catch (e) {
      if (mounted) setState(() => _errorConteo = _mensajeError(e));
    } finally {
      if (mounted) setState(() => _cargandoConteo = false);
    }
  }

  Future<void> _autorizar() async {
    final motivo = _motivo.text.trim();
    if (motivo.isEmpty) {
      setState(() => _errorMotivo = 'Escribe o elige el motivo');
      return;
    }
    if (_tipo == null || _enviando) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar corrección'),
        content: Text(textoConfirmacion(widget.turno, _tipo!)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sí, autorizar'),
          ),
        ],
      ),
    );
    if (confirmado == true && mounted) {
      await _enviar(
          'autorizar-reconteo', {'tipo_corte': _tipo, 'motivo': motivo});
    }
  }

  Future<void> _enviar(String accion, [Map<String, Object?>? datos]) async {
    if (_enviando) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final respuesta = await ref
          .read(apiClientProvider)
          .post('/turnos/${widget.turno.id}/$accion', data: datos);
      _datos(respuesta.data);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = _mensajeError(e));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final turno = widget.turno;
    final permiso = lineaPermiso(turno);
    final campoCantidad =
        _tipo == 'cierre' ? 'cantidad_final' : 'cantidad_inicial';
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .85,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Turno #${turno.id}',
                    style: Theme.of(context).textTheme.titleLarge),
                Text('${turno.sucursalNombre} · ${turno.barmanNombre}'),
                Text(lineaHorario(turno)),
                const SizedBox(height: 12),
                if (permiso != null) ...[
                  Text(permiso),
                  if (turno.motivo?.isNotEmpty == true) Text(turno.motivo!),
                ],
                if (_opciones.isEmpty)
                  const Text('Este turno no tiene conteos para corregir.'),
                if (_opciones.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final tipo in _opciones)
                        ChoiceChip(
                          label: Text(tipo == 'apertura'
                              ? 'Conteo inicial'
                              : 'Conteo final'),
                          selected: _tipo == tipo,
                          onSelected: _enviando
                              ? null
                              : (_) => setState(() => _tipo = tipo),
                        ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: _cargandoConteo ? null : _verConteo,
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Ver lo contado'),
                  ),
                  if (_cargandoConteo) const LinearProgressIndicator(),
                  if (_errorConteo != null) Text(_errorConteo!),
                  if (_conteo != null)
                    for (final item in _conteo!)
                      if (item[campoCantidad] != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                              '${item['nombre'] ?? item['producto_nombre'] ?? 'Sin nombre'}: ${item[campoCantidad]}'),
                        ),
                ],
                if (!turno.permisoPendiente && _opciones.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('Motivo de la corrección'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final motivo in motivosRapidos)
                        ActionChip(
                          label: Text(motivo),
                          onPressed: _enviando
                              ? null
                              : () {
                                  _motivo.text = motivo;
                                  setState(() => _errorMotivo = null);
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _motivo,
                    enabled: !_enviando,
                    maxLength: 255,
                    minLines: 1,
                    maxLines: 3,
                    onChanged: (_) => setState(() => _errorMotivo = null),
                    decoration: InputDecoration(
                      labelText: 'Motivo',
                      border: const OutlineInputBorder(),
                      errorText: _errorMotivo,
                    ),
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
                if (_enviando) const LinearProgressIndicator(),
                if (turno.permisoPendiente)
                  FilledButton(
                    onPressed:
                        _enviando ? null : () => _enviar('cancelar-reconteo'),
                    child: const Text('Cancelar permiso'),
                  )
                else if (_opciones.isNotEmpty)
                  FilledButton(
                    onPressed: _enviando ? null : _autorizar,
                    child: const Text('Autorizar corrección'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
