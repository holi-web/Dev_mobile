<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('bus_lines', function (Blueprint $table) {
            $table->string('id', 32)->primary();
            $table->string('code', 16)->unique();
            $table->string('name');
            $table->string('corridor');
            $table->unsignedInteger('fare_fcfa');
            $table->unsignedBigInteger('color_value')->default(0xFF007A5E);
            $table->string('next_departure')->default('Dans 5 min');
            $table->unsignedInteger('frequency_minutes')->default(10);
            $table->unsignedInteger('estimated_minutes')->default(25);
            $table->string('operating_hours')->default('05h30 – 21h30');
            $table->string('traffic_level', 20)->default('fluide')->index();
            $table->timestamp('traffic_updated_at')->nullable();
            $table->json('route_points');
            $table->boolean('is_active')->default(true)->index();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('bus_lines');
    }
};
