<?php

namespace Tests\Feature;

use App\Models\Bus;
use App\Models\User;
use Database\Seeders\SouthBeninNetworkSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class TokpaApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(SouthBeninNetworkSeeder::class);
    }

    public function test_health_and_public_network_endpoints(): void
    {
        $this->getJson('/api/v1/health')
            ->assertOk()
            ->assertJsonPath('status', 'ok');

        $this->getJson('/api/v1/lines')
            ->assertOk()
            ->assertJsonPath('count', 5);

        $this->getJson('/api/v1/lines/L1')
            ->assertOk()
            ->assertJsonPath('data.code', 'L1')
            ->assertJsonPath('data.fare_fcfa', 400);

        $this->getJson('/api/v1/buses')
            ->assertOk()
            ->assertJsonPath('count', 8);

        $this->getJson('/api/v1/safety/emergencies')
            ->assertOk()
            ->assertJsonCount(4, 'data');
    }

    public function test_nearest_stop_and_unique_stops(): void
    {
        $this->getJson('/api/v1/stops/nearest?lat=6.4183&lng=2.3419')
            ->assertOk()
            ->assertJsonPath('data.stop.id', 'l1_uac');

        $response = $this->getJson('/api/v1/stops?unique=1')->assertOk();
        $ids = collect($response->json('data'))->pluck('hub_key')->filter();
        $this->assertSame($ids->count(), $ids->unique()->count());
    }

    public function test_direct_and_transfer_itineraries(): void
    {
        // Direct L1: UAC -> Dantokpa
        $this->getJson('/api/v1/itineraries?origin_id=l1_uac&destination_id=l1_dantokpa')
            ->assertOk()
            ->assertJsonPath('data.0.has_transfer', false)
            ->assertJsonPath('data.0.total_fare_fcfa', 400)
            ->assertJsonPath('data.0.legs.0.line.code', 'L1');

        // Correspondance via Étoile Rouge: UAC -> Haie Vive
        $this->getJson('/api/v1/itineraries?origin_id=l1_uac&destination_id=l2_haie_vive')
            ->assertOk()
            ->assertJsonPath('data.0.has_transfer', true)
            ->assertJsonPath('data.0.transfer_stop.hub_key', 'hub_etoile_rouge')
            ->assertJsonCount(2, 'data.0.legs');
    }

    public function test_auth_register_login_me_and_logout(): void
    {
        $reg = $this->postJson('/api/v1/auth/register', [
            'name' => 'Jean Kpodo',
            'email' => 'jean@example.bj',
            'phone' => '+2290197001122',
            'password' => 'secret123',
            'password_confirmation' => 'secret123',
        ])->assertCreated()
            ->assertJsonPath('user.role', 'passenger');

        $token = $reg->json('token');

        $this->withHeader('Authorization', 'Bearer '.$token)
            ->getJson('/api/v1/auth/me')
            ->assertOk()
            ->assertJsonPath('user.email', 'jean@example.bj');

        $this->postJson('/api/v1/auth/login', [
            'phone' => '+2290197001122',
            'password' => 'secret123',
        ])->assertOk()
            ->assertJsonStructure(['token', 'user']);

        $this->withHeader('Authorization', 'Bearer '.$token)
            ->postJson('/api/v1/auth/logout')
            ->assertOk();
    }

    public function test_passenger_cannot_manage_buses_but_driver_can(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        $driver = User::where('email', 'chauffeur@tokpalive.bj')->firstOrFail();

        Sanctum::actingAs($passenger);
        $this->postJson('/api/v1/buses', [
            'plate' => 'ZZ 9999 RB',
            'line_id' => 'L1',
        ])->assertForbidden();

        Sanctum::actingAs($driver);
        $created = $this->postJson('/api/v1/buses', [
            'plate' => 'CA 7842 RB',
            'line_id' => 'L1',
            'driver_name' => 'Paul Agbo',
            'status' => 'disponible',
        ])->assertCreated()
            ->assertJsonPath('data.plate', 'CA 7842 RB');

        $busId = $created->json('data.id');

        $this->patchJson("/api/v1/buses/{$busId}", [
            'seats_remaining' => 2,
            'direction' => -1,
        ])->assertOk()
            ->assertJsonPath('data.status', 'presque_plein')
            ->assertJsonPath('data.direction', -1);

        $this->postJson("/api/v1/buses/{$busId}/advance")->assertOk();

        $this->deleteJson("/api/v1/buses/{$busId}")->assertOk();
    }

    public function test_reservation_decrements_seats_can_be_cancelled_and_boarded(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        $driver = User::where('email', 'chauffeur@tokpalive.bj')->firstOrFail();

        $beforeSeats = Bus::findOrFail('b1')->seats_remaining;

        Sanctum::actingAs($passenger);
        $res = $this->postJson('/api/v1/reservations', [
            'bus_id' => 'b1',
            'origin_stop_id' => 'l1_uac',
            'destination_stop_id' => 'l1_dantokpa',
            'seats' => 2,
            'payment_method' => 'mtn_momo',
        ])->assertCreated()
            ->assertJsonPath('data.total_fare_fcfa', 800)
            ->assertJsonPath('data.status', 'confirmee');

        $code = $res->json('data.code');
        $this->assertSame($beforeSeats - 2, Bus::findOrFail('b1')->seats_remaining);

        // Annulation -> restaure les places
        $this->postJson("/api/v1/reservations/{$code}/cancel")
            ->assertOk()
            ->assertJsonPath('data.status', 'annulee');
        $this->assertSame($beforeSeats, Bus::findOrFail('b1')->seats_remaining);

        // Nouvelle réservation + embarquement par chauffeur
        $res2 = $this->postJson('/api/v1/reservations', [
            'bus_id' => 'b1',
            'origin_stop_id' => 'l1_uac',
            'destination_stop_id' => 'l1_etoile',
            'seats' => 1,
            'payment_method' => 'especes',
        ])->assertCreated();

        $code2 = $res2->json('data.code');

        Sanctum::actingAs($driver);
        $this->postJson("/api/v1/reservations/{$code2}/board")
            ->assertOk()
            ->assertJsonPath('data.status', 'embarquee')
            ->assertJsonPath('data.payment_status', 'paye');

        $this->getJson('/api/v1/stats/overview')
            ->assertOk()
            ->assertJsonPath('data.lines_count', 5);
    }

    public function test_traffic_report_and_favorites(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        Sanctum::actingAs($passenger);

        $this->postJson('/api/v1/lines/L1/traffic', [
            'level' => 'bouchon',
            'note' => 'Embouteillage au carrefour Godomey',
        ])->assertOk()
            ->assertJsonPath('traffic_level', 'bouchon')
            ->assertJsonPath('delay_factor', 1.75);

        $this->getJson('/api/v1/lines/L1/traffic')
            ->assertOk()
            ->assertJsonPath('traffic_level', 'bouchon')
            ->assertJsonCount(1, 'reports');

        $this->postJson('/api/v1/favorites/L4')->assertOk();
        $this->getJson('/api/v1/favorites')
            ->assertOk()
            ->assertJsonPath('count', 2);
        $this->deleteJson('/api/v1/favorites/L4')->assertOk();
    }
}
