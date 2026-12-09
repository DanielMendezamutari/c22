<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('auditorias_reconteo', function (Blueprint $table) {
            $table->string('origen', 10)->default('admin');
            $table->unsignedBigInteger('admin_id')->nullable()->change();
        });
    }

    public function down(): void
    {
        // El esquema anterior no puede representar autocorrecciones sin inventar
        // un administrador. Impedir un rollback que pierda su trazabilidad.
        if (DB::table('auditorias_reconteo')->whereNull('admin_id')->exists()) {
            throw new RuntimeException('No se puede revertir: existen correcciones sin administrador.');
        }

        Schema::table('auditorias_reconteo', function (Blueprint $table) {
            $table->unsignedBigInteger('admin_id')->nullable(false)->change();
            $table->dropColumn('origen');
        });
    }
};
