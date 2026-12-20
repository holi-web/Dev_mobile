<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\BusLine;
use App\Models\BusStop;
use App\Services\RoutingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class StopAndItineraryController extends Controller
{
    public function __construct(private readonly RoutingService $routingService) {}

    public function stops(Request $request): JsonResponse
    {
        $query = BusStop::query()->orderBy('name');

        if ($request->filled('line_id')) {
            $query->where('line_id', (string) $request->string('line_id'));
        }

        if ($request->filled('zone')) {
            $zone = mb_strtolower(trim((string) $request->string('zone')));
            $query->whereRaw('LOWER(zone) LIKE ?', ["%{$zone}%"]);
        }

        if ($request->filled('q')) {
            $term = mb_strtolower(trim((string) $request->string('q')));
            $query->where(function ($sub) use ($term) {
                $sub->whereRaw('LOWER(name) LIKE ?', ["%{$term}%"])
                    ->orWhereRaw('LOWER(zone) LIKE ?', ["%{$term}%"]);
            });
        }

        $stops = $query->get();

        if ($request->boolean('unique')) {
            $seen = [];
            $stops = $stops->filter(function (BusStop $stop) use (&$seen) {
                $key = $stop->canonical_key;
                if (isset($seen[$key])) {
                    return false;
                }
                $seen[$key] = true;

                return true;
            })->values();
        }

        return response()->json([
            'data' => $stops->map(fn (BusStop $s) => $s->toApiArray())->values()->all(),
            'count' => $stops->count(),
        ]);
    }

    public function nearest(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'lat' => ['required', 'numeric', 'between:-90,90'],
            'lng' => ['required', 'numeric', 'between:-180,180'],
            'line_id' => ['nullable', 'string', 'exists:bus_lines,id'],
        ]);

        $query = BusStop::with('line');
        if (! empty($validated['line_id'])) {
            $query->where('line_id', $validated['line_id']);
        }

        $stops = $query->get();
        if ($stops->isEmpty()) {
            return response()->json([
                'message' => 'Aucun arrêt disponible.',
            ], Response::HTTP_NOT_FOUND);
        }

        $bestStop = null;
        $bestMeters = INF;

        foreach ($stops as $stop) {
            $d = $this->routingService->distanceMeters(
                (float) $validated['lat'],
                (float) $validated['lng'],
                (float) $stop->latitude,
                (float) $stop->longitude,
            );
            if ($d < $bestMeters) {
                $bestMeters = $d;
                $bestStop = $stop;
            }
        }

        return response()->json([
            'data' => [
                'stop' => $bestStop->toApiArray(),
                'line' => $bestStop->line ? [
                    'id' => $bestStop->line->id,
                    'code' => $bestStop->line->code,
                    'name' => $bestStop->line->name,
                    'color_value' => $bestStop->line->color_value,
                ] : null,
                'distance_meters' => round($bestMeters, 1),
                'distance_label' => $bestMeters < 1000
                    ? round($bestMeters).' m'
                    : number_format($bestMeters / 1000, 1).' km',
            ],
        ]);
    }

    public function itineraries(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'origin_id' => ['required', 'string', 'exists:bus_stops,id'],
            'destination_id' => ['required', 'string', 'exists:bus_stops,id'],
        ]);

        $origin = BusStop::findOrFail($validated['origin_id']);
        $destination = BusStop::findOrFail($validated['destination_id']);

        if ($origin->canonical_key === $destination->canonical_key) {
            return response()->json([
                'message' => 'Choisissez deux arrêts différents.',
                'data' => [],
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $lines = BusLine::with('stops')->where('is_active', true)->get();
        $results = $this->routingService->findItineraries($lines, $origin, $destination);

        return response()->json([
            'data' => $results,
            'count' => count($results),
        ]);
    }

    public function emergencies(): JsonResponse
    {
        return response()->json([
            'country' => 'Bénin',
            'data' => [
                ['code' => 'police', 'label' => 'Police Républicaine (Urgence)', 'number' => '117'],
                ['code' => 'police_vert', 'label' => 'Secours Police (Numéro vert)', 'number' => '166'],
                ['code' => 'pompiers', 'label' => 'Sapeurs-Pompiers', 'number' => '118'],
                ['code' => 'samu', 'label' => 'SAMU Bénin', 'number' => '112'],
            ],
        ]);
    }
}
