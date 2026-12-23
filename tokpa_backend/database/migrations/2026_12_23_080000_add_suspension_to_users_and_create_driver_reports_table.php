<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->boolean('is_suspended')->default(false)->index();
        });

        Schema::create('driver_reports', function (Blueprint $table) {
            $table->id();
            $table->foreignId('reporter_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('driver_id')->constrained('users')->cascadeOnDelete();
            $table->string('bus_id', 32)->nullable();
            $table->string('category', 40);
            $table->text('description');
            $table->string('status', 20)->default('open')->index();
            $table->string('priority', 20)->default('normal')->index();
            $table->text('admin_note')->nullable();
            $table->timestamps();

            $table->foreign('bus_id')->references('id')->on('buses')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('driver_reports');

        Schema::table('users', function (Blueprint $table) {
            $table->dropIndex(['is_suspended']);
            $table->dropColumn('is_suspended');
        });
    }
};
