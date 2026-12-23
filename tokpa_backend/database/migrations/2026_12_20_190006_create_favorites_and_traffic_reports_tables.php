<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('favorite_lines', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->string('line_id', 32);
            $table->timestamps();

            $table->foreign('line_id')->references('id')->on('bus_lines')->cascadeOnDelete();
            $table->unique(['user_id', 'line_id']);
        });

        Schema::create('traffic_reports', function (Blueprint $table) {
            $table->id();
            $table->string('line_id', 32);
            $table->foreignId('user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('level', 20); // fluide, ralenti, bouchon
            $table->string('note', 255)->nullable();
            $table->timestamps();

            $table->foreign('line_id')->references('id')->on('bus_lines')->cascadeOnDelete();
            $table->index(['line_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('traffic_reports');
        Schema::dropIfExists('favorite_lines');
    }
};
