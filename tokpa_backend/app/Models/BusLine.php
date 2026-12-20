<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'id',
    'code',
    'name',
    'corridor',
    'fare_fcfa',
    'color_value',
    'next_departure',
    'frequency_minutes',
    'estimated_minutes',
    'operating_hours',
    'traffic_level',
    'traffic_updated_at',
    'route_points',
    'is_active',
])]
class BusLine extends Model
{
    public $incrementing = false;

    protected $keyType = 'string';

    protected function casts(): array
    {
        return [
            'fare_fcfa' => 'integer',
            'color_value' => 'integer',
            'frequency_minutes' => 'integer',
            'estimated_minutes' => 'integer',
            'route_points' => 'array',
            'is_active' => 'boolean',
            'traffic_updated_at' => 'datetime',
        ];
    }

    public function stops(): HasMany
    {
        return $this->hasMany(BusStop::class, 'line_id')->orderBy('stop_order');
    }

    public function buses(): HasMany
    {
        return $this->hasMany(Bus::class, 'line_id');
    }

    public function reservations(): HasMany
    {
        return $this->hasMany(Reservation::class, 'line_id');
    }

    public function trafficReports(): HasMany
    {
        return $this->hasMany(TrafficReport::class, 'line_id')->latest();
    }

    public function trafficDelayFactor(): float
    {
        return match ($this->traffic_level) {
            'ralenti' => 1.35,
            'bouchon' => 1.75,
            default => 1.0,
        };
    }

    /**
     * Format JSON aligné directement avec BusLine.fromJson() de tokpa_live.
     */
    public function toApiArray(bool $includeRelations = true): array
    {
        $data = [
            'id' => $this->id,
            'code' => $this->code,
            'name' => $this->name,
            'corridor' => $this->corridor,
            'fare_fcfa' => $this->fare_fcfa,
            'color_value' => $this->color_value,
            'next_departure' => $this->next_departure,
            'frequency_minutes' => $this->frequency_minutes,
            'estimated_minutes' => $this->estimated_minutes,
            'adjusted_minutes' => (int) ceil($this->estimated_minutes * $this->trafficDelayFactor()),
            'operating_hours' => $this->operating_hours,
            'traffic_level' => $this->traffic_level,
            'traffic_updated_at' => $this->traffic_updated_at?->toIso8601String(),
            'route_points' => $this->route_points ?? [],
            'is_active' => $this->is_active,
        ];

        if ($includeRelations && $this->relationLoaded('stops')) {
            $data['stops'] = $this->stops->map(fn (BusStop $s) => $s->toApiArray())->values()->all();
        }

        if ($this->relationLoaded('buses')) {
            $data['active_buses_count'] = $this->buses->where('is_active', true)->count();
        } elseif (isset($this->active_buses_count)) {
            $data['active_buses_count'] = (int) $this->active_buses_count;
        }

        return $data;
    }
}
