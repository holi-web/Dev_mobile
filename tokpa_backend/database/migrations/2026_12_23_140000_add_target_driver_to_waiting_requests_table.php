<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Un passager peut désormais signaler sa présence à un chauffeur précis
     * (bus_id / driver_id). Les colonnes restent nulles pour un signalement
     * diffusé à tous les chauffeurs connectés de la ligne.
     */
    public function up(): void
    {
        Schema::table('waiting_requests', function (Blueprint $table) {
            $table->string('bus_id', 64)->nullable()->after('line_id');
            $table->foreignId('driver_id')->nullable()->after('bus_id')->constrained('users')->nullOnDelete();

            $table->foreign('bus_id')
                ->references('id')
                ->on('buses')
                ->nullOnDelete();

            $table->index(['driver_id', 'status', 'expires_at']);
        });
    }

    public function down(): void
    {
        Schema::table('waiting_requests', function (Blueprint $table) {
            $table->dropForeign(['bus_id']);
            $table->dropForeign(['driver_id']);
            $table->dropIndex(['driver_id', 'status', 'expires_at']);
            $table->dropColumn(['bus_id', 'driver_id']);
        });
    }
};
