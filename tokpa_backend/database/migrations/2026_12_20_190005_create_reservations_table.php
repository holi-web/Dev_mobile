<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('reservations', function (Blueprint $table) {
            $table->id();
            $table->string('code', 32)->unique();
            $table->foreignId('user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('passenger_name')->nullable();
            $table->string('passenger_phone', 30)->nullable();
            $table->string('bus_id', 64);
            $table->string('line_id', 32);
            $table->string('origin_stop_id', 64);
            $table->string('destination_stop_id', 64);
            $table->unsignedInteger('seats')->default(1);
            $table->unsignedInteger('unit_fare_fcfa');
            $table->unsignedInteger('total_fare_fcfa');
            $table->string('payment_method', 30); // especes, mtn_momo, moov_money, celtiis_cash
            $table->string('payment_status', 20)->default('simule');
            $table->string('status', 20)->default('confirmee')->index(); // confirmee, embarquee, annulee
            $table->timestamp('boarded_at')->nullable();
            $table->timestamps();

            $table->foreign('bus_id')->references('id')->on('buses')->cascadeOnDelete();
            $table->foreign('line_id')->references('id')->on('bus_lines')->cascadeOnDelete();
            $table->foreign('origin_stop_id')->references('id')->on('bus_stops');
            $table->foreign('destination_stop_id')->references('id')->on('bus_stops');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('reservations');
    }
};
