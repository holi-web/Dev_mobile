<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\BusLine;
use App\Models\TrafficReport;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class BusLineController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $query = BusLine::query()
            ->with(['stops', 'buses' => fn ($q) => $q->where('is_active', true)])
            ->where('is_active', true)
            ->orderBy('code');

        if ($request->filled('traffic_level')) {
            $query->where('traffic_level', (string) $request->string('traffic_level'));
        }

        if ($request->filled('q')) {
            $term = mb_strtolower(trim((string) $request->string('q')));
            $query->where(function ($sub) use ($term) {
                $sub->whereRaw('LOWER(code) LIKE ?', ["%{$term}%"])
                    ->orWhereRaw('LOWER(name) LIKE ?', ["%{$term}%"])
                    ->orWhereRaw('LOWER(corridor) LIKE ?', ["%{$term}%"])
                    ->orWhereHas('stops', function ($stopQ) use ($term) {
                        $stopQ->whereRaw('LOWER(name) LIKE ?', ["%{$term}%"])
                            ->orWhereRaw('LOWER(zone) LIKE ?', ["%{$term}%"]);
                    });
            });
        }

        $lines = $query->get()->map(fn (BusLine $l) => $l->toApiArray());

        return response()->json([
            'data' => $lines->values()->all(),
            'count' => $lines->count(),
        ]);
    }

    public function show(string $lineId): JsonResponse
    {
        $line = BusLine::with(['stops', 'buses' => fn ($q) => $q->where('is_active', true)])
            ->findOrFail($lineId);

        $data = $line->toApiArray();
        $data['buses'] = $line->buses->map(fn ($b) => $b->toApiArray())->values()->all();

        return response()->json(['data' => $data]);
    }

    public function traffic(string $lineId): JsonResponse
    {
        $line = BusLine::findOrFail($lineId);
        $reports = $line->trafficReports()
            ->with('user:id,name')
            ->limit(15)
            ->get()
            ->map(fn (TrafficReport $r) => $r->toApiArray());

        return response()->json([
            'line_id' => $line->id,
            'traffic_level' => $line->traffic_level,
            'delay_factor' => $line->trafficDelayFactor(),
            'traffic_updated_at' => $line->traffic_updated_at?->toIso8601String(),
            'reports' => $reports->values()->all(),
        ]);
    }

    public function reportTraffic(Request $request, string $lineId): JsonResponse
    {
        $line = BusLine::findOrFail($lineId);

        $validated = $request->validate([
            'level' => ['required', 'in:fluide,ralenti,bouchon'],
            'note' => ['nullable', 'string', 'max:255'],
        ]);

        $report = TrafficReport::create([
            'line_id' => $line->id,
            'user_id' => $request->user()?->id,
            'level' => $validated['level'],
            'note' => $validated['note'] ?? null,
        ]);

        $line->update([
            'traffic_level' => $validated['level'],
            'traffic_updated_at' => now(),
        ]);

        return response()->json([
            'message' => "Trafic de {$line->code} mis à jour : {$validated['level']}.",
            'line_id' => $line->id,
            'traffic_level' => $line->traffic_level,
            'delay_factor' => $line->trafficDelayFactor(),
            'report' => $report->load('user:id,name')->toApiArray(),
        ]);
    }
}
