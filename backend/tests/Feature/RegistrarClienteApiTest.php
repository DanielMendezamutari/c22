<?php

namespace Tests\Feature;

use App\Infrastructure\Persistence\Eloquent\Models\Sucursal;
use App\Infrastructure\Persistence\Eloquent\Models\Usuario;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class RegistrarClienteApiTest extends TestCase
{
    use RefreshDatabase;

    public function test_registra_version_usuario_y_ruta_y_acumula_peticiones(): void
    {
        $sucursal = Sucursal::create(['nombre' => 'Casa A', 'codigo' => 'CA', 'direccion' => 'x', 'activo' => true]);
        $barman = Usuario::create([
            'nombre' => 'Barman', 'apellido' => 'Prueba', 'pin_hash' => Hash::make('1234'), 'rol' => 'barman',
            'sucursal_actual_id' => $sucursal->id, 'modalidad_cobro' => 'diario', 'saldo_deudor_acumulado' => 0, 'activo' => true,
        ]);
        $token = $barman->createToken('pin-auth-token')->plainTextToken;
        $headers = ['Authorization' => "Bearer {$token}", 'X-App-Cliente' => 'puntofrio_app', 'X-App-Version' => '1.6.0+7'];

        $this->getJson('/api/v1/sucursales', $headers)->assertOk();
        $this->getJson('/api/v1/sucursales', $headers)->assertOk();

        $fila = DB::table('clientes_api_vistos')->sole();
        $this->assertSame('puntofrio_app', $fila->cliente);
        $this->assertSame('1.6.0+7', $fila->version);
        $this->assertSame($barman->id, (int) $fila->usuario_id);
        $this->assertSame('valido', $fila->estado_token);
        $this->assertSame('GET', $fila->metodo);
        $this->assertSame('api/v1/sucursales', $fila->ruta);
        $this->assertSame(2, (int) $fila->peticiones);
    }

    public function test_distingue_peticiones_sin_token_y_con_token_invalido(): void
    {
        $this->getJson('/api/v1/sucursales')->assertOk();
        $this->getJson('/api/v1/sucursales', ['Authorization' => 'Bearer 999|no-existe']);

        $filas = DB::table('clientes_api_vistos')->orderBy('estado_token')->get();
        $this->assertSame(['invalido', 'sin_token'], $filas->pluck('estado_token')->all());
        $this->assertSame(['desconocido'], $filas->pluck('cliente')->unique()->values()->all());
        $this->assertSame([0], $filas->pluck('usuario_id')->map(fn ($id) => (int) $id)->unique()->values()->all());
    }

    public function test_si_el_registro_falla_la_respuesta_no_cambia(): void
    {
        Schema::drop('clientes_api_vistos');

        $this->getJson('/api/v1/sucursales')->assertOk();
    }

    public function test_el_comando_lista_versiones_y_rutas_sin_token(): void
    {
        $this->getJson('/api/v1/sucursales', ['X-App-Cliente' => 'puntofrio_app', 'X-App-Version' => '1.5.0+6'])->assertOk();

        $this->artisan('api:clientes', ['--sin-token' => true])
            ->expectsOutputToContain('1.5.0+6')
            ->expectsOutputToContain('api/v1/sucursales')
            ->assertSuccessful();
    }
}
