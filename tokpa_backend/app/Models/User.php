<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

#[Fillable(['name', 'email', 'phone', 'password', 'role', 'is_approved'])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_suspended' => 'boolean',
            'is_approved' => 'boolean',
        ];
    }

    public function reservations(): HasMany
    {
        return $this->hasMany(Reservation::class);
    }

    public function buses(): HasMany
    {
        return $this->hasMany(Bus::class, 'driver_id');
    }

    public function favoriteLines(): BelongsToMany
    {
        return $this->belongsToMany(BusLine::class, 'favorite_lines', 'user_id', 'line_id')
            ->withTimestamps();
    }

    public function trafficReports(): HasMany
    {
        return $this->hasMany(TrafficReport::class);
    }

    public function isDriverOrAdmin(): bool
    {
        return in_array($this->role, ['driver', 'admin'], true);
    }
}
