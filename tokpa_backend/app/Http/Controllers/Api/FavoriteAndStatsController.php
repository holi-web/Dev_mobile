<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\BusLine;
use App\Models\Reservation;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class FavoriteAndStatsController extends Controller
{
    public function favorites(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $lines = $user->favoriteLines()
            ->with(['stops', 'buses' => fn ($q) => $q->where('is_active', true)])
            ->orderBy('code')
            ->get()
            ->map(fn (BusLine $l) => $l->toApiArray());

        return response()->json([
            'data' => $lines->values()->all(),
            'count' => $lines->count(),
        ]);
    }

    public function addFavorite(Request $request, string $lineId): JsonResponse
    {
        $line = BusLine::findOrFail($lineId);
        /** @var User $user */
        $user = $request->user();

        $user->favoriteLines()->syncWithoutDetaching([$line->id]);

        return response()->json([
            'message' => "Ligne {$line->code} ajoutée aux favoris.",
            'line_id' => $line->id,
        ]);
    }

    public function removeFavorite(Request $request, string $lineId): JsonResponse
    {
        $line = BusLine::findOrFail($lineId);
        /** @var User $user */
        $user = $request->user();

        $user->favoriteLines()->detach($line->id);

        return response()->json([
            'message' => "Ligne {$line->code} retirée des favoris.",
            'line_id' => $line->id,
        ]);
    }

    public function overview(): JsonResponse
    {
        $activeBuses = Bus::where('is_active', true)->get();

        return response()->json([
            'data' => [
                'lines_count' => BusLine::where('is_active', true)->count(),
                'buses_active_count' => $activeBuses->count(),
                'buses_available_count' => $activeBuses->where('status', 'disponible')->count(),
                'buses_almost_full_count' => $activeBuses->where('status', 'presque_plein')->count(),
                'buses_full_count' => $activeBuses->where('status', 'complet')->count(),
                'reservations_total_count' => Reservation::count(),
                'reservations_today_count' => Reservation::whereDate('created_at', today())->count(),
                'revenue_simulated_fcfa' => (int) Reservation::where('status', '!=', 'annulee')->sum('total_fare_fcfa'),
                'delayed_lines' => BusLine::where('traffic_level', '!=', 'fluide')
                    ->get(['id', 'code', 'name', 'traffic_level']),
            ],
        ]);
    }
}
