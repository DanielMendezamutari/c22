<?php

namespace Tests\Feature;

use App\Infrastructure\Persistence\Eloquent\Models\CorteInventario;
use App\Infrastructure\Persistence\Eloquent\Models\Producto;
use App\Infrastructure\Persistence\Eloquent\Models\Sucursal;
use App\Infrastructure\Persistence\Eloquent\Models\Turno;
use App\Infrastructure\Persistence\Eloquent\Models\Usuario;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PrecargaCorreccionConteosTest extends TestCase
{
    use RefreshDatabase;

    public function test_precarga_el_cierre_real_incluidos_ceros_y_provisionales_sin_cambiar_la_apertura(): void
    {
        $casa = Sucursal::create(['nombre' => 'Sucursal prueba', 'codigo' => 'PRE', 'activo' => true]);
        $barman = Usuario::create(['nombre' => 'Operador', 'apellido' => 'Prueba', 'pin_hash' => 'hash', 'rol' => 'barman', 'activo' => true]);
        $turno = Turno::create([
            'sucursal_id' => $casa->id, 'barman_id' => $barman->id, 'tipo_turno' => 'noche',
            'estado' => 'cerrado', 'fecha_apertura' => now()->subDay(),
        ]);
        $producto = Producto::create(['nombre' => 'Producto prueba', 'tipo' => 'terminado', 'unidad_medida' => 'unidad', 'activo' => true]);
        foreach (['inicial' => 12, 'final' => 0] as $tipo => $cantidad) {
            CorteInventario::create(['turno_id' => $turno->id, 'producto_id' => $producto->id, 'tipo_corte' => $tipo, 'cantidad' => $cantidad]);
            CorteInventario::create([
                'turno_id' => $turno->id, 'tipo_corte' => $tipo, 'cantidad' => $cantidad,
                'es_provisional' => true, 'nombre_provisional' => 'Provisional prueba',
            ]);
        }
        CorteInventario::create([
            'turno_id' => $turno->id, 'tipo_corte' => 'final', 'cantidad' => 3.25,
            'es_provisional' => true, 'nombre_provisional' => 'Solo al cierre',
        ]);

        $items = collect($this->getJson("/api/v1/turnos/{$turno->id}/corte-inicial")
            ->assertOk()->json('data.items'));
        $this->assertCount(3, $items);
        foreach ([$items->firstWhere('producto_id', $producto->id), $items->firstWhere('nombre_provisional', 'Provisional prueba')] as $item) {
            $this->assertSame(12.0, (float) $item['cantidad']);
            $this->assertSame(12.0, (float) $item['cantidad_inicial']);
            $this->assertSame(12.0, (float) $item['total_disponible']);
            $this->assertSame(0.0, (float) $item['cantidad_final']);
        }
        $soloCierre = $items->firstWhere('nombre_provisional', 'Solo al cierre');
        $this->assertSame(0.0, (float) $soloCierre['cantidad_inicial']);
        $this->assertSame(3.25, (float) $soloCierre['cantidad_final']);
    }

    public function test_pendiente_elige_la_apertura_mas_reciente_sin_filtrar_estado_ni_sucursal(): void
    {
        $casa = Sucursal::create(['nombre' => 'Sucursal prueba', 'codigo' => 'PRE', 'activo' => true]);
        $barman = Usuario::create(['nombre' => 'Operador', 'apellido' => 'Prueba', 'pin_hash' => 'hash', 'rol' => 'barman', 'activo' => true]);
        $reciente = Turno::create([
            'sucursal_id' => $casa->id, 'barman_id' => $barman->id, 'tipo_turno' => 'dia',
            'estado' => 'auditado', 'fecha_apertura' => now(), 'permite_reconteo' => true, 'reconteo_tipo' => 'apertura',
        ]);
        Turno::create([
            'sucursal_id' => $casa->id, 'barman_id' => $barman->id, 'tipo_turno' => 'noche',
            'estado' => 'abierto', 'fecha_apertura' => now()->subDay(), 'permite_reconteo' => true, 'reconteo_tipo' => 'cierre',
        ]);

        $this->withToken($barman->createToken('test')->plainTextToken)
            ->getJson('/api/v1/turnos/reconteo-pendiente')->assertOk()
            ->assertJsonPath('data.turno_id', $reciente->id)
            ->assertJsonPath('data.estado', 'auditado')
            ->assertJsonStructure(['success', 'data' => ['turno_id', 'sucursal_id', 'estado', 'tipo_turno', 'reconteo_tipo', 'reconteo_motivo', 'fecha_apertura']]);
    }
}
