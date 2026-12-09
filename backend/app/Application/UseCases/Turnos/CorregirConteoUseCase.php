<?php

namespace App\Application\UseCases\Turnos;

use App\Infrastructure\Persistence\Eloquent\Models\AlertaDiscrepancia;
use App\Infrastructure\Persistence\Eloquent\Models\AuditoriaReconteo;
use App\Infrastructure\Persistence\Eloquent\Models\CorteInventario;
use App\Infrastructure\Persistence\Eloquent\Models\Producto;
use App\Infrastructure\Persistence\Eloquent\Models\Turno;
use DomainException;
use Illuminate\Support\Facades\DB;

class CorregirConteoUseCase
{
    public function autocorregir(int $turnoId, int $usuarioId, string $rol, array $items, string $motivo): array
    {
        return DB::transaction(function () use ($turnoId, $usuarioId, $rol, $items, $motivo) {
            $turno = Turno::lockForUpdate()->find($turnoId);
            if (! $turno) {
                throw new DomainException("El turno #{$turnoId} no existe.", 404);
            }
            if ($rol !== 'barman' || (int) $turno->barman_id !== $usuarioId) {
                throw new DomainException('Solo el barman de este turno puede corregir su conteo inicial.', 403);
            }
            if ($turno->estado !== 'abierto') {
                throw new DomainException('Tu turno ya está cerrado. Pide al administrador que autorice la corrección.', 409);
            }

            $cambios = $this->compararYGuardar($turnoId, 'apertura', $items);
            if ($cambios !== []) {
                AuditoriaReconteo::create([
                    'turno_id' => $turnoId,
                    'usuario_id' => $usuarioId,
                    'admin_id' => null,
                    'origen' => 'barman',
                    'tipo_corte' => 'apertura',
                    'motivo' => $motivo,
                    'detalles_json' => $cambios,
                ]);
                $this->actualizarAlertas($turno, $cambios);
            }

            return ['turno_id' => $turnoId, 'cambios_realizados' => $cambios];
        });
    }

    /** Se invoca dentro de la transacción del reconteo autorizado. */
    public function corregirAutorizado(int $turnoId, string $tipoCorte, array $items): array
    {
        return $this->compararYGuardar($turnoId, $tipoCorte, $items);
    }

    private function compararYGuardar(int $turnoId, string $tipoCorte, array $corteCorregido): array
    {
        $cambiosRealizados = [];
        $dbTipos = ($tipoCorte === 'apertura') ? ['inicial', 'apertura'] : ['final', 'cierre'];

        // Cortes previos del turno para este tipo
        $cortesPrevios = CorteInventario::with('producto')
            ->where('turno_id', $turnoId)
            ->whereIn('tipo_corte', $dbTipos)
            ->get();

        $cortesPorProducto = $cortesPrevios->keyBy('producto_id');

        foreach ($corteCorregido as $item) {
            $pid = isset($item['producto_id']) && $item['producto_id'] !== null ? (int) $item['producto_id'] : null;
            $cantNueva = (float) ($item['cantidad'] ?? 0.0);
            $esProv = (bool) ($item['es_provisional'] ?? false);
            $nombreProv = $item['nombre_provisional'] ?? ($item['nombre'] ?? null);

            $corteExistente = null;
            if ($pid) {
                $corteExistente = $cortesPorProducto->get($pid);
            } elseif ($esProv && $nombreProv) {
                $corteExistente = $cortesPrevios->where('es_provisional', true)->where('nombre_provisional', $nombreProv)->first();
            }

            $cantAnterior = $corteExistente ? (float) $corteExistente->cantidad : 0.0;
            $nombreProd = $corteExistente?->producto?->nombre ?? ($pid ? Producto::find($pid)?->nombre : null) ?? ($nombreProv ?? "Producto #{$pid}");

            if (abs($cantNueva - $cantAnterior) > 0.001) {
                $diff = round($cantNueva - $cantAnterior, 2);
                $cambiosRealizados[] = [
                    'producto_id' => $pid,
                    'nombre_producto' => $nombreProd,
                    'valor_anterior' => $cantAnterior,
                    'valor_nuevo' => $cantNueva,
                    'diferencia' => $diff,
                ];

                if ($corteExistente) {
                    $corteExistente->update(['cantidad' => $cantNueva]);
                } else {
                    $nuevoCorte = CorteInventario::create([
                        'turno_id' => $turnoId,
                        'producto_id' => $pid,
                        'es_provisional' => $esProv,
                        'nombre_provisional' => $nombreProv,
                        'tipo_corte' => ($tipoCorte === 'apertura') ? 'inicial' : 'final',
                        'cantidad' => $cantNueva,
                        'es_licor' => (bool) ($item['es_licor'] ?? false),
                    ]);
                    $cortesPrevios->push($nuevoCorte);
                    if ($pid) {
                        $cortesPorProducto->put($pid, $nuevoCorte);
                    }
                }
            }
        }

        return $cambiosRealizados;
    }

    private function actualizarAlertas(Turno $turno, array $cambios): void
    {
        $anterior = Turno::where('sucursal_id', $turno->sucursal_id)
            ->where('id', '<', $turno->id)
            ->whereIn('estado', ['cerrado', 'cobrado', 'auditado'])
            ->latest('id')->first();
        if (! $anterior) {
            return;
        }

        $cortes = CorteInventario::where('turno_id', $anterior->id)
            ->whereIn('tipo_corte', ['final', 'cierre'])->get();
        foreach ($cambios as $cambio) {
            $pid = $cambio['producto_id'];
            $nombre = $cambio['nombre_producto'];
            $corteAnterior = $pid
                ? $cortes->firstWhere('producto_id', $pid)
                : $cortes->where('es_provisional', true)->firstWhere('nombre_provisional', $nombre);
            $esperado = (float) ($corteAnterior?->cantidad ?? 0);
            $declarado = $cambio['valor_nuevo'];
            $diferencia = round($declarado - $esperado, 2);
            $alertas = AlertaDiscrepancia::where('turno_entrante_id', $turno->id)
                ->where('producto_id', $pid)->lockForUpdate()->get();
            // Los provisionales no tienen id: identificar su alerta por el nombre
            // que la apertura dejó en observaciones, sin mezclar productos.
            if (! $pid) {
                $alertas = $alertas->filter(fn ($a) => str_contains($a->observaciones ?? '', "'{$nombre}'"));
            }
            $nota = "Corregida por el barman: decía {$cambio['valor_anterior']}, ahora {$declarado}";
            $datos = [
                'stock_esperado' => $esperado,
                'stock_declarado' => $declarado,
                'diferencia' => $diferencia,
                'resuelto' => abs($diferencia) < 0.01,
            ];
            if ($alertas->isNotEmpty()) {
                foreach ($alertas as $alerta) {
                    $alerta->update($datos + ['observaciones' => trim(($alerta->observaciones ?? '')."\n".$nota)]);
                }
            } elseif (abs($diferencia) >= 0.01) {
                AlertaDiscrepancia::create($datos + [
                    'sucursal_id' => $turno->sucursal_id,
                    'turno_saliente_id' => $anterior->id,
                    'turno_entrante_id' => $turno->id,
                    'producto_id' => $pid,
                    'observaciones' => ($pid ? '' : "[PRODUCTO PROVISIONAL]: '{$nombre}'. ").$nota,
                    'fecha_alerta' => now(),
                ]);
            }
        }
    }
}
