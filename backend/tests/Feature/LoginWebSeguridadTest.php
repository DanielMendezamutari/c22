<?php

namespace Tests\Feature;

use App\Infrastructure\Persistence\Eloquent\Models\Sucursal;
use App\Infrastructure\Persistence\Eloquent\Models\Usuario;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

/**
 * El login web solo acepta la contraseña o el PIN propios del usuario:
 * sin contraseñas maestras ni correos "por defecto" que resuelvan a un admin.
 */
class LoginWebSeguridadTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $sucursal = Sucursal::create([
            'nombre' => 'Sucursal Test',
            'codigo' => 'T01',
            'direccion' => 'Calle Test',
            'activo' => true,
        ]);

        Usuario::create([
            'nombre' => 'Admin',
            'apellido' => 'Test',
            'email' => 'admin.real@example.com',
            'password_hash' => Hash::make('clave-segura-real'),
            'pin_hash' => Hash::make('4821'),
            'rol' => 'admin',
            'sucursal_actual_id' => $sucursal->id,
            'modalidad_cobro' => 'semanal',
            'saldo_deudor_acumulado' => 0.00,
            'activo' => true,
        ]);
    }

    public function test_contrasenas_maestras_no_dan_acceso(): void
    {
        foreach (['123456', '1234', '9999'] as $clave) {
            $res = $this->postJson('/api/v1/auth/web/login', [
                'email' => 'admin.real@example.com',
                'password' => $clave,
            ]);
            $this->assertGreaterThanOrEqual(400, $res->status(), "La clave {$clave} no debe dar acceso");
            $this->assertNull($res->json('data.token'));
        }
    }

    public function test_correos_por_defecto_no_resuelven_a_un_admin(): void
    {
        foreach (['daniel@puntofrio.com', 'admin@puntofrio.com'] as $correo) {
            $res = $this->postJson('/api/v1/auth/web/login', [
                'email' => $correo,
                'password' => 'clave-segura-real',
            ]);
            $this->assertGreaterThanOrEqual(400, $res->status());
            $this->assertNull($res->json('data.token'));
        }
    }

    public function test_la_contrasena_propia_sigue_funcionando(): void
    {
        $this->postJson('/api/v1/auth/web/login', [
            'email' => 'admin.real@example.com',
            'password' => 'clave-segura-real',
        ])->assertOk();
    }
}
