<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\DriverReport;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpFoundation\Response;

class AdminController extends Controller
{
    public function reports(Request $request): JsonResponse
    {
        $query = DriverReport::with(['reporter:id,name', 'driver:id,name,is_suspended', 'bus:id,plate,line_id'])
            ->latest();

        if ($request->filled('status')) {
            $query->where('status', (string) $request->string('status'));
        }

        $reports = $query->limit(100)->get()->map(
            fn (DriverReport $report) => $report->toApiArray(),
        );

        return response()->json([
            'data' => $reports->values()->all(),
            'count' => $reports->count(),
        ]);
    }

    public function updateReport(Request $request, int $reportId): JsonResponse
    {
        $report = DriverReport::findOrFail($reportId);

        $validated = $request->validate([
            'status' => ['required', 'in:in_progress,resolved,dismissed'],
            'admin_note' => ['nullable', 'string', 'max:2000'],
        ]);

        $report->update([
            'status' => $validated['status'],
            'admin_note' => $validated['admin_note'] ?? $report->admin_note,
        ]);

        return response()->json([
            'message' => 'Signalement mis à jour.',
            'data' => $report->load([
                'reporter:id,name',
                'driver:id,name,is_suspended',
                'bus:id,plate,line_id',
            ])->toApiArray(),
        ]);
    }

    public function drivers(): JsonResponse
    {
        $drivers = User::query()
            ->where('role', 'driver')
            ->withCount(['buses as active_buses_count' => fn ($query) => $query->where('is_active', true)])
            ->with('buses:id,plate,line_id,driver_id,is_active')
            ->orderBy('name')
            ->get(['id', 'name', 'email', 'phone', 'is_suspended', 'is_approved', 'created_at'])
            ->map(fn (User $driver) => [
                'id' => $driver->id,
                'name' => $driver->name,
                'email' => $driver->email,
                'phone' => $driver->phone,
                'is_suspended' => (bool) $driver->is_suspended,
                'is_approved' => (bool) $driver->is_approved,
                'active_buses_count' => (int) $driver->active_buses_count,
                'vehicles' => $driver->buses->map(fn (Bus $bus) => [
                    'plate' => $bus->plate,
                    'line_id' => $bus->line_id,
                    'is_active' => (bool) $bus->is_active,
                ])->values()->all(),
                'created_at' => $driver->created_at?->toIso8601String(),
            ]);

        return response()->json([
            'data' => $drivers->values()->all(),
            'count' => $drivers->count(),
        ]);
    }

    public function approveDriver(int $driverId): JsonResponse
    {
        $driver = User::query()
            ->where('role', 'driver')
            ->findOrFail($driverId);

        DB::transaction(function () use ($driver): void {
            $driver = User::query()->lockForUpdate()->findOrFail($driver->id);
            $driver->is_approved = true;
            $driver->save();
            $driver->buses()->update(['is_active' => true]);
        });

        return response()->json([
            'message' => "Compte chauffeur {$driver->name} approuvé.",
            'data' => [
                'id' => $driver->id,
                'name' => $driver->name,
                'email' => $driver->email,
                'phone' => $driver->phone,
                'is_suspended' => (bool) $driver->is_suspended,
                'is_approved' => true,
                'active_buses_count' => $driver->buses()->where('is_active', true)->count(),
                'vehicles' => $driver->buses()->get(['plate', 'line_id', 'is_active'])
                    ->map(fn (Bus $bus) => [
                        'plate' => $bus->plate,
                        'line_id' => $bus->line_id,
                        'is_active' => (bool) $bus->is_active,
                    ])->values()->all(),
            ],
        ]);
    }

    public function setDriverSuspension(Request $request, int $driverId): JsonResponse
    {
        $validated = $request->validate([
            'is_suspended' => ['required', 'boolean'],
            'reason' => ['nullable', 'string', 'max:500'],
        ]);

        $driver = User::query()
            ->where('role', 'driver')
            ->findOrFail($driverId);

        $driver->is_suspended = (bool) $validated['is_suspended'];
        $driver->save();

        if ($driver->is_suspended) {
            Bus::where('driver_id', $driver->id)->update(['is_active' => false]);
        }

        return response()->json([
            'message' => $driver->is_suspended
                ? "Compte chauffeur {$driver->name} suspendu."
                : "Compte chauffeur {$driver->name} réactivé.",
            'data' => [
                'id' => $driver->id,
                'name' => $driver->name,
                'is_suspended' => (bool) $driver->is_suspended,
                'is_approved' => (bool) $driver->is_approved,
            ],
        ]);
    }
}
