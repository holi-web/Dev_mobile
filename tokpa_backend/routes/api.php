<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\BusController;
use App\Http\Controllers\Api\BusLineController;
use App\Http\Controllers\Api\FavoriteAndStatsController;
use App\Http\Controllers\Api\ReservationController;
use App\Http\Controllers\Api\StopAndItineraryController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function () {
    // Santé de l'API
    Route::get('/health', fn () => response()->json([
        'status' => 'ok',
        'service' => 'Tokpa-Tokpa Live API',
        'region' => 'Sud-Bénin',
        'timestamp' => now()->toIso8601String(),
    ]));

    // Authentification (Sanctum)
    Route::prefix('auth')->group(function () {
        Route::post('/register', [AuthController::class, 'register']);
        Route::post('/login', [AuthController::class, 'login']);

        Route::middleware('auth:sanctum')->group(function () {
            Route::get('/me', [AuthController::class, 'me']);
            Route::post('/logout', [AuthController::class, 'logout']);
        });
    });

    // Réseau public (lignes, arrêts, itinéraires, urgences, bus en direct)
    Route::get('/lines', [BusLineController::class, 'index']);
    Route::get('/lines/{line}', [BusLineController::class, 'show']);
    Route::get('/lines/{line}/traffic', [BusLineController::class, 'traffic']);

    Route::get('/stops', [StopAndItineraryController::class, 'stops']);
    Route::get('/stops/nearest', [StopAndItineraryController::class, 'nearest']);
    Route::get('/itineraries', [StopAndItineraryController::class, 'itineraries']);
    Route::get('/safety/emergencies', [StopAndItineraryController::class, 'emergencies']);

    Route::get('/buses', [BusController::class, 'index']);
    Route::get('/buses/{bus}', [BusController::class, 'show']);

    // Routes authentifiées (passagers, chauffeurs, admins)
    Route::middleware('auth:sanctum')->group(function () {
        // Signalement de trafic
        Route::post('/lines/{line}/traffic', [BusLineController::class, 'reportTraffic']);

        // Favoris
        Route::get('/favorites', [FavoriteAndStatsController::class, 'favorites']);
        Route::post('/favorites/{line}', [FavoriteAndStatsController::class, 'addFavorite']);
        Route::delete('/favorites/{line}', [FavoriteAndStatsController::class, 'removeFavorite']);

        // Réservations / Billets
        Route::get('/reservations', [ReservationController::class, 'index']);
        Route::post('/reservations', [ReservationController::class, 'store']);
        Route::get('/reservations/{code}', [ReservationController::class, 'show']);
        Route::post('/reservations/{code}/cancel', [ReservationController::class, 'cancel']);

        // Actions réservées aux chauffeurs et administrateurs
        Route::middleware('role:driver,admin')->group(function () {
            Route::post('/buses', [BusController::class, 'store']);
            Route::patch('/buses/{bus}', [BusController::class, 'update']);
            Route::post('/buses/{bus}/location', [BusController::class, 'updateLocation']);
            Route::post('/buses/{bus}/advance', [BusController::class, 'advance']);
            Route::delete('/buses/{bus}', [BusController::class, 'destroy']);

            Route::post('/reservations/{code}/board', [ReservationController::class, 'board']);
            Route::get('/stats/overview', [FavoriteAndStatsController::class, 'overview']);
        });
    });
});
