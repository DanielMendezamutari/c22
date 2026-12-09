<?php

namespace App\Infrastructure\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Symfony\Component\HttpFoundation\Response;
use Throwable;

/**
 * Anota quién llama a la API (cliente, versión, usuario, estado del token, ruta) DESPUÉS de
 * enviar la respuesta. Nunca bloquea ni altera la petición: si algo falla, solo deja un log.
 */
class RegistrarClienteApi
{
    public function handle(Request $request, Closure $next): Response
    {
        return $next($request);
    }

    public function terminate(Request $request, Response $response): void
    {
        try {
            $ahora = now();

            DB::table('clientes_api_vistos')->upsert(
                [[
                    'cliente' => $this->texto($request->header('X-App-Cliente'), 40) ?: 'desconocido',
                    'version' => $this->texto($request->header('X-App-Version'), 40),
                    'usuario_id' => $this->usuarioId($request),
                    'estado_token' => $this->estadoToken($request),
                    'metodo' => $request->method(),
                    'ruta' => $this->texto($request->route()?->uri() ?? 'sin-ruta', 150),
                    'peticiones' => 1,
                    'primera_vez' => $ahora,
                    'ultima_vez' => $ahora,
                ]],
                ['cliente', 'version', 'usuario_id', 'estado_token', 'metodo', 'ruta'],
                ['ultima_vez' => $ahora, 'peticiones' => DB::raw('peticiones + 1')]
            );
        } catch (Throwable $e) {
            Log::warning('No se pudo registrar el cliente de la API', ['error' => $e->getMessage()]);
        }
    }

    private function estadoToken(Request $request): string
    {
        if (! $request->bearerToken()) {
            return 'sin_token';
        }

        return $this->usuarioId($request) > 0 ? 'valido' : 'invalido';
    }

    private function usuarioId(Request $request): int
    {
        if (! $request->bearerToken()) {
            return 0;
        }

        return (int) ($request->user('sanctum')?->getKey() ?? 0);
    }

    private function texto(?string $valor, int $max): string
    {
        return mb_substr(trim((string) $valor), 0, $max);
    }
}
