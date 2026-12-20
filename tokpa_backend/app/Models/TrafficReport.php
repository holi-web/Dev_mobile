<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'line_id',
    'user_id',
    'level',
    'note',
])]
class TrafficReport extends Model
{
    public function line(): BelongsTo
    {
        return $this->belongsTo(BusLine::class, 'line_id');
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function toApiArray(): array
    {
        return [
            'id' => $this->id,
            'line_id' => $this->line_id,
            'level' => $this->level,
            'note' => $this->note,
            'reported_by' => $this->relationLoaded('user') ? $this->user?->name : null,
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
