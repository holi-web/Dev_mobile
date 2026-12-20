<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Bus;
use App\Models\BusStop;
use App\Models\Reservation;
use App\Models\User;
use App\Services\RoutingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\Response;

class ReservationController extends Controller
{
    public function __construct(private readonly RoutingService $routingService) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $query = Reservation::with(['line', 'bus', 'originStop', 'destinationStop'])->latest();

        if (! $user->isDriverOrAdmin()) {
            $query->where('user_id', $user->id);
        } elseif ($request->filled('line_id')) {
            $query->where('line_id', (string) $request->string('line_id'));
        }

        if ($request->filled('status')) {
            $query->where('status', (string) $request->string('status'));
        }

        $items = $query->limit(50)->get()->map(fn (Reservation $r) => $r->toApiArray());

        return response()->json([
            'data' => $items->values()->all(),
            'count' => $items->count(),
        ]);
    }

    public function show(Request $request, string $code): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $reservation = Reservation::with(['line', 'bus', 'originStop', 'destinationStop'])
            ->where('code', $code)
            ->firstOrFail();

        if (! $user->isDriverOrAdmin() && $reservation->user_id !== $user->id) {
            return response()->json([
                'message' => 'Accès refusé à ce billet.',
            ], Response::HTTP_FORBIDDEN);
        }

        return response()->json([
            'data' => $reservation->toApiArray(),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $validated = $request->validate([
            'bus_id' => ['required', 'string', 'exists:buses,id'],
            'origin_stop_id' => ['required', 'string', 'exists:bus_stops,id'],
            'destination_stop_id' => ['required', 'string', 'exists:bus_stops,id'],
            'seats' => ['required', 'integer', 'min:1', 'max:4'],
            'payment_method' => ['required', 'in:especes,mtn_momo,moov_money,celtiis_cash'],
            'passenger_name' => ['nullable', 'string', 'max:120'],
            'passenger_phone' => ['nullable', 'string', 'max:30'],
        ]);

        if ($validated['origin_stop_id'] === $validated['destination_stop_id']) {
            return response()->json([
                'message' => 'Choisissez deux arrêts différents.',
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $origin = BusStop::findOrFail($validated['origin_stop_id']);
        $destination = BusStop::findOrFail($validated['destination_stop_id']);

        $result = DB::transaction(function () use ($validated, $origin, $destination, $user) {
            $bus = Bus::with('line.stops')
                ->where('id', $validated['bus_id'])
                ->lockForUpdate()
                ->firstOrFail();

            if (! $bus->is_active) {
                return ['error' => 'Ce Tokpa-Tokpa n\'est plus en service.', 'status' => Response::HTTP_UNPROCESSABLE_ENTITY];
            }

            if ($bus->seats_remaining < $validated['seats']) {
                return [
                    'error' => "Plus assez de places disponibles ({$bus->seats_remaining} restante(s)).",
                    'status' => Response::HTTP_CONFLICT,
                ];
            }

            if ($origin->line_id !== $bus->line_id || $destination->line_id !== $bus->line_id) {
                return [
                    'error' => 'Les arrêts choisis doivent appartenir à la ligne du véhicule.',
                    'status' => Response::HTTP_UNPROCESSABLE_ENTITY,
                ];
            }

            $unitFare = $this->routingService->fareBetweenStops($bus->line, $origin, $destination);
            $seats = (int) $validated['seats'];

            $bus->seats_remaining -= $seats;
            $bus->syncStatusFromSeats();
            $bus->save();

            do {
                $code = 'TK-'.strtoupper(Str::random(6));
            } while (Reservation::where('code', $code)->exists());

            $reservation = Reservation::create([
                'code' => $code,
                'user_id' => $user->id,
                'passenger_name' => $validated['passenger_name'] ?? $user->name,
                'passenger_phone' => $validated['passenger_phone'] ?? $user->phone,
                'bus_id' => $bus->id,
                'line_id' => $bus->line_id,
                'origin_stop_id' => $origin->id,
                'destination_stop_id' => $destination->id,
                'seats' => $seats,
                'unit_fare_fcfa' => $unitFare,
                'total_fare_fcfa' => $unitFare * $seats,
                'payment_method' => $validated['payment_method'],
                'payment_status' => $validated['payment_method'] === 'especes' ? 'en_attente' : 'simule',
                'status' => 'confirmee',
            ]);

            return ['reservation' => $reservation];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        $reservation = $result['reservation']->load(['line', 'bus', 'originStop', 'destinationStop']);

        return response()->json([
            'message' => "Billet {$reservation->code} réservé avec succès.",
            'data' => $reservation->toApiArray(),
        ], Response::HTTP_CREATED);
    }

    public function board(string $code): JsonResponse
    {
        $reservation = Reservation::where('code', $code)->firstOrFail();

        if ($reservation->status === 'annulee') {
            return response()->json([
                'message' => 'Ce billet a été annulé.',
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $reservation->update([
            'status' => 'embarquee',
            'payment_status' => $reservation->payment_method === 'especes' ? 'paye' : $reservation->payment_status,
            'boarded_at' => now(),
        ]);

        return response()->json([
            'message' => "Embarquement validé pour {$reservation->code}.",
            'data' => $reservation->load(['line', 'bus', 'originStop', 'destinationStop'])->toApiArray(),
        ]);
    }

    public function cancel(Request $request, string $code): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $result = DB::transaction(function () use ($code, $user) {
            $reservation = Reservation::where('code', $code)
                ->lockForUpdate()
                ->firstOrFail();

            if ($user->role !== 'admin' && $reservation->user_id !== $user->id) {
                return ['error' => 'Accès refusé à ce billet.', 'status' => Response::HTTP_FORBIDDEN];
            }

            if ($reservation->status !== 'confirmee') {
                return ['error' => 'Seul un billet confirmé non embarqué peut être annulé.', 'status' => Response::HTTP_UNPROCESSABLE_ENTITY];
            }

            $bus = Bus::where('id', $reservation->bus_id)->lockForUpdate()->first();
            if ($bus) {
                $bus->seats_remaining += $reservation->seats;
                $bus->syncStatusFromSeats();
                $bus->save();
            }

            $reservation->update([
                'status' => 'annulee',
                'payment_status' => 'annule',
            ]);

            return ['reservation' => $reservation];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        $reservation = $result['reservation']->load(['line', 'bus', 'originStop', 'destinationStop']);

        return response()->json([
            'message' => "Billet {$reservation->code} annulé et places libérées.",
            'data' => $reservation->toApiArray(),
        ]);
    }
}
