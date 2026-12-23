<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureUserRole
{
    /**
     * Vérifie que l'utilisateur authentifié possède l'un des rôles autorisés.
     */
    public function handle(Request $request, Closure $next, string ...$roles): Response
    {
        $user = $request->user();

        if (! $user) {
            return response()->json([
                'message' => 'Authentification requise.',
            ], Response::HTTP_UNAUTHORIZED);
        }

        if ($roles !== [] && ! in_array($user->role, $roles, true)) {
            return response()->json([
                'message' => 'Accès refusé pour ce rôle.',
            ], Response::HTTP_FORBIDDEN);
        }

        if ($user->role === 'driver' && ! $user->is_approved) {
            return response()->json([
                'message' => 'Votre inscription chauffeur est en attente de validation.',
            ], Response::HTTP_FORBIDDEN);
        }

        if ($user->role === 'driver' && $user->is_suspended) {
            return response()->json([
                'message' => 'Votre compte chauffeur est suspendu.',
            ], Response::HTTP_FORBIDDEN);
        }

        return $next($request);
    }
}
