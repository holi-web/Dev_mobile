<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\DriverReport;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class DriverReportController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'bus_id' => ['required', 'string', 'exists:buses,id'],
            'category' => ['required', 'in:dangerous_driving,missed_stop,inappropriate_behavior,overcharging,other'],
            'description' => ['required', 'string', 'min:10', 'max:2000'],
        ]);

        $bus = Bus::with('driver')->findOrFail($validated['bus_id']);
        if (! $bus->driver || $bus->driver->role !== 'driver') {
            return response()->json([
                'message' => 'Aucun chauffeur associé à ce véhicule.',
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $report = DriverReport::create([
            'reporter_id' => $request->user()->id,
            'driver_id' => $bus->driver_id,
            'bus_id' => $bus->id,
            'category' => $validated['category'],
            'description' => trim($validated['description']),
            'status' => 'open',
            'priority' => $validated['category'] === 'dangerous_driving' ? 'high' : 'normal',
        ]);

        return response()->json([
            'message' => 'Signalement transmis à l’équipe de supervision.',
            'data' => $report->load([
                'reporter:id,name',
                'driver:id,name,is_suspended',
                'bus:id,plate,line_id',
            ])->toApiArray(),
        ], Response::HTTP_CREATED);
    }
}
