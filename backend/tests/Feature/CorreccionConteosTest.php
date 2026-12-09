<?php

namespace Tests\Feature;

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
 * Spec 006 · Fase 1 · Corrección de conteos (criterios 1 a 5).
 *
 * - historial-cortes?incluir_abiertos=1 deja al admin elegir el turno abierto (conteo inicial).
 * - Sin el parámetro, el historial del barman sigue mostrando solo turnos cerrados.
 * - GET /turnos/reconteo-pendiente avisa al barman aunque su turno ya esté cerrado.
 * - autorizar-reconteo exige sesión de admin; aplicar-reconteo rechaza a un barman ajeno al turno.
 */
class CorreccionConteosTest extends TestCase
{
    use RefreshDatabase;

    private Sucursal $casa;
    private Usuario $admin;
    private Usuario $barman;
    private Usuario $otroBarman;
    private Producto $producto;
    private Turno $turnoAbierto;
    private Turno $turnoCerrado;

    protected function setUp(): void
    {
        parent::setUp();

        $this->casa = Sucursal::create(['nombre' => 'Casa Prueba', 'codigo' => 'CPR', 'direccion' => 'x', 'activo' => true]);
        $this->admin = $this->crearUsuario('Admin', 'admin', '9999');
        $this->barman = $this->crearUsuario('Barman', 'barman', '1234');
        $this->otroBarman = $this->crearUsuario('Otro', 'barman', '5678');
        $this->producto = Producto::create(['nombre' => 'Cerveza Prueba', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);

        $this->turnoCerrado = Turno::create([
            'sucursal_id' => $this->casa->id, 'barman_id' => $this->barman->id, 'tipo_turno' => 'noche', 'estado' => 'cerrado',
            'fecha_apertura' => now()->subDay(), 'fecha_cierre' => now()->subHours(12),
        ]);
        CorteInventario::create(['turno_id' => $this->turnoCerrado->id, 'producto_id' => $this->producto->id, 'tipo_corte' => 'final', 'cantidad' => 30]);

        $this->turnoAbierto = Turno::create([
            'sucursal_id' => $this->casa->id, 'barman_id' => $this->barman->id, 'tipo_turno' => 'dia', 'estado' => 'abierto',
            'fecha_apertura' => now(),
        ]);
        CorteInventario::create(['turno_id' => $this->turnoAbierto->id, 'producto_id' => $this->producto->id, 'tipo_corte' => 'inicial', 'cantidad' => 48]);
    }

    // ── Criterio 1: el admin ve el turno abierto; el historial del barman no cambia ──

    public function test_con_incluir_abiertos_la_lista_del_admin_trae_el_turno_abierto(): void
    {
        $ids = collect($this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1')
            ->assertOk()->json('data'))->pluck('id')->all();

        $this->assertContains($this->turnoAbierto->id, $ids);
        $this->assertContains($this->turnoCerrado->id, $ids);
    }

    public function test_sin_el_parametro_el_historial_sigue_mostrando_solo_cerrados(): void
    {
        $ids = collect($this->como($this->barman)->getJson("/api/v1/turnos/historial-cortes?sucursal_id={$this->casa->id}")
            ->assertOk()->json('data'))->pluck('id')->all();

        $this->assertNotContains($this->turnoAbierto->id, $ids);
        $this->assertContains($this->turnoCerrado->id, $ids);
    }

    // ── Criterio 2: corregir el conteo inicial con el turno abierto ──

    public function test_admin_autoriza_apertura_en_turno_abierto_y_el_barman_la_corrige(): void
    {
        $this->como($this->admin)->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/autorizar-reconteo", [
            'tipo_corte' => 'apertura', 'motivo' => 'Digitó 48 en vez de 36',
        ])->assertOk()->assertJsonPath('success', true);

        $this->como($this->barman)->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/aplicar-reconteo", [
            'tipo' => 'apertura',
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 36]],
        ])->assertOk()->assertJsonPath('success', true);

        $this->assertSame(36.0, (float) CorteInventario::where('turno_id', $this->turnoAbierto->id)->where('tipo_corte', 'inicial')->value('cantidad'));
        $this->assertFalse((bool) $this->turnoAbierto->fresh()->permite_reconteo);

        $auditoria = AuditoriaReconteo::where('turno_id', $this->turnoAbierto->id)->firstOrFail();
        $this->assertSame($this->barman->id, (int) $auditoria->usuario_id, 'la auditoría registra al barman real');
        $this->assertSame($this->admin->id, (int) $auditoria->admin_id, 'la auditoría registra al admin real');
    }

    // ── Criterio 3: el barman ve la corrección pendiente aunque el turno esté cerrado ──

    public function test_el_barman_ve_la_correccion_pendiente_de_su_turno_cerrado(): void
    {
        $this->turnoCerrado->update([
            'permite_reconteo' => true, 'reconteo_tipo' => 'cierre',
            'reconteo_autorizado_por_id' => $this->admin->id, 'reconteo_motivo' => 'Contó mal el cierre',
        ]);

        $this->como($this->barman)->getJson('/api/v1/turnos/reconteo-pendiente')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.turno_id', $this->turnoCerrado->id)
            ->assertJsonPath('data.reconteo_tipo', 'cierre')
            ->assertJsonPath('data.reconteo_motivo', 'Contó mal el cierre');
    }

    public function test_otro_barman_no_ve_la_correccion_pendiente_ajena(): void
    {
        $this->turnoCerrado->update(['permite_reconteo' => true, 'reconteo_tipo' => 'cierre', 'reconteo_motivo' => 'x']);

        $this->como($this->otroBarman)->getJson('/api/v1/turnos/reconteo-pendiente')
            ->assertOk()->assertJsonPath('success', true)->assertJsonPath('data', null);
    }

    public function test_sin_correccion_autorizada_devuelve_data_null(): void
    {
        $this->como($this->barman)->getJson('/api/v1/turnos/reconteo-pendiente')
            ->assertOk()->assertJsonPath('data', null);
    }

    public function test_reconteo_pendiente_exige_sesion(): void
    {
        $this->getJson('/api/v1/turnos/reconteo-pendiente')->assertStatus(401);
    }

    // ── Criterio 4: permisos ──

    public function test_autorizar_sin_sesion_es_rechazado_y_no_cambia_nada(): void
    {
        $this->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/autorizar-reconteo", [
            'tipo_corte' => 'apertura', 'motivo' => 'x',
        ])->assertStatus(401);

        $this->assertFalse((bool) $this->turnoAbierto->fresh()->permite_reconteo);
    }

    public function test_un_barman_no_puede_autorizar(): void
    {
        $this->como($this->barman)->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/autorizar-reconteo", [
            'tipo_corte' => 'apertura', 'motivo' => 'x',
        ])->assertStatus(403);

        $this->assertFalse((bool) $this->turnoAbierto->fresh()->permite_reconteo);
    }

    public function test_un_barman_ajeno_al_turno_no_puede_aplicar_la_correccion(): void
    {
        $this->turnoAbierto->update(['permite_reconteo' => true, 'reconteo_tipo' => 'apertura', 'reconteo_autorizado_por_id' => $this->admin->id]);

        $this->como($this->otroBarman)->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/aplicar-reconteo", [
            'tipo' => 'apertura',
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 1]],
        ])->assertStatus(403)->assertJsonPath('success', false);

        $this->assertSame(48.0, (float) CorteInventario::where('turno_id', $this->turnoAbierto->id)->value('cantidad'));
        $this->assertTrue((bool) $this->turnoAbierto->fresh()->permite_reconteo, 'el permiso no se consume');
    }

    public function test_el_admin_si_puede_aplicar_la_correccion(): void
    {
        $this->turnoAbierto->update(['permite_reconteo' => true, 'reconteo_tipo' => 'apertura', 'reconteo_autorizado_por_id' => $this->admin->id]);

        $this->como($this->admin)->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/aplicar-reconteo", [
            'tipo' => 'apertura',
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 40]],
        ])->assertOk();
    }

    // ── Criterio 5: error claro sin permiso activo ──

    public function test_aplicar_sin_permiso_activo_da_mensaje_claro_y_no_cambia_nada(): void
    {
        $res = $this->como($this->barman)->postJson("/api/v1/turnos/{$this->turnoAbierto->id}/aplicar-reconteo", [
            'tipo' => 'apertura',
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 1]],
        ])->assertStatus(400)->assertJsonPath('success', false);

        $this->assertNotEmpty($res->json('error'));
        $this->assertSame(48.0, (float) CorteInventario::where('turno_id', $this->turnoAbierto->id)->value('cantidad'));
    }

    // ── Ayudas ──

    private function crearUsuario(string $nombre, string $rol, string $pin): Usuario
    {
        return Usuario::create([
            'nombre' => $nombre, 'apellido' => 'Prueba', 'pin_hash' => Hash::make($pin), 'rol' => $rol,
            'sucursal_actual_id' => $this->casa->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
    }

    /** Petición con el token Sanctum del usuario, como lo manda la app (Authorization: Bearer). */
    private function como(Usuario $usuario): static
    {
        $this->app['auth']->forgetGuards();

        return $this->withHeaders(['Authorization' => 'Bearer '.$usuario->createToken('test')->plainTextToken]);
    }
}
