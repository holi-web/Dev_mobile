<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\BusLine;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\Response;

class AuthController extends Controller
{
    public function register(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email', 'max:190', 'unique:users,email'],
            'phone' => ['nullable', 'string', 'max:30', 'unique:users,phone'],
            'password' => ['required', 'string', 'min:6', 'confirmed'],
        ]);

        // Par sécurité, toute inscription publique reçoit le rôle 'passenger'.
        $user = User::create([
            'name' => $validated['name'],
            'email' => $validated['email'],
            'phone' => $validated['phone'] ?? null,
            'password' => $validated['password'],
            'role' => 'passenger',
        ]);

        $token = $user->createToken('tokpa-api')->plainTextToken;

        return response()->json([
            'message' => 'Compte créé avec succès.',
            'token' => $token,
            'user' => $this->formatUser($user),
        ], Response::HTTP_CREATED);
    }

    public function registerDriver(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email', 'max:190', 'unique:users,email'],
            'phone' => ['nullable', 'string', 'max:30', 'unique:users,phone'],
            'password' => ['required', 'string', 'min:6', 'confirmed'],
            'plate' => ['required', 'string', 'max:32', 'unique:buses,plate'],
            'line_id' => ['required', 'string', 'exists:bus_lines,id'],
        ]);

        [$driver, $bus] = DB::transaction(function () use ($validated): array {
            $driver = User::create([
                'name' => $validated['name'],
                'email' => $validated['email'],
                'phone' => $validated['phone'] ?? null,
                'password' => $validated['password'],
                'role' => 'driver',
                'is_approved' => false,
            ]);

            $line = BusLine::findOrFail($validated['line_id']);
            $bus = Bus::create([
                'id' => 'b_driver_'.Str::uuid(),
                'plate' => mb_strtoupper(trim($validated['plate'])),
                'line_id' => $line->id,
                'driver_id' => $driver->id,
                'driver_name' => $driver->name,
                'is_active' => false,
            ]);

            return [$driver, $bus];
        });

        return response()->json([
            'message' => 'Demande reçue. Le compte sera activé après validation par un administrateur.',
            'data' => [
                'user' => $this->formatUser($driver),
                'vehicle' => [
                    'id' => $bus->id,
                    'plate' => $bus->plate,
                    'line_id' => $bus->line_id,
                    'is_active' => $bus->is_active,
                ],
            ],
        ], Response::HTTP_CREATED);
    }

    public function login(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'login' => ['nullable', 'string'],
            'email' => ['nullable', 'string'],
            'phone' => ['nullable', 'string'],
            'password' => ['required', 'string'],
        ]);

        $identifier = $validated['login'] ?? $validated['email'] ?? $validated['phone'] ?? null;
        if (! $identifier) {
            return response()->json([
                'message' => 'Veuillez fournir un email ou un numéro de téléphone.',
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $user = User::where('email', $identifier)
            ->orWhere('phone', $identifier)
            ->first();

        if (! $user || ! Hash::check($validated['password'], $user->password)) {
            return response()->json([
                'message' => 'Identifiants invalides.',
            ], Response::HTTP_UNAUTHORIZED);
        }

        if ($user->role === 'driver' && ! $user->is_approved) {
            return response()->json([
                'message' => 'Votre inscription chauffeur est en attente de validation par un administrateur.',
            ], Response::HTTP_FORBIDDEN);
        }

        $token = $user->createToken('tokpa-api')->plainTextToken;

        return response()->json([
            'message' => 'Connexion réussie.',
            'token' => $token,
            'user' => $this->formatUser($user),
        ]);
    }

    public function me(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        return response()->json([
            'user' => $this->formatUser($user),
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()?->currentAccessToken()?->delete();

        return response()->json([
            'message' => 'Déconnexion réussie.',
        ]);
    }

    private function formatUser(User $user): array
    {
        return [
            'id' => $user->id,
            'name' => $user->name,
            'email' => $user->email,
            'phone' => $user->phone,
            'role' => $user->role,
            'is_suspended' => (bool) $user->is_suspended,
            'is_approved' => (bool) $user->is_approved,
            'created_at' => $user->created_at?->toIso8601String(),
        ];
    }
}
