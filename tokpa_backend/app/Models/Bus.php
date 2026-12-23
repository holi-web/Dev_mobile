<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'id',
    'plate',
    'line_id',
    'driver_id',
    'driver_name',
    'capacity',
    'seats_remaining',
    'current_point_index',
    'direction',
    'status',
    'latitude',
    'longitude',
    'is_active',
    'last_position_at',
])]
class Bus extends Model
{
    public $incrementing = false;

    protected $keyType = 'string';

    protected function casts(): array
    {
        return [
            'capacity' => 'integer',
            'seats_remaining' => 'integer',
            'current_point_index' => 'integer',
            'direction' => 'integer',
            'latitude' => 'float',
            'longitude' => 'float',
            'is_active' => 'boolean',
            'last_position_at' => 'datetime',
        ];
    }

    public function line(): BelongsTo
    {
        return $this->belongsTo(BusLine::class, 'line_id');
    }

    public function driver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'driver_id');
    }

    public function reservations(): HasMany
    {
        return $this->hasMany(Reservation::class, 'bus_id');
    }

    public static function statusFromSeats(int $seatsRemaining): string
    {
        if ($seatsRemaining <= 0) {
            return 'complet';
        }
        if ($seatsRemaining <= 3) {
            return 'presque_plein';
        }

        return 'disponible';
    }

    public static function defaultSeatsForStatus(string $status, int $capacity): int
    {
        return match ($status) {
            'complet' => 0,
            'presque_plein' => min(2, max(1, $capacity)),
            default => max(4, (int) round($capacity * 0.55)),
        };
    }

    public function syncStatusFromSeats(): void
    {
        $this->seats_remaining = max(0, min($this->capacity, $this->seats_remaining));
        $this->status = self::statusFromSeats($this->seats_remaining);
    }

    /**
     * Format JSON aligné directement avec TokpaBus.fromJson() de tokpa_live.
     */
    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'plate' => $this->plate,
            'line_id' => $this->line_id,
            'driver_id' => $this->driver_id,
            'driver_name' => $this->driver_name,
            'capacity' => $this->capacity,
            'seats_remaining' => $this->seats_remaining,
            'current_point_index' => $this->current_point_index,
            'direction' => $this->direction,
            'status' => $this->status,
            'latitude' => $this->latitude,
            'longitude' => $this->longitude,
            'is_active' => $this->is_active,
            'last_position_at' => $this->last_position_at?->toIso8601String(),
        ];
    }
}
