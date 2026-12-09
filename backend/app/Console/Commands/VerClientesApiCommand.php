<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

class VerClientesApiCommand extends Command
{
    protected $signature = 'api:clientes
        {--dias=7 : Solo lo visto en los últimos N días}
        {--sin-token : Solo peticiones que llegaron sin token o con token inválido}';

    protected $description = 'Muestra qué versiones de la app y qué rutas se están usando (telemetría de clientes de la API).';

    public function handle(): int
    {
        $desde = now()->subDays(max(1, (int) $this->option('dias')));

        $versiones = DB::table('clientes_api_vistos')
            ->where('ultima_vez', '>=', $desde)
            ->selectRaw('cliente, version, COUNT(DISTINCT usuario_id) as usuarios, SUM(peticiones) as peticiones, MAX(ultima_vez) as ultima_vez')
            ->groupBy('cliente', 'version')
            ->orderBy('cliente')->orderByDesc('version')
            ->get();

        $this->info('Versiones en uso');
        $this->table(['Cliente', 'Versión', 'Usuarios', 'Peticiones', 'Última vez'], $versiones->map(fn ($f) => [
            $f->cliente, $f->version ?: '(sin versión)', $f->usuarios, $f->peticiones, $f->ultima_vez,
        ]));

        $rutas = DB::table('clientes_api_vistos')
            ->where('ultima_vez', '>=', $desde)
            ->when($this->option('sin-token'), fn ($q) => $q->where('estado_token', '!=', 'valido'))
            ->selectRaw('metodo, ruta, estado_token, SUM(peticiones) as peticiones, MAX(ultima_vez) as ultima_vez')
            ->groupBy('metodo', 'ruta', 'estado_token')
            ->orderBy('ruta')
            ->get();

        $this->info('Rutas por estado del token');
        $this->table(['Método', 'Ruta', 'Token', 'Peticiones', 'Última vez'], $rutas->map(fn ($f) => [
            $f->metodo, $f->ruta, $f->estado_token, $f->peticiones, $f->ultima_vez,
        ]));

        return self::SUCCESS;
    }
}
