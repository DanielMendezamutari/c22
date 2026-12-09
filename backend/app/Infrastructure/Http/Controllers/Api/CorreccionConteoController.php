<?php

namespace App\Infrastructure\Http\Controllers\Api;

use App\Application\UseCases\Turnos\CorregirConteoUseCase;
use App\Infrastructure\Persistence\Eloquent\Models\AuditoriaReconteo;
use App\Infrastructure\Persistence\Eloquent\Models\Turno;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Routing\Controller;

class CorreccionConteoController extends Controller
{
    public function autocorreccionInicial(Request $request, int $id, CorregirConteoUseCase $useCase): JsonResponse
    {
        $datos = $request->validate([
            'motivo' => 'required|string|max:255',
            'corte_corregido' => 'required|array|min:1',
            'corte_corregido.*.producto_id' => 'nullable|integer|exists:productos,id',
            'corte_corregido.*.cantidad' => 'required|numeric|min:0|max:999999.99|multiple_of:0.25',
            'corte_corregido.*.es_provisional' => 'sometimes|boolean',
            'corte_corregido.*.nombre_provisional' => 'nullable|string|max:255',
            'corte_corregido.*.es_licor' => 'sometimes|boolean',
        ]);
        foreach ($datos['corte_corregido'] as $item) {
            if (empty($item['producto_id']) &&
                (empty($item['es_provisional']) || empty(trim($item['nombre_provisional'] ?? '')))) {
                return response()->json(['success' => false, 'error' => 'Identifica el producto o indica el nombre provisional.'], 422);
            }
        }

        try {
            $usuario = $request->user();
            $resultado = $useCase->autocorregir($id, (int) $usuario->id, $usuario->rol,
                $datos['corte_corregido'], trim($datos['motivo']));

            return response()->json(['success' => true, 'data' => $resultado]);
        } catch (DomainException $e) {
            return response()->json(['success' => false, 'error' => $e->getMessage()], $e->getCode());
        }
    }

    public function correcciones(Request $request, int $id): JsonResponse
    {
        if ($request->user()->rol !== 'admin') {
            return response()->json(['success' => false, 'error' => 'Solo el administrador puede ver las correcciones.'], 403);
        }
        if (! Turno::whereKey($id)->exists()) {
            return response()->json(['success' => false, 'error' => "El turno #{$id} no existe."], 404);
        }

        $correcciones = AuditoriaReconteo::with(['usuario', 'admin'])
            ->where('turno_id', $id)->orderBy('id')->get()
            ->map(fn ($a) => [
                'id' => $a->id,
                'origen' => $a->origen,
                'tipo_corte' => $a->tipo_corte,
                'usuario_nombre' => trim(($a->usuario?->nombre ?? '').' '.($a->usuario?->apellido ?? '')),
                'admin_nombre' => $a->admin ? trim($a->admin->nombre.' '.$a->admin->apellido) : null,
                'motivo' => $a->motivo,
                'fecha' => $a->created_at->setTimezone('America/La_Paz')->toIso8601String(),
                'cambios' => $a->detalles_json,
            ]);

        return response()->json(['success' => true, 'data' => $correcciones]);
    }

    public function correccionesHoy(Request $request): JsonResponse
    {
        if ($request->user()->rol !== 'admin') {
            return response()->json(['success' => false, 'error' => 'Solo el administrador puede ver las correcciones.'], 403);
        }

        $desde = now('America/La_Paz')->startOfDay();
        $hasta = $desde->copy()->addDay();
        $zonaDatos = config('app.timezone');
        $totales = AuditoriaReconteo::where('origen', 'barman')
            ->where('created_at', '>=', $desde->setTimezone($zonaDatos))
            ->where('created_at', '<', $hasta->setTimezone($zonaDatos))
            ->selectRaw('COUNT(*) AS total, COUNT(DISTINCT turno_id) AS turnos')->first();

        return response()->json(['success' => true, 'data' => [
            'total' => (int) $totales->total,
            'turnos' => (int) $totales->turnos,
        ]]);
    }
}
