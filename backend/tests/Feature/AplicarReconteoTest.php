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

class AplicarReconteoTest extends TestCase
{
    use RefreshDatabase;

    private Turno $turno;
    private Producto $producto;

    protected function setUp(): void
    {
        parent::setUp();

        $sucursal = Sucursal::create(['nombre' => 'Casa Prueba', 'codigo' => 'CPR', 'direccion' => 'x', 'activo' => true]);
        $admin = Usuario::create([
            'nombre' => 'Admin', 'apellido' => 'Prueba', 'pin_hash' => Hash::make('9999'), 'rol' => 'admin',
            'sucursal_actual_id' => $sucursal->id, 'modalidad_cobro' => 'semanal', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
        $garzon = Usuario::create([
            'nombre' => 'Garzón', 'apellido' => 'Prueba', 'pin_hash' => Hash::make('1234'), 'rol' => 'garzon',
            'sucursal_actual_id' => $sucursal->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
        $this->producto = Producto::create(['nombre' => 'Cerveza Prueba', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);

        $this->turno = Turno::create([
            'sucursal_id' => $sucursal->id, 'barman_id' => $garzon->id, 'tipo_turno' => 'dia', 'estado' => 'abierto',
            'fecha_apertura' => now(), 'permite_reconteo' => true, 'reconteo_tipo' => 'apertura',
            'reconteo_autorizado_por_id' => $admin->id, 'reconteo_motivo' => 'Contó mal',
        ]);
        CorteInventario::create(['turno_id' => $this->turno->id, 'producto_id' => $this->producto->id, 'tipo_corte' => 'inicial', 'cantidad' => 48]);
    }

    public function test_acepta_el_campo_tipo_que_envia_la_app_movil(): void
    {
        $res = $this->postJson("/api/v1/turnos/{$this->turno->id}/aplicar-reconteo", [
            'tipo' => 'apertura',
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 36]],
        ]);

        $res->assertOk()->assertJsonPath('success', true)->assertJsonPath('data.tipo_corte', 'apertura');
        $this->assertSame(36.0, (float) CorteInventario::where('turno_id', $this->turno->id)->value('cantidad'));
        $this->assertFalse((bool) $this->turno->fresh()->permite_reconteo);
    }

    public function test_sigue_aceptando_tipo_corte(): void
    {
        $this->postJson("/api/v1/turnos/{$this->turno->id}/aplicar-reconteo", [
            'tipo_corte' => 'apertura',
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 40]],
        ])->assertOk()->assertJsonPath('success', true);
    }

    public function test_rechaza_sin_tipo(): void
    {
        $this->postJson("/api/v1/turnos/{$this->turno->id}/aplicar-reconteo", [
            'corte_corregido' => [['producto_id' => $this->producto->id, 'cantidad' => 40]],
        ])->assertStatus(400)->assertJsonPath('success', false);

        $this->assertSame(48.0, (float) CorteInventario::where('turno_id', $this->turno->id)->value('cantidad'));
    }
}
