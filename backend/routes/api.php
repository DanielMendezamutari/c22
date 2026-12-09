<?php

use App\Infrastructure\Http\Controllers\Api\TransformacionController;
use App\Infrastructure\Http\Controllers\Api\TurnoController;
use App\Infrastructure\Http\Controllers\Api\CorreccionConteoController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function () {
    // Autenticación por PIN y Bootstrap - User Story 7 & Web Auth User Story 27
    Route::get('/auth/sucursales', [\App\Infrastructure\Http\Controllers\Api\AuthController::class, 'listarSucursales']);
    Route::get('/auth/sucursales-usuarios', [\App\Infrastructure\Http\Controllers\Api\AuthController::class, 'listarSucursalesYUsuarios']);
    Route::post('/auth/login-pin', [\App\Infrastructure\Http\Controllers\Api\AuthController::class, 'loginPin']);
    Route::post('/auth/web/login', [\App\Infrastructure\Http\Controllers\Api\AuthController::class, 'loginWeb']);
    Route::get('/auth/me', [\App\Infrastructure\Http\Controllers\Api\AuthController::class, 'me']);

    // Transformaciones (Relleno y Bajas) - User Story 1
    Route::post('/transformaciones/relleno', [TransformacionController::class, 'registrarRelleno']);
    Route::post('/transformaciones/baja', [TransformacionController::class, 'registrarBaja']);

    // Cobro a Cajera y Resumen Dinámico - User Story 1 & User Story 24
    Route::middleware('auth:sanctum')->group(function () {
        Route::get('/turnos/correcciones-hoy', [CorreccionConteoController::class, 'correccionesHoy']);
        Route::get('/turnos/{id}/correcciones', [CorreccionConteoController::class, 'correcciones']);
        Route::post('/turnos/{id}/autocorreccion-inicial', [CorreccionConteoController::class, 'autocorreccionInicial']);
    });
    Route::get('/turnos/reconteo-pendiente', [TurnoController::class, 'reconteoPendiente']);
    Route::get('/turnos/{id}/resumen-cajera', [TurnoController::class, 'resumenCajera']);
    Route::post('/turnos/{id}/cobro-recibido', [TurnoController::class, 'cobroRecibido']);
    Route::post('/turnos/{id}/confirmar-pago-comision', [TurnoController::class, 'confirmarPagoComision']);
    Route::post('/turnos/{id}/liquidar-garzon', [TurnoController::class, 'liquidarGarzon']);

    // Gestión de Turnos de 12h y Cortes de Inventario - User Story 3
    Route::post('/turnos/abrir', [TurnoController::class, 'abrirTurno']);
    Route::post('/turnos/{id}/cerrar', [TurnoController::class, 'cerrarTurno']);
    Route::get('/turnos/activo', [TurnoController::class, 'turnoActivo']);
    Route::get('/turnos/{id}/corte-inicial', [TurnoController::class, 'corteInicial']);
    Route::get('/turnos/historial-cortes', [TurnoController::class, 'historialCortes']);
    Route::get('/productos/corte', [TurnoController::class, 'productosParaCorte']);

    // Recepción de Mercadería Externa - User Story 2
    Route::post('/ingresos', [\App\Infrastructure\Http\Controllers\Api\IngresoController::class, 'registrarIngreso']);
    Route::post('/inventario/ingreso', [\App\Infrastructure\Http\Controllers\Api\IngresoController::class, 'registrarIngreso']);

    // Auditoría, Conciliación Ticket Z y Liquidación Semanal - User Story 5 & 6
    Route::post('/auditoria/calcular', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'calcularAuditoria']);
    Route::get('/liquidaciones/semanal', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'liquidacionSemanal']);
    Route::get('/auditoria/ratios', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'reporteRatios']);

    // Gestión Dinámica de Recetas y Combos - User Story 6 & 12
    Route::get('/recetas/transformacion', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'listarTransformaciones']);
    Route::post('/recetas/transformacion', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'guardarTransformacion']);
    Route::put('/recetas/transformacion/{id}', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'guardarTransformacion']);
    Route::delete('/recetas/transformacion/{id}', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'eliminarTransformacion']);
    Route::get('/recetas/combos', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'listarCombos']);
    Route::post('/recetas/combos', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'guardarCombo']);
    Route::put('/recetas/combos/{id}', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'guardarCombo']);
    Route::delete('/recetas/combos/{id}', [\App\Infrastructure\Http\Controllers\Api\RecetaController::class, 'eliminarCombo']);

    // Traspasos Inter-Sucursales - User Story 4 & User Story 21
    Route::post('/traspasos/enviar', [\App\Infrastructure\Http\Controllers\Api\TraspasoController::class, 'enviar']);
    Route::post('/traspasos/{id}/recibir', [\App\Infrastructure\Http\Controllers\Api\TraspasoController::class, 'recibir']);
    Route::get('/traspasos/pendientes', [\App\Infrastructure\Http\Controllers\Api\TraspasoController::class, 'listarPendientes']);
    Route::get('/traspasos/stock-disponible', [\App\Infrastructure\Http\Controllers\Api\TraspasoController::class, 'stockDisponible']);

    // Catálogo Maestro de Productos - User Story 8
    Route::get('/productos', [\App\Infrastructure\Http\Controllers\Api\ProductoController::class, 'index']);
    Route::post('/productos', [\App\Infrastructure\Http\Controllers\Api\ProductoController::class, 'store']);
    Route::put('/productos/{id}', [\App\Infrastructure\Http\Controllers\Api\ProductoController::class, 'update']);
    Route::patch('/productos/{id}/toggle-activo', [\App\Infrastructure\Http\Controllers\Api\ProductoController::class, 'toggleActivo']);

    // Gestión Integral de Usuarios y PINs - User Story 9
    Route::get('/usuarios', [\App\Infrastructure\Http\Controllers\Api\UserController::class, 'index']);
    Route::post('/usuarios', [\App\Infrastructure\Http\Controllers\Api\UserController::class, 'store']);
    Route::put('/usuarios/{id}', [\App\Infrastructure\Http\Controllers\Api\UserController::class, 'update']);
    Route::put('/usuarios/{id}/pin', [\App\Infrastructure\Http\Controllers\Api\UserController::class, 'cambiarPin']);

    // Declaración Directa de Bajas y Roturas en Barra - User Story 10 & 14
    Route::post('/inventario/bajas', [\App\Infrastructure\Http\Controllers\Api\TransformacionController::class, 'registrarBaja']);
    Route::get('/motivos-baja', [\App\Infrastructure\Http\Controllers\Api\MotivoBajaController::class, 'index']);
    Route::get('/motivos-baja/admin', [\App\Infrastructure\Http\Controllers\Api\MotivoBajaController::class, 'indexAdmin']);
    Route::post('/motivos-baja', [\App\Infrastructure\Http\Controllers\Api\MotivoBajaController::class, 'store']);
    Route::put('/motivos-baja/{id}', [\App\Infrastructure\Http\Controllers\Api\MotivoBajaController::class, 'update']);
    Route::delete('/motivos-baja/{id}', [\App\Infrastructure\Http\Controllers\Api\MotivoBajaController::class, 'destroy']);

    // Liquidación Semanal: Registro de Pago
    Route::post('/liquidaciones/pagar', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'registrarPagoLiquidacion']);

    // Compras e Ingreso Multi-Producto - User Story 2
    Route::get('/inventario/compras', [\App\Infrastructure\Http\Controllers\Api\CompraController::class, 'index']);
    Route::post('/inventario/compras', [\App\Infrastructure\Http\Controllers\Api\CompraController::class, 'store']);

    // Auditoría: Turnos Cerrados Pendientes - User Story 5
    Route::get('/auditoria/turnos-pendientes', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'turnosPendientes']);

    // Gestión Integral de Sucursales - User Story 11
    Route::get('/sucursales', [\App\Infrastructure\Http\Controllers\Api\SucursalController::class, 'index']);
    Route::post('/sucursales', [\App\Infrastructure\Http\Controllers\Api\SucursalController::class, 'store']);
    Route::put('/sucursales/{id}', [\App\Infrastructure\Http\Controllers\Api\SucursalController::class, 'update']);
    Route::patch('/sucursales/{id}/toggle-activo', [\App\Infrastructure\Http\Controllers\Api\SucursalController::class, 'toggleActivo']);

    // Alertas de Fuga / Discrepancias entre Turnos y Dispositivos Maestros - User Story 15 & User Story 25
    Route::get('/alertas/discrepancias', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'listarDiscrepancias']);
    Route::post('/alertas/{id}/resolver', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'resolverDiscrepancia']);
    Route::post('/alertas/{id}/aprobar-producto', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'aprobarProducto']);
    Route::post('/alertas/{id}/unificar-producto', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'unificarProducto']);
    Route::post('/dispositivos/registrar-maestro', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'registrarDispositivoMaestro']);
    Route::post('/dispositivos/desvincular', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'desvincularDispositivo']);
    Route::get('/dispositivos/maestros', [\App\Infrastructure\Http\Controllers\Api\AlertaController::class, 'listarDispositivosMaestros']);

    // Gestión de Proveedores Comerciales - User Story 19
    Route::get('/proveedores', [\App\Infrastructure\Http\Controllers\Api\ProveedorController::class, 'index']);
    Route::post('/proveedores', [\App\Infrastructure\Http\Controllers\Api\ProveedorController::class, 'store']);
    Route::get('/proveedores/{id}', [\App\Infrastructure\Http\Controllers\Api\ProveedorController::class, 'show']);
    Route::put('/proveedores/{id}', [\App\Infrastructure\Http\Controllers\Api\ProveedorController::class, 'update']);
    Route::delete('/proveedores/{id}', [\App\Infrastructure\Http\Controllers\Api\ProveedorController::class, 'destroy']);
    Route::patch('/proveedores/{id}/toggle-activo', [\App\Infrastructure\Http\Controllers\Api\ProveedorController::class, 'toggleActivo']);

    // Monitoreo Operativo e Informe de Sucursal en Vivo/Histórico - User Story 20
    Route::get('/auditoria/sucursal/{sucursal_id}/informe-turno', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'informeTurnoSucursal']);

    // Desbloqueo y Aplicación de Reconteo de Inventario - User Story 26
    Route::post('/turnos/{id}/autorizar-reconteo', [TurnoController::class, 'autorizarReconteo']);
    Route::post('/turnos/{id}/cancelar-reconteo', [TurnoController::class, 'cancelarReconteo']);
    Route::post('/turnos/{id}/aplicar-reconteo', [TurnoController::class, 'aplicarReconteo']);

    // Plataforma Web en Tiempo Real (Sync 1 min) y Consola Super Usuario - User Story 27
    Route::get('/dashboard/metricas-tiempo-real', [\App\Infrastructure\Http\Controllers\Api\DashboardController::class, 'metricasTiempoReal']);
    Route::get('/sistema/logs-en-vivo', [\App\Infrastructure\Http\Controllers\Api\DashboardController::class, 'logsEnVivo']);
    Route::post('/turnos/{id}/forzar-resincronizacion', [TurnoController::class, 'forzarResincronizacion']);

    // Auditoría con Gemini Vision de Planillas Físicas vs Vouchers de Depósito - User Story 28
    Route::post('/recaudaciones/procesar-planilla', [\App\Infrastructure\Http\Controllers\Api\RecaudacionController::class, 'procesarPlanilla']);
    Route::post('/recaudaciones/procesar-voucher', [\App\Infrastructure\Http\Controllers\Api\RecaudacionController::class, 'procesarVoucher']);
    Route::get('/recaudaciones/diarias', [\App\Infrastructure\Http\Controllers\Api\RecaudacionController::class, 'listarRecaudacionesDiarias']);

    // Auditoría Híbrida de Caja Chica y Reposiciones desde Ventas - User Story 29
    Route::get('/gastos-caja-chica', [\App\Infrastructure\Http\Controllers\Api\GastoCajaChicaController::class, 'index']);
    Route::post('/gastos-caja-chica', [\App\Infrastructure\Http\Controllers\Api\GastoCajaChicaController::class, 'store']);
    Route::post('/gastos-caja-chica/{id}/aprobar', [\App\Infrastructure\Http\Controllers\Api\GastoCajaChicaController::class, 'aprobar']);
    Route::get('/gastos-caja-chica/pendientes', [\App\Infrastructure\Http\Controllers\Api\GastoCajaChicaController::class, 'pendientes']);
    Route::post('/gastos-caja-chica/cruzar-planilla', [\App\Infrastructure\Http\Controllers\Api\GastoCajaChicaController::class, 'cruzarConPlanilla']);

    // Control Inteligente de Taxis, Rotación de Chicas y Comisiones con IA - User Story 30
    Route::post('/taxis/procesar-mensaje', [\App\Infrastructure\Http\Controllers\Api\TaxiController::class, 'procesarMensaje']);
    Route::get('/taxis/reporte-diario', [\App\Infrastructure\Http\Controllers\Api\TaxiController::class, 'reporteDiario']);
    Route::get('/taxis/tarifas', [\App\Infrastructure\Http\Controllers\Api\TaxiController::class, 'listarTarifas']);

    // Sincronización POS RestoTech y Conciliación Triangulada - User Story 32
    Route::post('/sync/pos-transacciones', [\App\Infrastructure\Http\Controllers\Api\PosSyncController::class, 'ingestarTransacciones'])->middleware('branch.token');
    Route::get('/pos/transacciones-en-vivo', [\App\Infrastructure\Http\Controllers\Api\PosSyncController::class, 'listarTransacciones']);
    Route::get('/pos/estado-casas', [\App\Infrastructure\Http\Controllers\Api\PosSyncController::class, 'estadoCasas']);
    Route::get('/pos/mapeo-productos', [\App\Infrastructure\Http\Controllers\Api\PosMapeoController::class, 'index']);
    Route::post('/pos/mapeo-productos', [\App\Infrastructure\Http\Controllers\Api\PosMapeoController::class, 'guardarMapeo']);
    Route::get('/auditoria/conciliacion-triangulada/{turno_id}', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'conciliacionTriangulada']);
    Route::post('/auditoria/subir-planilla-manual', [\App\Infrastructure\Http\Controllers\Api\AuditoriaController::class, 'subirPlanillaManual']);

    // Ingesta Silenciosa de WhatsApp y Auditoría Autónoma - User Story 33 & 34
    Route::post('/webhook/whatsapp', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'handleWebhook'])->middleware('webhook.secret');
    Route::get('/whatsapp/grupos-auditables', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'gruposAuditables'])->middleware('webhook.secret');
    Route::post('/whatsapp/grupos', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'registrarGrupo']);
    Route::post('/whatsapp/confirmar-sucursal', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'confirmarSucursal']);
    Route::post('/whatsapp/asignar-sucursal-lote', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'asignarSucursalLote']);

    // Panel Web de Gestión y Vinculación de WhatsApp - User Story 36
    Route::post('/whatsapp/bot-status', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'actualizarBotStatus'])->middleware('webhook.secret');
    Route::get('/whatsapp/bot-status', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'obtenerBotStatus']);
    Route::post('/whatsapp/grupos-descubiertos', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'sincronizarGruposDescubiertos'])->middleware('webhook.secret');
    Route::get('/whatsapp/grupos-disponibles', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'listarGruposDisponibles']);
    Route::post('/whatsapp/solicitar-sync-grupos', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'solicitarSyncGrupos']);
    Route::post('/whatsapp/desconectar', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'solicitarDesconexion']);
    Route::get('/whatsapp/mensajes-recientes', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'mensajesRecientes']);

    // CRUD de Asignación de Grupos de WhatsApp a Sucursales - User Story 36
    Route::get('/sucursal-whatsapp-grupos', [\App\Infrastructure\Http\Controllers\Api\SucursalWhatsAppGrupoController::class, 'index']);
    Route::post('/sucursal-whatsapp-grupos', [\App\Infrastructure\Http\Controllers\Api\SucursalWhatsAppGrupoController::class, 'store']);
    Route::put('/sucursal-whatsapp-grupos/{id}', [\App\Infrastructure\Http\Controllers\Api\SucursalWhatsAppGrupoController::class, 'update']);
    Route::delete('/sucursal-whatsapp-grupos/{id}', [\App\Infrastructure\Http\Controllers\Api\SucursalWhatsAppGrupoController::class, 'destroy']);

    // Grupos Compartidos Multi-Sucursal y Auditoría Cruzada de Veracidad Inter-Canales - User Story 37
    Route::get('/whatsapp/auditorias-cruce', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'auditoriasCruce']);
    Route::post('/whatsapp/resolver-discrepancia-cruce', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'resolverDiscrepanciaCruce']);

    // Bot Autónomo 24/7 y Despacho de Informes a "Control de Recaudo" - User Story 38
    Route::post('/whatsapp/enviar-mensaje', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'enviarMensaje']);
    Route::post('/whatsapp/despachar-informe-cierre', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'despacharInformeCierre']);
    Route::post('/whatsapp/auditar-hoy', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'auditarHoy']);
    Route::post('/whatsapp/cargar-zip', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'cargarZip']);
    Route::post('/whatsapp/reconectar', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'reconectar']);
    Route::get('/whatsapp/config-control-recaudo', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'configControlRecaudo']);
    Route::get('/whatsapp/bot-logs', [\App\Infrastructure\Http\Controllers\Api\WhatsAppWebhookController::class, 'obtenerBotLogs']);
});




