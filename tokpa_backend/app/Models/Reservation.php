<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'code',
    'user_id',
    'passenger_name',
    'passenger_phone',
    'bus_id',
    'line_id',
    'origin_stop_id',
    'destination_stop_id',
    'seats',
    'unit_fare_fcfa',
    'total_fare_fcfa',
    'payment_method',
    'payment_status',
    'status',
    'boarded_at',
])]
class Reservation extends Model
{
    protected function casts(): array
    {
        return [
            'seats' => 'integer',
            'unit_fare_fcfa' => 'integer',
            'total_fare_fcfa' => 'integer',
            'boarded_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function bus(): BelongsTo
    {
        return $this->belongsTo(Bus::class, 'bus_id');
    }

    public function line(): BelongsTo
    {
        return $this->belongsTo(BusLine::class, 'line_id');
    }

    public function originStop(): BelongsTo
    {
        return $this->belongsTo(BusStop::class, 'origin_stop_id');
    }

    public function destinationStop(): BelongsTo
    {
        return $this->belongsTo(BusStop::class, 'destination_stop_id');
    }

    public function toApiArray(): array
    {
        return [
            'code' => $this->code,
            'status' => $this->status,
            'seats' => $this->seats,
            'unit_fare_fcfa' => $this->unit_fare_fcfa,
            'total_fare_fcfa' => $this->total_fare_fcfa,
            'payment_method' => $this->payment_method,
            'payment_status' => $this->payment_status,
            'passenger_name' => $this->passenger_name,
            'passenger_phone' => $this->passenger_phone,
            'line' => $this->relationLoaded('line') && $this->line
                ? [
                    'id' => $this->line->id,
                    'code' => $this->line->code,
                    'name' => $this->line->name,
                    'color_value' => $this->line->color_value,
                ]
                : ['id' => $this->line_id],
            'bus' => $this->relationLoaded('bus') && $this->bus
                ? [
                    'id' => $this->bus->id,
                    'plate' => $this->bus->plate,
                    'driver_name' => $this->bus->driver_name,
                ]
                : ['id' => $this->bus_id],
            'origin' => $this->relationLoaded('originStop') && $this->originStop
                ? $this->originStop->toApiArray()
                : ['id' => $this->origin_stop_id],
            'destination' => $this->relationLoaded('destinationStop') && $this->destinationStop
                ? $this->destinationStop->toApiArray()
                : ['id' => $this->destination_stop_id],
            'boarded_at' => $this->boarded_at?->toIso8601String(),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
