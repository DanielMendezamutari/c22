<?php

namespace Tests\Feature;

use App\Infrastructure\Persistence\Eloquent\Models\MotivoBaja;
use App\Infrastructure\Persistence\Eloquent\Models\Producto;
use App\Infrastructure\Persistence\Eloquent\Models\Proveedor;
use App\Infrastructure\Persistence\Eloquent\Models\RecetaTransformacion;
use App\Infrastructure\Persistence\Eloquent\Models\Sucursal;
use App\Infrastructure\Persistence\Eloquent\Models\Usuario;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Tests\TestCase;

/**
 * CONTRATO CONGELADO de la app Flutter de los garzones (frontend/puntofrio_app).
 *
 * Cada aserción corresponde a un campo que la app lee, muchas veces con cast estricto
 * (`as int`, `as String`, `as num?`): si el backend cambia un tipo o renombra una clave, la app
 * se cae en el teléfono del garzón. Reglas:
 *  - En estos endpoints solo se AGREGAN campos; nunca se quitan, renombran ni cambian de tipo.
 *  - Si este test falla, el cambio en el backend está mal, no el test.
 *  - Cambiar el contrato exige primero una versión de la app que tolere ambos formatos y que
 *    `php artisan api:clientes` muestre que ya no quedan versiones viejas en uso.
 *
 * `aplicar-reconteo` lo cubre AplicarReconteoTest.
 */
class ContratoAppGarzonTest extends TestCase
{
    use RefreshDatabase;

    private Sucursal $casaA;
    private Sucursal $casaB;
    private Usuario $barman;
    private Producto $insumo;
    private Producto $terminado;
    private Producto $licor;
    private RecetaTransformacion $receta;
    private Proveedor $proveedor;

    protected function setUp(): void
    {
        parent::setUp();

        $this->casaA = Sucursal::create(['nombre' => 'Casa A', 'codigo' => 'CA', 'direccion' => 'Calle 1', 'activo' => true]);
        $this->casaB = Sucursal::create(['nombre' => 'Casa B', 'codigo' => 'CB', 'direccion' => 'Calle 2', 'activo' => true]);

        $this->barman = Usuario::create([
            'nombre' => 'Garzón', 'apellido' => 'Prueba', 'pin_hash' => Hash::make('1234'), 'rol' => 'barman',
            'sucursal_actual_id' => $this->casaA->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);

        $this->insumo = Producto::create(['nombre' => 'Lata', 'codigo_barra' => 'LAT', 'tipo' => 'insumo', 'unidad_medida' => 'unidad', 'activo' => true]);
        $this->terminado = Producto::create(['nombre' => 'Botella', 'codigo_barra' => 'BOT', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);
        $this->licor = Producto::create(['nombre' => 'Licor 750', 'codigo_barra' => 'LIC', 'tipo' => 'ambos', 'unidad_medida' => 'fraccion_cuartos', 'activo' => true]);

        $this->receta = RecetaTransformacion::create([
            'nombre' => 'Lata a Botella', 'insumo_origen_id' => $this->insumo->id, 'producto_destino_id' => $this->terminado->id,
            'tarifa_comision_unidad' => 1.00, 'ratio_referencia_esperado' => 1.000, 'umbral_desviacion_alerta' => 15.00, 'activo' => true,
        ]);

        $this->proveedor = Proveedor::create(['nombre' => 'Proveedor Uno', 'contacto_nombre' => 'X', 'telefono' => '1', 'nit_o_ci' => '1', 'direccion' => 'x', 'activo' => true]);
        MotivoBaja::create(['descripcion' => 'Rotura en barra', 'activo' => true]);
    }

    public function test_flujo_completo_del_garzon_respeta_el_contrato_de_la_app(): void
    {
        // --- Login (login_screen.dart, auth_provider.dart) ---
        $sucursales = $this->getJson('/api/v1/auth/sucursales')->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsList($sucursales);
        $this->assertIsInt($sucursales[0]['id']);
        $this->assertArrayHasKey('nombre', $sucursales[0]);
        $this->assertArrayHasKey('codigo', $sucursales[0]);

        $this->getJson('/api/v1/auth/sucursales-usuarios')->assertOk();

        $login = $this->postJson('/api/v1/auth/login-pin', ['pin' => '1234', 'sucursal_id' => $this->casaA->id])
            ->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsString($login['token'], 'data.token');
        $this->assertIsInt($login['usuario']['id'], 'data.usuario.id');
        $this->assertIsString($login['usuario']['rol'], 'data.usuario.rol');
        $this->assertSame('barman', $login['usuario']['rol']);
        $this->assertArrayHasKey('nombre', $login['usuario']);
        $this->assertArrayHasKey('apellido', $login['usuario']);
        $this->assertArrayHasKey('sucursal', $login);
        $this->assertArrayHasKey('turno_activo', $login);
        if ($login['sucursal'] !== null) {
            $this->assertIsInt($login['sucursal']['id'], 'data.sucursal.id');
            $this->assertNullableString($login['sucursal']['nombre'] ?? null, 'data.sucursal.nombre');
        }
        $h = ['Authorization' => 'Bearer '.$login['token']];

        // --- Conteo de apertura (corte_inventario_screen.dart) ---
        $sinTurno = $this->withHeaders($h)->getJson("/api/v1/turnos/activo?barman_id={$this->barman->id}&sucursal_id={$this->casaA->id}")
            ->assertOk()->assertJsonPath('success', true);
        $this->assertNull($sinTurno->json('data'), 'sin turno abierto, data debe ser null (no error)');

        $productosCorte = $this->withHeaders($h)->getJson('/api/v1/productos/corte')->assertOk()->json('data');
        $this->assertIsList($productosCorte);
        foreach ($productosCorte as $p) {
            $this->assertIsInt($p['id'], 'productos/corte[].id');
            $this->assertArrayHasKey('nombre', $p);
            $this->assertTrue(array_key_exists('tipo_producto', $p) || array_key_exists('tipo', $p), 'productos/corte[].tipo_producto|tipo');
            $this->assertArrayHasKey('unidad_medida', $p);
        }
        $licor = collect($productosCorte)->firstWhere('id', $this->licor->id);
        $this->assertSame('fraccion_cuartos', $licor['unidad_medida'], 'la app reconoce el licor por unidad_medida');

        $abrir = $this->withHeaders($h)->postJson('/api/v1/turnos/abrir', [
            'sucursal_id' => $this->casaA->id, 'barman_id' => $this->barman->id, 'tipo_turno' => 'noche', 'es_suplencia' => false,
            'corte_inicial' => [
                $this->itemCorte($this->insumo->id, 24),
                $this->itemCorte($this->terminado->id, 10),
                $this->itemCorte($this->licor->id, 2.5, true),
            ],
        ])->assertStatus(201); // la app SOLO acepta 201
        $this->assertIsArray($abrir->json('data'));
        $turnoId = $abrir->json('data.turno_id') ?? $abrir->json('data.id');
        $this->assertIsInt($turnoId, 'data.turno_id|data.id');
        $this->assertNullableBool($abrir->json('tiene_discrepancias'), 'tiene_discrepancias (nivel raíz)');
        $this->assertTrue($abrir->json('discrepancias') === null || is_array($abrir->json('discrepancias')), 'discrepancias (nivel raíz)');

        // --- Dashboard (dashboard_barman_screen.dart) ---
        $activo = $this->withHeaders($h)->getJson("/api/v1/turnos/activo?barman_id={$this->barman->id}&sucursal_id={$this->casaA->id}")
            ->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsInt($activo['id'], 'turnos/activo data.id');
        $this->assertSame($turnoId, $activo['id']);
        $this->assertTrue(in_array($activo['permite_reconteo'] ?? null, [true, false, 0, 1, null], true), 'permite_reconteo bool|0|1');

        $corte = $this->withHeaders($h)->getJson("/api/v1/turnos/{$turnoId}/corte-inicial")->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsInt($corte['turno_id'], 'corte-inicial data.turno_id');
        $this->assertIsString($corte['sucursal'], 'corte-inicial data.sucursal');
        $this->assertIsString($corte['barman'], 'corte-inicial data.barman');
        $this->assertIsString($corte['tipo_turno'], 'corte-inicial data.tipo_turno');
        $this->assertIsList($corte['items']);
        $this->assertNotEmpty($corte['items']);
        foreach ($corte['items'] as $i => $item) {
            $this->assertIsInt($item['producto_id'], "items[$i].producto_id");
            $this->assertTrue(isset($item['nombre']) || isset($item['producto_nombre']), "items[$i].nombre|producto_nombre");
            foreach (['cantidad_inicial', 'cantidad_final', 'cantidad', 'ingresos', 'rellenos', 'bajas', 'total_disponible'] as $campo) {
                $this->assertNullableNumber($item[$campo] ?? null, "items[$i].$campo debe ser número JSON o null (no string)");
            }
            $this->assertTrue(is_int($item['total_disponible'] ?? null) || is_float($item['total_disponible'] ?? null) || is_int($item['cantidad'] ?? null) || is_float($item['cantidad'] ?? null),
                "items[$i]: transformacion_screen exige total_disponible o cantidad no nulos");
        }

        // --- Bajas (bajas_roturas_screen.dart) ---
        $motivos = $this->withHeaders($h)->getJson('/api/v1/motivos-baja')->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsList($motivos);
        $this->assertIsString($motivos[0]['descripcion']);

        $productos = $this->withHeaders($h)->getJson('/api/v1/productos')->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsList($productos);
        foreach ($productos as $p) {
            $this->assertIsInt($p['id'], 'productos[].id');
            $this->assertIsString($p['nombre'], 'productos[].nombre (enviar_traspaso castea as String)');
            $this->assertArrayHasKey('unidad_medida', $p);
            $this->assertTrue(array_key_exists('tipo_producto', $p) || array_key_exists('tipo', $p), 'productos[].tipo_producto|tipo');
        }

        $this->withHeaders($h)->postJson('/api/v1/inventario/bajas', [
            'uuid_local' => 'baja-'.now()->valueOf().'-'.$this->barman->id, 'producto_id' => $this->terminado->id, 'cantidad' => 1.0,
            'motivo' => 'Rotura en barra', 'observaciones' => '', 'tipo_baja' => 'rotura',
            'sucursal_id' => $this->casaA->id, 'turno_id' => $turnoId, 'usuario_id' => $this->barman->id,
        ])->assertSuccessful()->assertJsonPath('success', true);

        // --- Rellenos (transformacion_screen.dart + cola offline) ---
        $recetas = $this->withHeaders($h)->getJson('/api/v1/recetas/transformacion')->assertOk()->assertJsonPath('success', true)->json('data');
        $receta = collect($recetas)->firstWhere('id', $this->receta->id);
        $this->assertIsInt($receta['id']);
        $this->assertTrue(in_array($receta['activo'], [true, 1], true), 'recetas[].activo true|1');
        $this->assertTrue(is_int($receta['insumo_origen_id']) || $receta['insumo_origen_id'] === null, 'recetas[].insumo_origen_id int|null');
        $this->assertArrayHasKey('insumo_secundario_id', $receta);
        $this->assertTrue(array_key_exists('tarifa_comision_unidad', $receta) || array_key_exists('tarifa_comision', $receta));

        $relleno = [
            'uuid_local' => (string) Str::uuid(), 'turno_id' => $turnoId, 'receta_id' => $this->receta->id,
            'cantidad_insumo' => 6.0, 'cantidad_producida' => 6, 'cantidad_roturas' => 0, 'observaciones' => null,
            'insumo_origen_id' => $this->insumo->id,
        ];
        $this->withHeaders($h)->postJson('/api/v1/transformaciones/relleno', $relleno)->assertStatus(201); // la app SOLO acepta 201

        // --- Traspasos (enviar_traspaso_screen.dart, recibir_traspaso_screen.dart) ---
        $destinos = $this->withHeaders($h)->getJson('/api/v1/sucursales?activo=1')->assertOk()->assertJsonPath('success', true)->json('data');
        foreach ($destinos as $s) {
            $this->assertIsInt($s['id'], 'sucursales[].id');
            $this->assertIsString($s['nombre'], 'sucursales[].nombre');
        }

        $stock = $this->withHeaders($h)->getJson("/api/v1/traspasos/stock-disponible?sucursal_id={$this->casaA->id}")
            ->assertOk()->assertJsonPath('success', true)->json('data');
        foreach ($stock as $s) {
            $this->assertIsInt($s['producto_id'], 'stock-disponible[].producto_id');
            $this->assertNullableNumber($s['stock_disponible'] ?? null, 'stock-disponible[].stock_disponible');
        }

        $envio = $this->withHeaders($h)->postJson('/api/v1/traspasos/enviar', [
            'sucursal_origen_id' => $this->casaA->id, 'sucursal_destino_id' => $this->casaB->id,
            'items' => [['producto_id' => $this->terminado->id, 'cantidad' => 2.0]], 'observaciones' => '',
        ])->assertSuccessful();
        $this->assertTrue($envio->status() === 201 || $envio->json('success') === true);

        $this->abrirTurnoEnCasaB();
        $pendientes = $this->withHeaders($h)->getJson("/api/v1/traspasos/pendientes?sucursal_destino_id={$this->casaB->id}")
            ->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsList($pendientes, 'traspasos/pendientes data debe ser lista no nula');
        $this->assertCount(1, $pendientes);
        $traspaso = $pendientes[0];
        $this->assertArrayHasKey('id', $traspaso);
        $this->assertArrayHasKey('sucursal_origen', $traspaso);
        // `cantidad_despachada` raíz solo se castea (as num?) en traspasos de un ítem sin `detalles`;
        // la app siempre envía con items[], así que lee los detalles (double.tryParse tolera strings).
        $detalles = $traspaso['detalles'] ?? [];
        $this->assertNotEmpty($detalles, 'envío multi-ítem debe traer detalles');
        $this->assertArrayHasKey('id', $detalles[0]);
        $this->assertIsNumeric($detalles[0]['cantidad_despachada'], 'detalles[].cantidad_despachada');
        $this->assertNullableString($detalles[0]['producto']['nombre'] ?? null, 'detalles[].producto.nombre');

        $this->withHeaders($h)->postJson("/api/v1/traspasos/{$traspaso['id']}/recibir", [
            'items' => [['detalle_id' => $detalles[0]['id'], 'cantidad_recibida_conforme' => 2.0, 'cantidad_merma_transito' => 0.0]],
            'observaciones' => '',
        ])->assertSuccessful();

        // --- Ingreso de mercadería (ingreso_mercaderia_screen.dart) ---
        $proveedores = $this->withHeaders($h)->getJson('/api/v1/proveedores?activo=1')->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsInt($proveedores[0]['id'], 'proveedores[].id');
        $this->assertIsString($proveedores[0]['nombre'], 'proveedores[].nombre');

        $foto = 'data:image/jpeg;base64,'.base64_encode('foto');
        $this->withHeaders($h)->postJson('/api/v1/inventario/compras', [
            'sucursal_id' => $this->casaA->id, 'proveedor_id' => $this->proveedor->id, 'proveedor' => $this->proveedor->nombre,
            'numero_nota_factura' => 'F-1', 'numero_factura_nota' => 'F-1', 'observaciones' => '',
            'foto_comprobante' => $foto, 'foto_factura' => $foto,
            'items' => [['producto_id' => $this->insumo->id, 'cantidad' => 12.0, 'costo_unitario' => 0.0]],
        ])->assertSuccessful()->assertJsonPath('success', true);

        // --- Cierre (corte_inventario_screen.dart) ---
        $this->withHeaders($h)->postJson("/api/v1/turnos/{$turnoId}/cerrar", [
            'es_suplencia' => false,
            'corte_final' => [
                $this->itemCorte($this->insumo->id, 30),
                $this->itemCorte($this->terminado->id, 12),
                $this->itemCorte($this->licor->id, 1.75, true),
            ],
        ])->assertStatus(200); // la app SOLO acepta 200

        $historial = $this->withHeaders($h)->getJson("/api/v1/turnos/historial-cortes?sucursal_id={$this->casaA->id}")
            ->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertIsList($historial);
        $this->assertIsInt($historial[0]['id'], 'historial-cortes[].id');
        $this->assertArrayHasKey('tipo_turno', $historial[0]);
        $this->assertArrayHasKey('barman_nombre', $historial[0]);
        $this->assertArrayHasKey('fecha_cierre', $historial[0]);
    }

    /**
     * Pantallas de cobro de comisión y jornal, alcanzables desde el dashboard del garzón.
     * El cobro se hace con el turno ABIERTO y lo deja en estado `cobrado`.
     */
    public function test_cobro_de_comision_y_jornal_respetan_el_contrato_de_la_app(): void
    {
        $h = ['Authorization' => 'Bearer '.$this->barman->createToken('pin-auth-token')->plainTextToken];
        $foto = 'data:image/jpeg;base64,'.base64_encode('foto');
        $turnoId = $this->withHeaders($h)->postJson('/api/v1/turnos/abrir', [
            'sucursal_id' => $this->casaA->id, 'barman_id' => $this->barman->id, 'tipo_turno' => 'dia', 'es_suplencia' => false,
            'corte_inicial' => [$this->itemCorte($this->insumo->id, 24), $this->itemCorte($this->terminado->id, 0)],
        ])->assertStatus(201)->json('data.turno_id');
        $this->withHeaders($h)->postJson('/api/v1/transformaciones/relleno', [
            'uuid_local' => (string) Str::uuid(), 'turno_id' => $turnoId, 'receta_id' => $this->receta->id,
            'cantidad_insumo' => 6.0, 'cantidad_producida' => 6, 'cantidad_roturas' => 1, 'insumo_origen_id' => $this->insumo->id,
        ])->assertStatus(201);

        // --- Cobro de comisión (resumen_cajera_screen.dart, cobro_provider.dart) ---
        $resumen = $this->withHeaders($h)->getJson("/api/v1/turnos/{$turnoId}/resumen-cajera")->assertOk()->assertJsonPath('success', true)->json('data');
        $this->assertTrue(is_int($resumen['turno_id'] ?? null) || ($resumen['turno_id'] ?? null) === null, 'resumen.turno_id int?');
        $this->assertNullableString($resumen['barman_nombre'] ?? null, 'resumen.barman_nombre');
        $this->assertNullableString($resumen['sucursal'] ?? null, 'resumen.sucursal');
        $this->assertTrue(is_int($resumen['total_unidades_netas'] ?? null) || ($resumen['total_unidades_netas'] ?? null) === null, 'resumen.total_unidades_netas int (20.0 rompe la app)');
        foreach (['comision_bruta_bs', 'deuda_descontada_bs', 'monto_neto_a_pagar_bs'] as $campo) {
            $this->assertNullableNumber($resumen[$campo] ?? null, "resumen.$campo");
        }
        $this->assertNullableBool($resumen['ya_cobrado'] ?? null, 'resumen.ya_cobrado bool (0/1 rompe la app)');
        $this->assertNullableString($resumen['codigo_recibo'] ?? null, 'resumen.codigo_recibo');

        $cobro = $this->withHeaders($h)->postJson("/api/v1/turnos/{$turnoId}/cobro-recibido", ['foto_comprobante' => $foto])
            ->assertOk()->assertJsonPath('success', true);
        $this->assertNullableString($cobro->json('data.codigo_recibo'), 'cobro-recibido data.codigo_recibo');

        // --- Liquidación de jornal (liquidacion_jornal_garzon_screen.dart) ---
        $this->withHeaders($h)->postJson("/api/v1/turnos/{$turnoId}/liquidar-garzon", [
            'usuario_id' => $this->barman->id, 'jornal_base_bs' => 120.0, 'faltante_botellas_unidades' => 0.0,
            'descuento_faltante_bs' => 0.0, 'costo_unitario_bs' => 15.0, 'total_neto_pagado_bs' => 120.0, 'foto_comprobante_url' => null,
        ])->assertOk()->assertJsonPath('success', true);
    }

    /**
     * La cola offline (sync_coordinator.dart) reenvía el mismo relleno hasta 5 veces: un duplicado
     * debe responder 200/201 sin volver a mover stock ni a sumar comisión.
     */
    public function test_relleno_repetido_por_la_cola_offline_es_idempotente(): void
    {
        $h = ['Authorization' => 'Bearer '.$this->barman->createToken('pin-auth-token')->plainTextToken];
        $turnoId = $this->withHeaders($h)->postJson('/api/v1/turnos/abrir', [
            'sucursal_id' => $this->casaA->id, 'barman_id' => $this->barman->id, 'tipo_turno' => 'dia', 'es_suplencia' => false,
            'corte_inicial' => [$this->itemCorte($this->insumo->id, 24), $this->itemCorte($this->terminado->id, 0)],
        ])->assertStatus(201)->json('data.turno_id');

        $relleno = [
            'uuid_local' => (string) Str::uuid(), 'turno_id' => $turnoId, 'receta_id' => $this->receta->id,
            'cantidad_insumo' => 6.0, 'cantidad_producida' => 6, 'cantidad_roturas' => 0, 'insumo_origen_id' => $this->insumo->id,
        ];

        $this->withHeaders($h)->postJson('/api/v1/transformaciones/relleno', $relleno)->assertStatus(201);
        $movimientos = \DB::table('movimientos_inventario')->count();
        $repetido = $this->withHeaders($h)->postJson('/api/v1/transformaciones/relleno', $relleno);

        $this->assertContains($repetido->status(), [200, 201], 'la cola offline solo da por sincronizado un 200/201');
        $this->assertSame($movimientos, \DB::table('movimientos_inventario')->count(), 'el duplicado no debe volver a mover stock');
    }

    /**
     * La app manda el token del garzón: traspasos y compras deben quedar a su nombre, no al
     * usuario #1 (antes `$request->user()` usaba el guard web y caía siempre al id 1).
     */
    public function test_traspasos_y_compras_quedan_a_nombre_del_garzon_que_los_hace(): void
    {
        // Un usuario previo ocupa el id 1 para que el fallback antiguo no coincida con el garzón.
        $otro = Usuario::create([
            'nombre' => 'Otro', 'apellido' => 'Usuario', 'pin_hash' => Hash::make('5555'), 'rol' => 'barman',
            'sucursal_actual_id' => $this->casaB->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
        $garzon = $this->barman->id === 1 ? $otro : $this->barman;
        $h = ['Authorization' => 'Bearer '.$garzon->createToken('pin-auth-token')->plainTextToken];

        $this->withHeaders($h)->postJson('/api/v1/turnos/abrir', [
            'sucursal_id' => $this->casaA->id, 'barman_id' => $garzon->id, 'tipo_turno' => 'dia', 'es_suplencia' => false,
            'corte_inicial' => [$this->itemCorte($this->terminado->id, 10)],
        ])->assertStatus(201);

        $this->withHeaders($h)->postJson('/api/v1/traspasos/enviar', [
            'sucursal_origen_id' => $this->casaA->id, 'sucursal_destino_id' => $this->casaB->id,
            'items' => [['producto_id' => $this->terminado->id, 'cantidad' => 2.0]], 'observaciones' => '',
        ])->assertSuccessful();
        $this->abrirTurnoEnCasaB();
        $traspasoId = \DB::table('traspasos')->value('id');
        $detalleId = \DB::table('traspasos_detalles')->value('id');
        $this->withHeaders($h)->postJson("/api/v1/traspasos/{$traspasoId}/recibir", [
            'items' => [['detalle_id' => $detalleId, 'cantidad_recibida_conforme' => 2.0, 'cantidad_merma_transito' => 0.0]],
            'observaciones' => '',
        ])->assertSuccessful();

        $this->withHeaders($h)->postJson('/api/v1/inventario/compras', [
            'sucursal_id' => $this->casaA->id, 'proveedor_id' => $this->proveedor->id, 'proveedor' => $this->proveedor->nombre,
            'numero_nota_factura' => 'F-2', 'observaciones' => '', 'foto_comprobante' => 'data:image/jpeg;base64,'.base64_encode('foto'),
            'items' => [['producto_id' => $this->insumo->id, 'cantidad' => 1.0, 'costo_unitario' => 0.0]],
        ])->assertSuccessful();

        $traspaso = \DB::table('traspasos')->find($traspasoId);
        $this->assertSame($garzon->id, (int) $traspaso->usuario_emisor_id, 'emisor del traspaso');
        $this->assertSame($garzon->id, (int) $traspaso->usuario_receptor_id, 'receptor del traspaso');
        $this->assertSame($garzon->id, (int) \DB::table('compras')->value('usuario_id'), 'usuario de la compra');
    }

    /**
     * DEUDA (Fase 1): sin turno abierto en la casa destino, recibir/enviar un traspaso carga el
     * movimiento al turno #1 (`RecibirTraspasoUseCase`, `EnviarTraspasoUseCase`). En producción el
     * turno #1 existe, así que el stock queda imputado a un turno ajeno sin error visible.
     */
    public function test_recibir_sin_turno_abierto_en_destino_no_imputa_al_turno_1(): void
    {
        $this->markTestIncomplete('Fase 1: definir a qué turno se imputa una recepción sin turno abierto (hoy cae al turno #1).');
    }

    private function abrirTurnoEnCasaB(): void
    {
        $barmanB = Usuario::create([
            'nombre' => 'Garzón', 'apellido' => 'Casa B', 'pin_hash' => Hash::make('4321'), 'rol' => 'barman',
            'sucursal_actual_id' => $this->casaB->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
        $this->withHeaders(['Authorization' => 'Bearer '.$barmanB->createToken('pin-auth-token')->plainTextToken])
            ->postJson('/api/v1/turnos/abrir', [
                'sucursal_id' => $this->casaB->id, 'barman_id' => $barmanB->id, 'tipo_turno' => 'noche', 'es_suplencia' => false,
                'corte_inicial' => [$this->itemCorte($this->terminado->id, 0)],
            ])->assertStatus(201);
    }

    private function itemCorte(int $productoId, float $cantidad, bool $esLicor = false): array
    {
        return ['producto_id' => $productoId, 'cantidad' => $cantidad, 'es_provisional' => false, 'nombre_provisional' => null, 'es_licor' => $esLicor];
    }

    private function assertNullableNumber(mixed $valor, string $campo): void
    {
        $this->assertTrue($valor === null || is_int($valor) || is_float($valor), "$campo: se recibió ".var_export($valor, true));
    }

    private function assertNullableString(mixed $valor, string $campo): void
    {
        $this->assertTrue($valor === null || is_string($valor), "$campo: se recibió ".var_export($valor, true));
    }

    private function assertNullableBool(mixed $valor, string $campo): void
    {
        $this->assertTrue($valor === null || is_bool($valor), "$campo: se recibió ".var_export($valor, true));
    }
}
