<?php

namespace Tests\Feature;

use App\Infrastructure\Persistence\Eloquent\Models\AlertaDiscrepancia;
use App\Infrastructure\Persistence\Eloquent\Models\AuditoriaReconteo;
use App\Infrastructure\Persistence\Eloquent\Models\CorteInventario;
use App\Infrastructure\Persistence\Eloquent\Models\Producto;
use App\Infrastructure\Persistence\Eloquent\Models\Sucursal;
use App\Infrastructure\Persistence\Eloquent\Models\Turno;
use App\Infrastructure\Persistence\Eloquent\Models\Usuario;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

/**
 * Spec 011 · El barman corrige su conteo inicial mientras su turno está abierto.
 *
 * POST /turnos/{id}/autocorreccion-inicial {corte_corregido: [{producto_id, cantidad}], motivo}
 * - Solo el barman del turno, solo con el turno abierto (cerrado → 409 con mensaje claro).
 * - Motivo obligatorio. Sin límite de veces; cada corrección con cambios queda en auditorias_reconteo
 *   con origen 'barman' y admin_id null.
 * - Las alertas de apertura (vs. cierre del turno anterior) se actualizan, no se borran, y quedan marcadas.
 * - No consume un permiso del admin pendiente.
 *
 * Reporte para el admin:
 * - GET /turnos/{id}/correcciones (solo admin): barman y admin en una sola lista.
 * - historial-cortes trae correcciones_barman por turno.
 * - GET /turnos/correcciones-hoy (solo admin): cuántas autocorrecciones hubo hoy.
 */
class AutocorreccionBarmanTest extends TestCase
{
    use RefreshDatabase;

    private Sucursal $casa;
    private Usuario $admin;
    private Usuario $barman;
    private Usuario $otroBarman;
    private Producto $ron;
    private Producto $vodka;
    private Producto $gin;
    private Turno $anterior;
    private Turno $turno;

    protected function setUp(): void
    {
        parent::setUp();

        $this->casa = Sucursal::create(['nombre' => 'Casa Uno', 'codigo' => 'C1', 'direccion' => 'x', 'activo' => true]);
        $this->admin = $this->crearUsuario('Admin', 'admin');
        $this->barman = $this->crearUsuario('Jhon', 'barman');
        $this->otroBarman = $this->crearUsuario('Otro', 'barman');

        $this->ron = Producto::create(['nombre' => 'Ron', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);
        $this->vodka = Producto::create(['nombre' => 'Vodka', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);
        $this->gin = Producto::create(['nombre' => 'Gin', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);

        // Turno anterior cerrado: dejó Ron 5, Vodka 2, Gin 4.
        $this->anterior = $this->crearTurno($this->otroBarman, 'cerrado', now()->subHours(14), now()->subHours(2));
        $this->corte($this->anterior, $this->ron, 'final', 5);
        $this->corte($this->anterior, $this->vodka, 'final', 2);
        $this->corte($this->anterior, $this->gin, 'final', 4);

        // Turno abierto de Jhon: contó Ron 3 (mal), Vodka 2, Gin 4.
        $this->turno = $this->crearTurno($this->barman, 'abierto', now()->subHour(), null);
        $this->corte($this->turno, $this->ron, 'inicial', 3);
        $this->corte($this->turno, $this->vodka, 'inicial', 2);
        $this->corte($this->turno, $this->gin, 'inicial', 4);

        // Alerta que creó la apertura: faltan 2 de Ron.
        AlertaDiscrepancia::create([
            'sucursal_id' => $this->casa->id, 'turno_saliente_id' => $this->anterior->id, 'turno_entrante_id' => $this->turno->id,
            'producto_id' => $this->ron->id, 'stock_esperado' => 5, 'stock_declarado' => 3, 'diferencia' => -2,
            'resuelto' => false, 'observaciones' => 'Discrepancia en apertura: Cierre previo 5, Apertura entrante 3', 'fecha_alerta' => now(),
        ]);
    }

    // ── Quién y cuándo ──

    public function test_sin_sesion_401(): void
    {
        $this->postJson($this->url(), $this->cuerpo())->assertStatus(401);
    }

    public function test_otro_barman_o_el_admin_no_pueden_403(): void
    {
        $this->como($this->otroBarman)->postJson($this->url(), $this->cuerpo())->assertStatus(403);
        $this->como($this->admin)->postJson($this->url(), $this->cuerpo())->assertStatus(403);
        $this->assertEquals(3, $this->cantidadInicial($this->ron));
    }

    public function test_con_el_turno_cerrado_ya_no_puede_409(): void
    {
        $this->turno->update(['estado' => 'cerrado', 'fecha_cierre' => now()]);

        $res = $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertStatus(409);

        $this->assertStringContainsString('administrador', $res->json('error'));
        $this->assertEquals(3, $this->cantidadInicial($this->ron));
    }

    public function test_turno_inexistente_404(): void
    {
        $this->como($this->barman)->postJson('/api/v1/turnos/99999/autocorreccion-inicial', $this->cuerpo())->assertStatus(404);
    }

    public function test_motivo_obligatorio_422(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo(['motivo' => '']))->assertStatus(422);
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo(['corte_corregido' => []]))->assertStatus(422);
        $this->assertEquals(3, $this->cantidadInicial($this->ron));
    }

    // ── Qué hace ──

    public function test_corrige_el_inicial_y_deja_registro_de_origen_barman(): void
    {
        $res = $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();

        $this->assertEquals(5, $this->cantidadInicial($this->ron));
        $this->assertEquals(2, $this->cantidadInicial($this->vodka));
        $this->assertCount(1, $res->json('data.cambios_realizados'));

        $aud = AuditoriaReconteo::where('turno_id', $this->turno->id)->sole();
        $this->assertSame('barman', $aud->origen);
        $this->assertNull($aud->admin_id);
        $this->assertSame($this->barman->id, (int) $aud->usuario_id);
        $this->assertSame('apertura', $aud->tipo_corte);
        $this->assertSame('Error al digitar', $aud->motivo);
        $this->assertEquals(3, $aud->detalles_json[0]['valor_anterior']);
        $this->assertEquals(5, $aud->detalles_json[0]['valor_nuevo']);
        $this->assertSame('Ron', $aud->detalles_json[0]['nombre_producto']);
    }

    public function test_puede_corregir_varias_veces_y_cada_una_queda_registrada(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo([
            'corte_corregido' => [['producto_id' => $this->gin->id, 'cantidad' => 3.5]], 'motivo' => 'Producto olvidado',
        ]))->assertOk();

        $this->assertSame(2, AuditoriaReconteo::where('turno_id', $this->turno->id)->where('origen', 'barman')->count());
        $this->assertEquals(3.5, $this->cantidadInicial($this->gin));
    }

    public function test_sin_cambios_no_deja_registro(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo([
            'corte_corregido' => [['producto_id' => $this->vodka->id, 'cantidad' => 2]],
        ]))->assertOk()->assertJsonPath('data.cambios_realizados', []);

        $this->assertSame(0, AuditoriaReconteo::count());
    }

    public function test_no_consume_un_permiso_del_admin_pendiente(): void
    {
        $this->turno->update(['permite_reconteo' => true, 'reconteo_tipo' => 'apertura', 'reconteo_autorizado_por_id' => $this->admin->id, 'reconteo_motivo' => 'x']);

        $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();

        $this->assertTrue((bool) $this->turno->fresh()->permite_reconteo);
    }

    // ── Alertas de apertura ──

    public function test_la_alerta_se_actualiza_y_queda_marcada_no_se_borra(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo([
            'corte_corregido' => [['producto_id' => $this->ron->id, 'cantidad' => 4]],
        ]))->assertOk();

        $alerta = AlertaDiscrepancia::where('turno_entrante_id', $this->turno->id)->where('producto_id', $this->ron->id)->sole();
        $this->assertEquals(4, $alerta->stock_declarado);
        $this->assertEquals(-1, $alerta->diferencia);
        $this->assertFalse((bool) $alerta->resuelto);
        $this->assertStringContainsString('Corregida por el barman: decía 3, ahora 4', $alerta->observaciones);
    }

    public function test_si_ya_coincide_con_el_cierre_anterior_la_alerta_queda_resuelta(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();

        $alerta = AlertaDiscrepancia::where('turno_entrante_id', $this->turno->id)->where('producto_id', $this->ron->id)->sole();
        $this->assertEquals(0, $alerta->diferencia);
        $this->assertTrue((bool) $alerta->resuelto);
        $this->assertStringContainsString('Corregida por el barman: decía 3, ahora 5', $alerta->observaciones);
    }

    public function test_si_la_correccion_crea_una_diferencia_nueva_nace_la_alerta(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo([
            'corte_corregido' => [['producto_id' => $this->vodka->id, 'cantidad' => 1]],
        ]))->assertOk();

        $alerta = AlertaDiscrepancia::where('turno_entrante_id', $this->turno->id)->where('producto_id', $this->vodka->id)->sole();
        $this->assertSame($this->anterior->id, (int) $alerta->turno_saliente_id);
        $this->assertEquals(2, $alerta->stock_esperado);
        $this->assertEquals(1, $alerta->stock_declarado);
        $this->assertEquals(-1, $alerta->diferencia);
        $this->assertStringContainsString('Corregida por el barman: decía 2, ahora 1', $alerta->observaciones);
    }

    // ── Reporte para el admin ──

    public function test_el_admin_ve_las_correcciones_del_turno_de_barman_y_admin(): void
    {
        AuditoriaReconteo::create([
            'turno_id' => $this->turno->id, 'usuario_id' => $this->barman->id, 'admin_id' => $this->admin->id,
            'tipo_corte' => 'apertura', 'motivo' => 'Contó otra caja', 'detalles_json' => [],
        ]);
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();

        $this->como($this->barman)->getJson("/api/v1/turnos/{$this->turno->id}/correcciones")->assertStatus(403);
        $data = $this->como($this->admin)->getJson("/api/v1/turnos/{$this->turno->id}/correcciones")->assertOk()->json('data');

        $this->assertCount(2, $data);
        $barman = collect($data)->firstWhere('origen', 'barman');
        $admin = collect($data)->firstWhere('origen', 'admin');
        $this->assertSame('Jhon Prueba', $barman['usuario_nombre']);
        $this->assertNull($barman['admin_nombre']);
        $this->assertSame('Error al digitar', $barman['motivo']);
        $this->assertSame('apertura', $barman['tipo_corte']);
        $this->assertNotEmpty($barman['fecha']);
        $this->assertSame('Ron', $barman['cambios'][0]['nombre_producto']);
        $this->assertEquals(3, $barman['cambios'][0]['valor_anterior']);
        $this->assertEquals(5, $barman['cambios'][0]['valor_nuevo']);
        $this->assertSame('Admin Prueba', $admin['admin_nombre']);
    }

    public function test_historial_cortes_trae_cuantas_veces_corrigio_el_barman(): void
    {
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();
        $this->como($this->barman)->postJson($this->url(), $this->cuerpo(['corte_corregido' => [['producto_id' => $this->gin->id, 'cantidad' => 1]]]))->assertOk();

        $turnos = collect($this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1')->assertOk()->json('data'))->keyBy('id');

        $this->assertSame(2, $turnos[$this->turno->id]['correcciones_barman']);
        $this->assertSame(0, $turnos[$this->anterior->id]['correcciones_barman']);
    }

    public function test_correcciones_de_hoy_para_el_panel_del_admin(): void
    {
        $this->getJson('/api/v1/turnos/correcciones-hoy')->assertStatus(401);

        $this->como($this->barman)->postJson($this->url(), $this->cuerpo())->assertOk();
        $vieja = AuditoriaReconteo::create([
            'turno_id' => $this->anterior->id, 'usuario_id' => $this->otroBarman->id, 'admin_id' => null, 'origen' => 'barman',
            'tipo_corte' => 'apertura', 'motivo' => 'x', 'detalles_json' => [],
        ]);
        $vieja->forceFill(['created_at' => now()->subDays(3)])->save();

        $this->como($this->barman)->getJson('/api/v1/turnos/correcciones-hoy')->assertStatus(403);
        $this->como($this->admin)->getJson('/api/v1/turnos/correcciones-hoy')->assertOk()
            ->assertJsonPath('data.total', 1)
            ->assertJsonPath('data.turnos', 1);
    }

    public function test_la_correccion_autorizada_por_el_admin_queda_con_origen_admin(): void
    {
        $this->turno->update(['permite_reconteo' => true, 'reconteo_tipo' => 'apertura', 'reconteo_autorizado_por_id' => $this->admin->id, 'reconteo_motivo' => 'Contó otra caja']);

        $this->como($this->barman)->postJson("/api/v1/turnos/{$this->turno->id}/aplicar-reconteo", [
            'tipo_corte' => 'apertura', 'corte_corregido' => [['producto_id' => $this->ron->id, 'cantidad' => 5]],
        ])->assertOk();

        $aud = AuditoriaReconteo::where('turno_id', $this->turno->id)->sole();
        $this->assertSame('admin', $aud->origen);
        $this->assertSame($this->admin->id, (int) $aud->admin_id);
    }

    // ── Ayudas ──

    private function url(): string
    {
        return "/api/v1/turnos/{$this->turno->id}/autocorreccion-inicial";
    }

    private function cuerpo(array $cambios = []): array
    {
        return array_merge([
            'corte_corregido' => [['producto_id' => $this->ron->id, 'cantidad' => 5], ['producto_id' => $this->vodka->id, 'cantidad' => 2]],
            'motivo' => 'Error al digitar',
        ], $cambios);
    }

    private function cantidadInicial(Producto $p): float
    {
        return (float) CorteInventario::where('turno_id', $this->turno->id)->where('producto_id', $p->id)->where('tipo_corte', 'inicial')->value('cantidad');
    }

    private function crearUsuario(string $nombre, string $rol): Usuario
    {
        return Usuario::create([
            'nombre' => $nombre, 'apellido' => 'Prueba', 'pin_hash' => Hash::make('1234'), 'rol' => $rol,
            'sucursal_actual_id' => $this->casa->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
    }

    private function crearTurno(Usuario $barman, string $estado, $apertura, $cierre): Turno
    {
        return Turno::create([
            'sucursal_id' => $this->casa->id, 'barman_id' => $barman->id, 'tipo_turno' => 'noche', 'estado' => $estado,
            'fecha_apertura' => $apertura, 'fecha_cierre' => $cierre,
        ]);
    }

    private function corte(Turno $turno, Producto $p, string $tipo, float $cantidad): void
    {
        CorteInventario::create(['turno_id' => $turno->id, 'producto_id' => $p->id, 'tipo_corte' => $tipo, 'cantidad' => $cantidad]);
    }

    private function como(Usuario $usuario): static
    {
        $this->app['auth']->forgetGuards();

        return $this->withHeaders(['Authorization' => 'Bearer '.$usuario->createToken('test')->plainTextToken]);
    }
}
