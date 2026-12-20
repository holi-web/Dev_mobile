<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('bus_stops', function (Blueprint $table) {
            $table->string('id', 64)->primary();
            $table->string('line_id', 32);
            $table->string('name');
            $table->string('zone')->default('Cotonou');
            $table->string('hub_key', 64)->nullable()->index();
            $table->decimal('latitude', 10, 7);
            $table->decimal('longitude', 10, 7);
            $table->unsignedInteger('stop_order')->default(0);
            $table->timestamps();

            $table->foreign('line_id')
                ->references('id')
                ->on('bus_lines')
                ->cascadeOnDelete();

            $table->index(['line_id', 'stop_order']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('bus_stops');
    }
};
