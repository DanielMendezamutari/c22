import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/login_screen.dart';
import '../cobro/resumen_cajera_screen.dart';
import '../cobro/liquidacion_jornal_garzon_screen.dart';
import '../ingreso/ingreso_mercaderia_screen.dart';
import '../transformacion/transformacion_screen.dart';
import '../turnos/conteo_pdf_service.dart';
import '../turnos/corte_inventario_screen.dart';
import '../turnos/bajas_roturas_screen.dart';
import '../traspasos/enviar_traspaso_screen.dart';
import '../traspasos/recibir_traspaso_screen.dart';
import '../../providers/auth_provider.dart';

class DashboardBarmanScreen extends ConsumerStatefulWidget {
  const DashboardBarmanScreen({super.key});

  @override
  ConsumerState<DashboardBarmanScreen> createState() => _DashboardBarmanScreenState();
}

class _DashboardBarmanScreenState extends ConsumerState<DashboardBarmanScreen> {
  bool _permiteReconteo = false;
  String _reconteoTipo = 'apertura';
  String? _reconteoMotivo;
  int? _turnoActivoId;
  int? _turnoReconteoId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consultarEstadoTurno();
    });
  }

  Future<void> _consultarEstadoTurno() async {
    await _consultarTurnoActivo();
  }

  Future<int?> _consultarTurnoActivo() async {
    final auth = ref.read(authProvider);
    Map<String, Object?>? turnoActivo;
    int? turnoId;
    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/turnos/activo', queryParameters: {
        'barman_id': auth.usuarioId,
        'sucursal_id': auth.sucursalId,
      });

      if (res.statusCode == 200 && res.data['success'] == true && res.data['data'] != null) {
        final d = Map<String, Object?>.from(res.data['data'] as Map);
        final id = d['id'] as int;
        turnoActivo = d;
        turnoId = id;
        ref.read(authProvider.notifier).actualizarTurnoActivo(id);
        if (mounted) {
          setState(() {
            _turnoActivoId = id;
          });
        }
      }
    } catch (_) {}
    if (mounted) await _consultarReconteoPendiente(turnoActivo);
    return turnoId;
  }

  Future<void> _consultarReconteoPendiente(Map<String, Object?>? turnoActivo) async {
    // El permiso del turno activo solo respalda una consulta fallida.
    int? turnoId;
    String tipo = 'apertura';
    String? motivo;
    if (turnoActivo != null && turnoActivo['permite_reconteo'] == true) {
      turnoId = turnoActivo['id'] as int;
      tipo = turnoActivo['reconteo_tipo'] as String? ?? 'apertura';
      motivo = turnoActivo['reconteo_motivo'] as String?;
    }
    try {
      final res = await ref.read(apiClientProvider).get('/turnos/reconteo-pendiente');
      if (res.statusCode == 200 && res.data['success'] == true) {
        final datos = res.data['data'] as Map<String, Object?>?;
        turnoId = datos?['turno_id'] as int?;
        tipo = datos?['reconteo_tipo'] as String? ?? 'apertura';
        motivo = datos?['reconteo_motivo'] as String?;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _turnoReconteoId = turnoId;
      _permiteReconteo = turnoId != null;
      _reconteoTipo = tipo;
      _reconteoMotivo = motivo;
    });
  }

  Future<void> _abrirPantallaReconteo(BuildContext context) async {
    if (_turnoReconteoId == null) return;
    final tipo = _reconteoTipo == 'cierre' ? TipoOperacionCorte.cierre : TipoOperacionCorte.apertura;
    final res = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CorteInventarioScreen(
          tipoOperacion: tipo,
          turnoId: _turnoReconteoId,
          esModoReconteo: true,
          reconteoTipo: _reconteoTipo,
        ),
      ),
    );

    if (res == true) {
      _consultarEstadoTurno();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF121620),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B2332),
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              auth.sucursalNombre ?? 'Grupo Punto Frío',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.amberAccent),
            ),
            Text(
              'Barman: ${auth.nombre ?? 'Operador'}',
              style: const TextStyle(fontSize: 13, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white70),
            onPressed: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _consultarEstadoTurno,
        color: Colors.amberAccent,
        backgroundColor: const Color(0xFF1B2332),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              if (_permiteReconteo) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFB7950B), Color(0xFFD4AC0D)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withOpacity(0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Colors.white24,
                        radius: 22,
                        child: Icon(Icons.restart_alt, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '¡RECONTEO AUTORIZADO (${_reconteoTipo.toUpperCase()})!',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _reconteoMotivo ?? 'El administrador autorizó corregir el conteo previo.',
                              style: const TextStyle(color: Colors.white, fontSize: 12),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B2332),
                          foregroundColor: Colors.amberAccent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                        onPressed: () => _abrirPantallaReconteo(context),
                        child: const Text(
                          'CORREGIR',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 0.95,
                children: [
            _buildActionCard(
              context: context,
              title: 'REGISTRAR RELLENO',
              subtitle: 'Transformación Corona (1 Bs/u)',
              icon: Icons.local_bar,
              gradient: const [Color(0xFFE67E22), Color(0xFFD35400)],
              onTap: () async {
                final turnoId = await _asegurarTurnoActivo(context, ref, auth);
                if (!context.mounted) return;
                if (turnoId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Colors.orange,
                      content: Text('⚠️ Debes aperturar tu turno primero en "Corte Inventario".'),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const TransformacionScreen()),
                );
              },
            ),
            _buildActionCard(
              context: context,
              title: 'RESUMEN A CAJERA',
              subtitle: 'Cobro inmediato con reloj dinámico',
              icon: Icons.point_of_sale,
              gradient: const [Color(0xFF27AE60), Color(0xFF2ECC71)],
              onTap: () async {
                final turnoId = await _asegurarTurnoActivo(context, ref, auth);
                if (!context.mounted) return;
                if (turnoId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Colors.orange,
                      content: Text('⚠️ No tienes un turno activo abierto para cobrar.'),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => ResumenCajeraScreen(turnoId: turnoId)),
                );
              },
            ),
            _buildActionCard(
              context: context,
              title: 'CORTE INVENTARIO',
              subtitle: 'Apertura / Cierre con fracciones 1/4',
              icon: Icons.inventory_2,
              gradient: const [Color(0xFF2980B9), Color(0xFF3498DB)],
              onTap: () async {
                await _asegurarTurnoActivo(context, ref, auth);
                if (!context.mounted) return;
                final updatedAuth = ref.read(authProvider);

                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
                  backgroundColor: const Color(0xFF1B2332),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  builder: (ctx) => SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Corte Físico de Inventario',
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 16),

                          if (_permiteReconteo) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: Colors.amber.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.amberAccent, width: 1.5),
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.restart_alt, color: Colors.amberAccent, size: 30),
                                title: Text(
                                  '🔄 CORREGIR RECONTEO (${_reconteoTipo.toUpperCase()})',
                                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'Autorizado por Admin: ${_reconteoMotivo ?? "Corregir conteo"}. Valores previos precargados.',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  _abrirPantallaReconteo(context);
                                },
                              ),
                            ),
                            const Divider(color: Colors.white24),
                          ],

                          // Si hay turno activo: Botón para Ver/Re-imprimir Conteo Inicial las veces que quiera
                          if (updatedAuth.turnoActivoId != null) ...[
                            ListTile(
                              leading: const Icon(Icons.edit_note, color: Colors.amberAccent),
                              title: const Text('Corregir mi conteo inicial', style: TextStyle(color: Colors.white)),
                              onTap: () async {
                                Navigator.of(ctx).pop();
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CorteInventarioScreen(
                                      tipoOperacion: TipoOperacionCorte.apertura,
                                      turnoId: updatedAuth.turnoActivoId,
                                      esAutocorreccion: true,
                                    ),
                                  ),
                                );
                                if (mounted) await _consultarEstadoTurno();
                              },
                            ),
                            ListTile(
                              leading: const Icon(Icons.picture_as_pdf, color: Colors.amberAccent),
                              title: const Text('📄 Ver / Re-imprimir Conteo Inicial', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              subtitle: Text('Turno #${updatedAuth.turnoActivoId} activo - Generar PDF e imprimir o WhatsApp', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _verConteoApertura(context, ref, updatedAuth.turnoActivoId!);
                              },
                            ),
                            const Divider(color: Colors.white12),
                            ListTile(
                              leading: const Icon(Icons.lock_clock, color: Color(0xFFE74C3C)),
                              title: const Text('Corte de Cierre (Final de Turno)', style: TextStyle(color: Colors.white)),
                              subtitle: const Text('Inmutable - Cierra turno y congela corte', style: TextStyle(color: Colors.white60)),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CorteInventarioScreen(
                                      tipoOperacion: TipoOperacionCorte.cierre,
                                      turnoId: updatedAuth.turnoActivoId,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ] else ...[
                            ListTile(
                              leading: const Icon(Icons.login, color: Color(0xFF5DADE2)),
                              title: const Text('Corte de Apertura (Inicio de Turno)', style: TextStyle(color: Colors.white)),
                              subtitle: const Text('Asentar stock físico recibido para iniciar turno', style: TextStyle(color: Colors.white60)),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const CorteInventarioScreen(tipoOperacion: TipoOperacionCorte.apertura),
                                  ),
                                );
                              },
                            ),
                          ],
                          const Divider(color: Colors.white12),
                          ListTile(
                            leading: const Icon(Icons.history, color: Color(0xFF3498DB)),
                            title: const Text('📜 Historial de Cortes Anteriores', style: TextStyle(color: Colors.white)),
                            subtitle: const Text('Consultar e imprimir conteos de turnos cerrados', style: TextStyle(color: Colors.white60)),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              _mostrarHistorialCortes(context, ref, auth.sucursalId ?? 1);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            _buildActionCard(
              context: context,
              title: 'NUEVO INGRESO',
              subtitle: 'Recepción con foto de nota',
              icon: Icons.camera_alt,
              gradient: const [Color(0xFF8E44AD), Color(0xFF9B59B6)],
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const IngresoMercaderiaScreen()),
                );
              },
            ),
            _buildActionCard(
              context: context,
              title: 'TRASPASOS',
              subtitle: 'Custodia entre Casa22, Coron y Madan',
              icon: Icons.swap_horiz,
              gradient: const [Color(0xFF16A085), Color(0xFF1ABC9C)],
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: const Color(0xFF1B2332),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  builder: (ctx) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Traspasos Inter-Sucursales',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),
                        ListTile(
                          leading: const Icon(Icons.outbox, color: Color(0xFF1ABC9C)),
                          title: const Text('Despachar Mercadería (Salida)', style: TextStyle(color: Colors.white)),
                          subtitle: const Text('Enviar a Casa22, Casa Coron o Madan', style: TextStyle(color: Colors.white60)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const EnviarTraspasoScreen()),
                            );
                          },
                        ),
                        const Divider(color: Colors.white12),
                        ListTile(
                          leading: const Icon(Icons.move_to_inbox, color: Color(0xFF2ECC71)),
                          title: const Text('Recepcionar Mercadería (Entrada)', style: TextStyle(color: Colors.white)),
                          subtitle: const Text('Contar bultos y registrar mermas en tránsito', style: TextStyle(color: Colors.white60)),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const RecibirTraspasoScreen()),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            _buildActionCard(
              context: context,
              title: 'BAJAS / ROTURAS',
              subtitle: 'Declaración de botellas rotas',
              icon: Icons.remove_circle_outline,
              gradient: const [Color(0xFFC0392B), Color(0xFFE74C3C)],
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const BajasRoturasScreen()),
                );
              },
            ),
            _buildActionCard(
              context: context,
              title: 'LIQUIDAR JORNAL',
              subtitle: 'Cobro de turno día con descuento por faltante',
              icon: Icons.payments_outlined,
              gradient: const [Color(0xFF1E3C72), Color(0xFF2A5298)],
              onTap: () async {
                await _asegurarTurnoActivo(context, ref, auth);
                if (!context.mounted) return;
                final updatedAuth = ref.read(authProvider);

                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => LiquidacionJornalGarzonScreen(
                      turnoId: updatedAuth.turnoActivoId ?? 1,
                      jornalBase: 120.0,
                      faltanteBotellas: 0.0,
                      costoBotella: 15.0,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    ),
  ),
),
);
}

  Widget _buildActionCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradient,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: gradient.first.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: Colors.white24,
                radius: 24,
                child: Icon(icon, color: Colors.white, size: 28),
              ),
              const Spacer(),
              Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 0.5),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _verConteoApertura(BuildContext context, WidgetRef ref, int turnoId) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Colors.amberAccent)),
    );

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/turnos/$turnoId/corte-inicial');
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

      if (res.data['success'] == true && res.data['data'] != null) {
        final data = res.data['data'];
        final List<Map<String, dynamic>> items = List<Map<String, dynamic>>.from(data['items'] ?? []);

        if (!context.mounted) return;
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1B2332),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: const [
                Icon(Icons.description, color: Color(0xFF3498DB), size: 26),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Conteo Físico de Apertura',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Turno #${data['turno_id']} - ${data['sucursal']}',
                    style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 4),
                Text('Barman: ${data['barman']}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 12),
                Text('Total Artículos Contados: ${items.length}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.share, size: 20),
                    label: const Text('COMPARTIR EN WHATSAPP', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      await ConteoPdfService.compartirEnWhatsApp(
                        context: ctx,
                        turnoId: data['turno_id'] as int,
                        sucursal: data['sucursal'] as String,
                        barman: data['barman'] as String,
                        tipoTurno: data['tipo_turno'] as String,
                        items: items,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF3498DB),
                      side: const BorderSide(color: Color(0xFF3498DB)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.picture_as_pdf, size: 20),
                    label: const Text('VER / IMPRIMIR PDF', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      await ConteoPdfService.previsualizarOImprimir(
                        context: ctx,
                        turnoId: data['turno_id'] as int,
                        sucursal: data['sucursal'] as String,
                        barman: data['barman'] as String,
                        tipoTurno: data['tipo_turno'] as String,
                        items: items,
                      );
                    },
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('CERRAR', style: TextStyle(color: Colors.white60)),
              ),
            ],
          ),
        );
      } else {
        throw Exception(res.data['error'] ?? 'No se encontró conteo');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar conteo: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<void> _mostrarHistorialCortes(BuildContext context, WidgetRef ref, int sucursalId) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Colors.amberAccent)),
    );

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/turnos/historial-cortes?sucursal_id=$sucursalId');
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

      final List turnos = res.data['success'] == true ? (res.data['data'] as List? ?? []) : [];

      if (!context.mounted) return;
      showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF1B2332),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('📜 Historial de Cortes Cerrados', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white70), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const SizedBox(height: 8),
              if (turnos.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('No hay turnos cerrados registrados todavía.', style: TextStyle(color: Colors.white54))),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: turnos.length,
                    separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                    itemBuilder: (_, i) {
                      final t = turnos[i];
                      return ListTile(
                        leading: const CircleAvatar(backgroundColor: Color(0xFF2980B9), child: Icon(Icons.receipt_long, color: Colors.white, size: 20)),
                        title: Text('Turno #${t['id']} (${t['tipo_turno']?.toString().toUpperCase()})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text('Barman: ${t['barman_nombre']}\nCierre: ${t['fecha_cierre'] ?? 'N/A'}', style: const TextStyle(color: Colors.white60, fontSize: 12)),
                        trailing: const Icon(Icons.picture_as_pdf, color: Colors.amberAccent),
                        onTap: () {
                          Navigator.pop(ctx);
                          _verConteoApertura(context, ref, t['id'] as int);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar historial: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<int?> _asegurarTurnoActivo(BuildContext context, WidgetRef ref, AuthState auth) async {
    if (auth.turnoActivoId != null) {
      _turnoActivoId ??= auth.turnoActivoId;
      return auth.turnoActivoId;
    }

    return _consultarTurnoActivo();
  }
}
