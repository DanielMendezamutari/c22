<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Telemetría de clientes de la API: qué versión de la app usa cada persona, qué rutas
 * llama y si llega con token. Sirve para saber qué versiones hay en los teléfonos antes de
 * cambiar un contrato y para el modo "observar" previo a exigir auth:sanctum.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('clientes_api_vistos', function (Blueprint $table) {
            $table->id();
            $table->string('cliente', 40);              // X-App-Cliente o 'desconocido'
            $table->string('version', 40)->default(''); // X-App-Version
            $table->unsignedBigInteger('usuario_id')->default(0); // 0 = sin usuario autenticado
            $table->string('estado_token', 16);         // sin_token | invalido | valido
            $table->string('metodo', 8);
            $table->string('ruta', 150);                // patrón de la ruta, no la URL con ids
            $table->unsignedInteger('peticiones')->default(0);
            $table->timestamp('primera_vez')->nullable();
            $table->timestamp('ultima_vez')->nullable();

            $table->unique(
                ['cliente', 'version', 'usuario_id', 'estado_token', 'metodo', 'ruta'],
                'clientes_api_vistos_unico'
            );
            $table->index('ultima_vez', 'clientes_api_vistos_ultima_vez');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('clientes_api_vistos');
    }
};
