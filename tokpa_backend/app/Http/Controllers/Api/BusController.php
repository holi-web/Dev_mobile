<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\BusLine;
use App\Models\BusStop;
use App\Services\RoutingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class BusController extends Controller
{
    public function __construct(private readonly RoutingService $routingService) {}

    public function index(Request $request): JsonResponse
    {
        $query = Bus::query()->with('line');

        if (! $request->boolean('include_inactive')) {
            $query->where('is_active', true);
        }

        if ($request->filled('line_id')) {
            $query->where('line_id', (string) $request->string('line_id'));
        }

        if ($request->filled('status')) {
            $query->where('status', (string) $request->string('status'));
        }

        if ($request->boolean('online_only')) {
            $query
                ->whereNotNull('driver_id')
                ->whereNotNull('latitude')
                ->whereNotNull('longitude')
                ->where('last_position_at', '>=', now()->subSeconds(90))
                ->whereHas('driver', fn ($driver) => $driver
                    ->where('is_approved', true)
                    ->where('is_suspended', false));
        }

        $targetStop = $request->filled('target_stop_id')
            ? BusStop::find((string) $request->string('target_stop_id'))
            : null;

        $buses = $query->orderBy('line_id')->orderBy('plate')->get()->map(function (Bus $bus) use ($targetStop) {
            $data = $bus->toApiArray();
            if ($targetStop && $bus->line && $targetStop->line_id === $bus->line_id) {
                $data['eta_minutes'] = $this->routingService->estimateBusEtaMinutes($bus, $bus->line, $targetStop);
            }

            return $data;
        });

        return response()->json([
            'data' => $buses->values()->all(),
            'count' => $buses->count(),
        ]);
    }

    public function show(string $busId): JsonResponse
    {
        $bus = Bus::with('line.stops')->findOrFail($busId);
        $data = $bus->toApiArray();

        if ($bus->line && $bus->line->stops->isNotEmpty()) {
            $data['etas'] = $bus->line->stops->map(fn (BusStop $stop) => [
                'stop_id' => $stop->id,
                'stop_name' => $stop->name,
                'eta_minutes' => $this->routingService->estimateBusEtaMinutes($bus, $bus->line, $stop),
            ])->values()->all();
        }

        return response()->json(['data' => $data]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'plate' => ['required', 'string', 'max:32', 'unique:buses,plate'],
            'line_id' => ['required', 'string', 'exists:bus_lines,id'],
            'driver_name' => ['nullable', 'string', 'max:120'],
            'capacity' => ['nullable', 'integer', 'min:4', 'max:80'],
            'status' => ['nullable', 'in:disponible,presque_plein,complet'],
            'seats_remaining' => ['nullable', 'integer', 'min:0', 'max:80'],
            'direction' => ['nullable', 'in:1,-1'],
            'current_point_index' => ['nullable', 'integer', 'min:0'],
        ]);

        $capacity = $validated['capacity'] ?? 18;
        $status = $validated['status'] ?? 'disponible';
        $seats = array_key_exists('seats_remaining', $validated)
            ? min($capacity, (int) $validated['seats_remaining'])
            : Bus::defaultSeatsForStatus($status, $capacity);

        $line = BusLine::findOrFail($validated['line_id']);
        $maxIdx = max(0, count($line->route_points ?? []) - 1);
        $pointIdx = min($maxIdx, (int) ($validated['current_point_index'] ?? 0));

        $bus = Bus::create([
            'id' => 'b_'.now()->getTimestampMs(),
            'plate' => mb_strtoupper(trim($validated['plate'])),
            'line_id' => $line->id,
            'driver_id' => $request->user()?->role === 'driver' ? $request->user()->id : null,
            'driver_name' => trim($validated['driver_name'] ?? 'Chauffeur vérifié') ?: 'Chauffeur vérifié',
            'capacity' => $capacity,
            'seats_remaining' => $seats,
            'current_point_index' => $pointIdx,
            'direction' => (int) ($validated['direction'] ?? 1),
            'status' => Bus::statusFromSeats($seats),
            'is_active' => true,
            'last_position_at' => now(),
        ]);

        return response()->json([
            'message' => "Tokpa-Tokpa {$bus->plate} mis en service sur {$line->code}.",
            'data' => $bus->toApiArray(),
        ], Response::HTTP_CREATED);
    }

    public function update(Request $request, string $busId): JsonResponse
    {
        $bus = Bus::findOrFail($busId);

        $validated = $request->validate([
            'plate' => ['sometimes', 'string', 'max:32', 'unique:buses,plate,'.$bus->id.',id'],
            'line_id' => ['sometimes', 'string', 'exists:bus_lines,id'],
            'driver_name' => ['sometimes', 'string', 'max:120'],
            'capacity' => ['sometimes', 'integer', 'min:4', 'max:80'],
            'seats_remaining' => ['sometimes', 'integer', 'min:0', 'max:80'],
            'status' => ['sometimes', 'in:disponible,presque_plein,complet'],
            'direction' => ['sometimes', 'in:1,-1'],
            'is_active' => ['sometimes', 'boolean'],
        ]);

        if (isset($validated['plate'])) {
            $bus->plate = mb_strtoupper(trim($validated['plate']));
        }
        if (isset($validated['line_id'])) {
            $bus->line_id = $validated['line_id'];
        }
        if (isset($validated['driver_name'])) {
            $bus->driver_name = trim($validated['driver_name']);
        }
        if (isset($validated['capacity'])) {
            $bus->capacity = (int) $validated['capacity'];
        }
        if (isset($validated['direction'])) {
            $bus->direction = (int) $validated['direction'];
        }
        if (array_key_exists('is_active', $validated)) {
            $bus->is_active = (bool) $validated['is_active'];
        }

        if (array_key_exists('seats_remaining', $validated)) {
            $bus->seats_remaining = (int) $validated['seats_remaining'];
            $bus->syncStatusFromSeats();
        } elseif (isset($validated['status'])) {
            $bus->status = $validated['status'];
            $bus->seats_remaining = Bus::defaultSeatsForStatus($validated['status'], $bus->capacity);
        } else {
            $bus->syncStatusFromSeats();
        }

        $bus->save();

        return response()->json([
            'message' => "Véhicule {$bus->plate} mis à jour.",
            'data' => $bus->toApiArray(),
        ]);
    }

    public function updateLocation(Request $request, string $busId): JsonResponse
    {
        $bus = Bus::with('line')->findOrFail($busId);

        if (
            $request->user()?->role === 'driver'
            && (int) $bus->driver_id !== (int) $request->user()->id
        ) {
            return response()->json([
                'message' => 'Vous ne pouvez mettre à jour que la position de votre véhicule.',
            ], Response::HTTP_FORBIDDEN);
        }

        $validated = $request->validate([
            'current_point_index' => ['nullable', 'integer', 'min:0'],
            'direction' => ['nullable', 'in:1,-1'],
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
        ]);

        $pts = $bus->line?->route_points ?? [];
        if (isset($validated['direction'])) {
            $bus->direction = (int) $validated['direction'];
        }

        if (isset($validated['latitude'], $validated['longitude'])) {
            $bus->latitude = (float) $validated['latitude'];
            $bus->longitude = (float) $validated['longitude'];
            if ($pts !== []) {
                $bus->current_point_index = $this->routingService->nearestPointIndex(
                    $pts,
                    (float) $validated['latitude'],
                    (float) $validated['longitude'],
                );
            }
        } elseif (array_key_exists('current_point_index', $validated)) {
            $maxIdx = max(0, count($pts) - 1);
            $bus->current_point_index = min($maxIdx, (int) $validated['current_point_index']);
        }

        $bus->last_position_at = now();
        $bus->save();

        return response()->json([
            'message' => 'Position mise à jour.',
            'data' => $bus->toApiArray(),
        ]);
    }

    public function advance(string $busId): JsonResponse
    {
        $bus = Bus::with('line')->findOrFail($busId);
        $pts = $bus->line?->route_points ?? [];
        $count = count($pts);

        if ($count >= 2) {
            $next = $bus->current_point_index + $bus->direction;
            if ($next >= $count) {
                $bus->direction = -1;
                $next = $count - 2;
            } elseif ($next < 0) {
                $bus->direction = 1;
                $next = 1;
            }
            $bus->current_point_index = max(0, min($count - 1, $next));
            $bus->latitude = (float) $pts[$bus->current_point_index]['latitude'];
            $bus->longitude = (float) $pts[$bus->current_point_index]['longitude'];
            $bus->last_position_at = now();
            $bus->save();
        }

        return response()->json([
            'data' => $bus->toApiArray(),
        ]);
    }

    public function destroy(string $busId): JsonResponse
    {
        if (Bus::where('is_active', true)->count() <= 1) {
            return response()->json([
                'message' => 'Impossible de retirer le dernier Tokpa-Tokpa actif du réseau.',
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $bus = Bus::findOrFail($busId);
        $plate = $bus->plate;
        $bus->delete();

        return response()->json([
            'message' => "Tokpa-Tokpa {$plate} retiré du réseau.",
        ]);
    }
}
