<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'passenger_id',
    'line_id',
    'bus_id',
    'driver_id',
    'latitude',
    'longitude',
    'status',
    'expires_at',
])]
class WaitingRequest extends Model
{
    protected function casts(): array
    {
        return [
            'latitude' => 'float',
            'longitude' => 'float',
            'expires_at' => 'datetime',
        ];
    }

    public function line(): BelongsTo
    {
        return $this->belongsTo(BusLine::class, 'line_id');
    }

    public function passenger(): BelongsTo
    {
        return $this->belongsTo(User::class, 'passenger_id');
    }

    public function bus(): BelongsTo
    {
        return $this->belongsTo(Bus::class, 'bus_id');
    }

    public function driver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'driver_id');
    }

    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'line_id' => $this->line_id,
            'line_code' => $this->line?->code,
            'line_name' => $this->line?->name,
            'bus_id' => $this->bus_id,
            'driver_id' => $this->driver_id,
            'driver_name' => $this->driver?->name,
            'latitude' => $this->latitude,
            'longitude' => $this->longitude,
            'created_at' => $this->created_at?->toIso8601String(),
            'expires_at' => $this->expires_at?->toIso8601String(),
        ];
    }
}
