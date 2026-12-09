<?php

namespace Tests\Feature;

use App\Infrastructure\Persistence\Eloquent\Models\CorteInventario;
use App\Infrastructure\Persistence\Eloquent\Models\Producto;
use App\Infrastructure\Persistence\Eloquent\Models\Sucursal;
use App\Infrastructure\Persistence\Eloquent\Models\Turno;
use App\Infrastructure\Persistence\Eloquent\Models\Usuario;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

/**
 * Spec 009 · Pantalla "Corregir un conteo" (backend).
 *
 * - historial-cortes trae cuántos productos tiene cada conteo y cuándo se autorizó el permiso.
 * - Con incluir_abiertos=1 los abiertos van primero (aunque sean viejos) y el resto por fecha.
 * - dias=N limita los cerrados a los últimos N días; los abiertos siempre aparecen.
 * - autorizar-reconteo rechaza un conteo que no existe (422).
 * - POST /turnos/{id}/cancelar-reconteo: solo admin; 409 si no hay permiso pendiente.
 */
class PantallaCorregirConteoTest extends TestCase
{
    use RefreshDatabase;

    private Sucursal $casa;
    private Sucursal $otraCasa;
    private Usuario $admin;
    private Usuario $barman;
    private Turno $abiertoViejo;
    private Turno $cerradoHoy;
    private Turno $cerradoHace10Dias;

    protected function setUp(): void
    {
        parent::setUp();

        $this->casa = Sucursal::create(['nombre' => 'Casa Uno', 'codigo' => 'C1', 'direccion' => 'x', 'activo' => true]);
        $this->otraCasa = Sucursal::create(['nombre' => 'Casa Dos', 'codigo' => 'C2', 'direccion' => 'x', 'activo' => true]);
        $this->admin = $this->crearUsuario('Admin', 'admin', '9999');
        $this->barman = $this->crearUsuario('Barman', 'barman', '1234');

        $p1 = Producto::create(['nombre' => 'Uno', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);
        $p2 = Producto::create(['nombre' => 'Dos', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);
        $p3 = Producto::create(['nombre' => 'Tres', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);

        // Abierto hace 4 días (turno olvidado): solo conteo inicial de 2 productos.
        $this->abiertoViejo = $this->crearTurno($this->otraCasa, 'abierto', now()->subDays(4), null);
        $this->corte($this->abiertoViejo, $p1, 'inicial');
        $this->corte($this->abiertoViejo, $p2, 'inicial');

        // Cerrado hoy: inicial de 3 productos y final de 3.
        $this->cerradoHoy = $this->crearTurno($this->casa, 'cerrado', now()->subHours(10), now()->subHour());
        foreach ([$p1, $p2, $p3] as $p) {
            $this->corte($this->cerradoHoy, $p, 'inicial');
            $this->corte($this->cerradoHoy, $p, 'final');
        }

        // Cerrado hace 10 días.
        $this->cerradoHace10Dias = $this->crearTurno($this->casa, 'cerrado', now()->subDays(10), now()->subDays(10)->addHours(9));
        $this->corte($this->cerradoHace10Dias, $p1, 'inicial');
    }

    // ── historial-cortes ──

    public function test_trae_cuantos_productos_tiene_cada_conteo(): void
    {
        $turnos = collect($this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1')->assertOk()->json('data'))->keyBy('id');

        $this->assertSame(3, $turnos[$this->cerradoHoy->id]['conteo_inicial_productos']);
        $this->assertSame(3, $turnos[$this->cerradoHoy->id]['conteo_final_productos']);
        $this->assertSame(2, $turnos[$this->abiertoViejo->id]['conteo_inicial_productos']);
        $this->assertSame(0, $turnos[$this->abiertoViejo->id]['conteo_final_productos']);
    }

    public function test_mantiene_los_campos_que_ya_usa_la_app(): void
    {
        $t = $this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1')->json('data.0');
        foreach (['id', 'sucursal_id', 'sucursal_nombre', 'barman_nombre', 'tipo_turno', 'estado', 'fecha_apertura', 'fecha_cierre', 'permite_reconteo', 'reconteo_tipo', 'reconteo_motivo'] as $campo) {
            $this->assertArrayHasKey($campo, $t, "falta $campo");
        }
    }

    public function test_los_abiertos_van_primero_aunque_sean_viejos(): void
    {
        $ids = collect($this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1')->json('data'))->pluck('id')->all();

        $this->assertSame([$this->abiertoViejo->id, $this->cerradoHoy->id, $this->cerradoHace10Dias->id], $ids);
    }

    public function test_dias_limita_los_cerrados_pero_no_los_abiertos(): void
    {
        $ids = collect($this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1&dias=7')->json('data'))->pluck('id')->all();

        $this->assertContains($this->abiertoViejo->id, $ids, 'el abierto de hace 4 días sigue apareciendo');
        $this->assertContains($this->cerradoHoy->id, $ids);
        $this->assertNotContains($this->cerradoHace10Dias->id, $ids);
    }

    public function test_filtra_por_casa(): void
    {
        $ids = collect($this->como($this->admin)->getJson("/api/v1/turnos/historial-cortes?incluir_abiertos=1&sucursal_id={$this->otraCasa->id}")->json('data'))->pluck('id')->all();

        $this->assertSame([$this->abiertoViejo->id], $ids);
    }

    public function test_informa_cuando_se_autorizo_un_permiso_pendiente(): void
    {
        $this->cerradoHoy->update(['permite_reconteo' => true, 'reconteo_tipo' => 'cierre', 'reconteo_autorizado_por_id' => $this->admin->id, 'reconteo_autorizado_at' => now()]);

        $t = collect($this->como($this->admin)->getJson('/api/v1/turnos/historial-cortes?incluir_abiertos=1')->json('data'))->firstWhere('id', $this->cerradoHoy->id);
        $this->assertNotNull($t['reconteo_autorizado_at']);
    }

    // ── autorizar: solo conteos que existen ──

    public function test_no_autoriza_corregir_el_cierre_de_un_turno_sin_conteo_final(): void
    {
        $res = $this->como($this->admin)->postJson("/api/v1/turnos/{$this->abiertoViejo->id}/autorizar-reconteo", ['tipo_corte' => 'cierre', 'motivo' => 'x'])
            ->assertStatus(422)->assertJsonPath('success', false);

        $this->assertStringContainsString('conteo final', $res->json('error'));
        $this->assertFalse((bool) $this->abiertoViejo->fresh()->permite_reconteo);
    }

    public function test_no_autoriza_corregir_la_apertura_si_no_hay_conteo_inicial(): void
    {
        $sinConteo = $this->crearTurno($this->casa, 'abierto', now(), null);

        $res = $this->como($this->admin)->postJson("/api/v1/turnos/{$sinConteo->id}/autorizar-reconteo", ['tipo_corte' => 'apertura', 'motivo' => 'x'])
            ->assertStatus(422);
        $this->assertStringContainsString('conteo inicial', $res->json('error'));
    }

    public function test_si_autoriza_la_apertura_de_un_turno_abierto_con_conteo(): void
    {
        $this->como($this->admin)->postJson("/api/v1/turnos/{$this->abiertoViejo->id}/autorizar-reconteo", ['tipo_corte' => 'apertura', 'motivo' => 'Error al digitar'])
            ->assertOk();
        $this->assertTrue((bool) $this->abiertoViejo->fresh()->permite_reconteo);
    }

    // ── cancelar un permiso pendiente ──

    public function test_admin_cancela_un_permiso_pendiente(): void
    {
        $this->cerradoHoy->update(['permite_reconteo' => true, 'reconteo_tipo' => 'cierre', 'reconteo_autorizado_por_id' => $this->admin->id, 'reconteo_motivo' => 'x']);

        $this->como($this->admin)->postJson("/api/v1/turnos/{$this->cerradoHoy->id}/cancelar-reconteo")
            ->assertOk()->assertJsonPath('success', true);

        $t = $this->cerradoHoy->fresh();
        $this->assertFalse((bool) $t->permite_reconteo);
        $this->assertNull($t->reconteo_tipo);
    }

    public function test_cancelar_sin_permiso_pendiente_da_409(): void
    {
        $this->como($this->admin)->postJson("/api/v1/turnos/{$this->cerradoHoy->id}/cancelar-reconteo")
            ->assertStatus(409)->assertJsonPath('success', false);
    }

    public function test_cancelar_exige_admin(): void
    {
        $this->cerradoHoy->update(['permite_reconteo' => true, 'reconteo_tipo' => 'cierre']);

        $this->postJson("/api/v1/turnos/{$this->cerradoHoy->id}/cancelar-reconteo")->assertStatus(401);
        $this->como($this->barman)->postJson("/api/v1/turnos/{$this->cerradoHoy->id}/cancelar-reconteo")->assertStatus(403);
        $this->assertTrue((bool) $this->cerradoHoy->fresh()->permite_reconteo, 'el permiso sigue');
    }

    // ── Ayudas ──

    private function crearUsuario(string $nombre, string $rol, string $pin): Usuario
    {
        return Usuario::create([
            'nombre' => $nombre, 'apellido' => 'Prueba', 'pin_hash' => Hash::make($pin), 'rol' => $rol,
            'sucursal_actual_id' => $this->casa->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
    }

    private function crearTurno(Sucursal $casa, string $estado, $apertura, $cierre): Turno
    {
        return Turno::create([
            'sucursal_id' => $casa->id, 'barman_id' => $this->barman->id, 'tipo_turno' => 'noche', 'estado' => $estado,
            'fecha_apertura' => $apertura, 'fecha_cierre' => $cierre,
        ]);
    }

    private function corte(Turno $turno, Producto $p, string $tipo): void
    {
        CorteInventario::create(['turno_id' => $turno->id, 'producto_id' => $p->id, 'tipo_corte' => $tipo, 'cantidad' => 1]);
    }

    private function como(Usuario $usuario): static
    {
        $this->app['auth']->forgetGuards();

        return $this->withHeaders(['Authorization' => 'Bearer '.$usuario->createToken('test')->plainTextToken]);
    }
}
