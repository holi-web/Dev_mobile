<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\WaitingRequest;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class WaitingRequestController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $driver = $request->user();
        $activeLineIds = Bus::query()
            ->where('driver_id', $driver->id)
            ->where('is_active', true)
            ->whereNotNull('latitude')
            ->whereNotNull('longitude')
            ->where('last_position_at', '>=', now()->subSeconds(90))
            ->pluck('line_id');

        $requests = WaitingRequest::query()
            ->whereIn('line_id', $activeLineIds)
            ->where('status', 'pending')
            ->where('expires_at', '>', now())
            ->where(fn ($query) => $query
                ->whereNull('driver_id')
                ->orWhere('driver_id', $driver->id))
            ->with(['line:id,code,name', 'driver:id,name'])
            ->oldest()
            ->get()
            ->map(fn (WaitingRequest $waitingRequest) => $waitingRequest->toApiArray());

        return response()->json([
            'data' => $requests->values()->all(),
            'count' => $requests->count(),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'line_id' => ['required', 'string', 'exists:bus_lines,id'],
            'bus_id' => ['nullable', 'string', 'exists:buses,id'],
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
        ]);

        // Signalement ciblé : le passager a choisi un chauffeur précis dans la liste.
        $targetBus = null;
        if (! empty($validated['bus_id'])) {
            $targetBus = Bus::query()->with('driver')->find($validated['bus_id']);

            if ($targetBus === null || $targetBus->line_id !== $validated['line_id']) {
                return response()->json([
                    'message' => 'Ce véhicule ne dessert pas la ligne choisie.',
                ], 422);
            }

            $isOnline = $targetBus->is_active
                && $targetBus->driver_id !== null
                && $targetBus->latitude !== null
                && $targetBus->longitude !== null
                && $targetBus->last_position_at !== null
                && $targetBus->last_position_at->gte(now()->subSeconds(90));

            $isDriverAvailable = $targetBus->driver !== null
                && $targetBus->driver->is_approved
                && ! $targetBus->driver->is_suspended;

            if (! $isOnline || ! $isDriverAvailable) {
                return response()->json([
                    'message' => 'Ce chauffeur ne partage plus sa position actuellement.',
                ], 422);
            }
        }

        $hasOnlineDriver = Bus::query()
            ->where('line_id', $validated['line_id'])
            ->where('is_active', true)
            ->whereNotNull('driver_id')
            ->whereNotNull('latitude')
            ->whereNotNull('longitude')
            ->where('last_position_at', '>=', now()->subSeconds(90))
            ->whereHas('driver', fn ($query) => $query
                ->where('is_approved', true)
                ->where('is_suspended', false))
            ->exists();

        if (! $hasOnlineDriver) {
            return response()->json([
                'message' => 'Aucun chauffeur de cette ligne ne partage sa position actuellement.',
            ], 422);
        }

        $passenger = $request->user();
        $waitingRequest = WaitingRequest::query()
            ->where('passenger_id', $passenger->id)
            ->where('status', 'pending')
            ->where('expires_at', '>', now())
            ->first();
        $isNew = $waitingRequest === null;
        $waitingRequest ??= new WaitingRequest;

        $waitingRequest->fill([
            'passenger_id' => $passenger->id,
            'line_id' => $validated['line_id'],
            'bus_id' => $targetBus?->id,
            'driver_id' => $targetBus?->driver_id,
            'latitude' => $validated['latitude'],
            'longitude' => $validated['longitude'],
            'status' => 'pending',
            'expires_at' => now()->addMinutes(10),
        ]);
        $waitingRequest->save();
        $waitingRequest->load(['line:id,code,name', 'driver:id,name']);

        $message = $targetBus === null
            ? 'Votre point d’attente a été transmis aux chauffeurs connectés de cette ligne.'
            : sprintf(
                'Votre présence a été signalée à %s (véhicule %s). Il vous voit sur sa carte pendant 10 minutes.',
                $targetBus->driver_name,
                $targetBus->plate,
            );

        return response()->json([
            'message' => $message,
            'data' => $waitingRequest->toApiArray(),
        ], $isNew ? 201 : 200);
    }
}
