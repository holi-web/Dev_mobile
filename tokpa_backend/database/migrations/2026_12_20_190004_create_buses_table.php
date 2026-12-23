<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('buses', function (Blueprint $table) {
            $table->string('id', 64)->primary();
            $table->string('plate', 32)->unique();
            $table->string('line_id', 32);
            $table->foreignId('driver_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('driver_name')->default('Chauffeur vérifié');
            $table->unsignedInteger('capacity')->default(18);
            $table->unsignedInteger('seats_remaining')->default(10);
            $table->unsignedInteger('current_point_index')->default(0);
            $table->tinyInteger('direction')->default(1); // 1 = aller, -1 = retour
            $table->string('status', 20)->default('disponible')->index();
            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();
            $table->boolean('is_active')->default(true)->index();
            $table->timestamp('last_position_at')->nullable();
            $table->timestamps();

            $table->foreign('line_id')
                ->references('id')
                ->on('bus_lines')
                ->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('buses');
    }
};
