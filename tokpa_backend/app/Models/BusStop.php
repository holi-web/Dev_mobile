<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'id',
    'line_id',
    'name',
    'zone',
    'hub_key',
    'latitude',
    'longitude',
    'stop_order',
])]
class BusStop extends Model
{
    public $incrementing = false;

    protected $keyType = 'string';

    protected function casts(): array
    {
        return [
            'latitude' => 'float',
            'longitude' => 'float',
            'stop_order' => 'integer',
        ];
    }

    public function line(): BelongsTo
    {
        return $this->belongsTo(BusLine::class, 'line_id');
    }

    public function getCanonicalKeyAttribute(): string
    {
        return $this->hub_key ?: $this->id;
    }

    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'line_id' => $this->line_id,
            'name' => $this->name,
            'zone' => $this->zone,
            'hub_key' => $this->hub_key,
            'is_hub' => $this->hub_key !== null && $this->hub_key !== '',
            'latitude' => (float) $this->latitude,
            'longitude' => (float) $this->longitude,
            'stop_order' => $this->stop_order,
        ];
    }
}
