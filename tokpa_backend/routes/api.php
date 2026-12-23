<?php

use App\Http\Controllers\Api\AdminController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\BusController;
use App\Http\Controllers\Api\BusLineController;
use App\Http\Controllers\Api\DriverReportController;
use App\Http\Controllers\Api\FavoriteAndStatsController;
use App\Http\Controllers\Api\StopAndItineraryController;
use App\Http\Controllers\Api\WaitingRequestController;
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
        Route::post('/register-driver', [AuthController::class, 'registerDriver']);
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
        Route::post('/driver-reports', [DriverReportController::class, 'store'])
            ->middleware('role:passenger');
        Route::post('/waiting-requests', [WaitingRequestController::class, 'store'])
            ->middleware('role:passenger');
        Route::get('/waiting-requests', [WaitingRequestController::class, 'index'])
            ->middleware('role:driver');

        // Signalement de trafic
        Route::post('/lines/{line}/traffic', [BusLineController::class, 'reportTraffic']);

        // Favoris
        Route::get('/favorites', [FavoriteAndStatsController::class, 'favorites']);
        Route::post('/favorites/{line}', [FavoriteAndStatsController::class, 'addFavorite']);
        Route::delete('/favorites/{line}', [FavoriteAndStatsController::class, 'removeFavorite']);

        // Actions réservées aux chauffeurs et administrateurs
        Route::middleware('role:driver,admin')->group(function () {
            Route::post('/buses', [BusController::class, 'store']);
            Route::patch('/buses/{bus}', [BusController::class, 'update']);
            Route::post('/buses/{bus}/location', [BusController::class, 'updateLocation']);
            Route::post('/buses/{bus}/advance', [BusController::class, 'advance']);
            Route::delete('/buses/{bus}', [BusController::class, 'destroy']);

            Route::get('/stats/overview', [FavoriteAndStatsController::class, 'overview']);
        });

        Route::middleware('role:admin')->prefix('admin')->group(function () {
            Route::get('/driver-reports', [AdminController::class, 'reports']);
            Route::patch('/driver-reports/{reportId}', [AdminController::class, 'updateReport']);
            Route::get('/drivers', [AdminController::class, 'drivers']);
            Route::patch('/drivers/{driverId}/approval', [AdminController::class, 'approveDriver']);
            Route::patch('/drivers/{driverId}/suspension', [AdminController::class, 'setDriverSuspension']);
        });
    });
});
