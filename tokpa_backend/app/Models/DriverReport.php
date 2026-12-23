<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'reporter_id',
    'driver_id',
    'bus_id',
    'category',
    'description',
    'status',
    'priority',
    'admin_note',
])]
class DriverReport extends Model
{
    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reporter_id');
    }

    public function driver(): BelongsTo
    {
        return $this->belongsTo(User::class, 'driver_id');
    }

    public function bus(): BelongsTo
    {
        return $this->belongsTo(Bus::class, 'bus_id');
    }

    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'category' => $this->category,
            'description' => $this->description,
            'status' => $this->status,
            'priority' => $this->priority,
            'admin_note' => $this->admin_note,
            'created_at' => $this->created_at?->toIso8601String(),
            'reporter' => $this->relationLoaded('reporter') && $this->reporter
                ? [
                    'id' => $this->reporter->id,
                    'name' => $this->reporter->name,
                ]
                : null,
            'driver' => $this->relationLoaded('driver') && $this->driver
                ? [
                    'id' => $this->driver->id,
                    'name' => $this->driver->name,
                    'is_suspended' => (bool) $this->driver->is_suspended,
                ]
                : null,
            'bus' => $this->relationLoaded('bus') && $this->bus
                ? [
                    'id' => $this->bus->id,
                    'plate' => $this->bus->plate,
                    'line_id' => $this->bus->line_id,
                ]
                : null,
        ];
    }
}
