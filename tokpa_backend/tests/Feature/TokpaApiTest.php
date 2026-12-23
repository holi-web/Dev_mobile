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

    public function test_driver_registration_waits_for_admin_approval_and_registers_vehicle(): void
    {
        $registration = $this->postJson('/api/v1/auth/register-driver', [
            'name' => 'Zola Adandé',
            'email' => 'zola.driver@example.bj',
            'phone' => '+2290197002233',
            'password' => 'secret123',
            'password_confirmation' => 'secret123',
            'plate' => 'ab 123 cd',
            'line_id' => 'L1',
        ])->assertCreated()
            ->assertJsonPath('data.user.role', 'driver')
            ->assertJsonPath('data.user.is_approved', false)
            ->assertJsonPath('data.vehicle.plate', 'AB 123 CD')
            ->assertJsonPath('data.vehicle.line_id', 'L1')
            ->assertJsonPath('data.vehicle.is_active', false);

        $driverId = $registration->json('data.user.id');
        $busId = $registration->json('data.vehicle.id');

        $this->assertDatabaseHas('buses', [
            'id' => $busId,
            'driver_id' => $driverId,
            'plate' => 'AB 123 CD',
            'is_active' => false,
        ]);

        $this->postJson('/api/v1/auth/login', [
            'login' => 'zola.driver@example.bj',
            'password' => 'secret123',
        ])->assertForbidden()
            ->assertJsonPath(
                'message',
                'Votre inscription chauffeur est en attente de validation par un administrateur.',
            );

        $admin = User::where('email', 'admin@tokpalive.bj')->firstOrFail();
        Sanctum::actingAs($admin);
        $this->getJson('/api/v1/admin/drivers')
            ->assertOk()
            ->assertJsonFragment([
                'is_approved' => false,
                'plate' => 'AB 123 CD',
                'line_id' => 'L1',
                'is_active' => false,
            ]);

        $this->patchJson("/api/v1/admin/drivers/{$driverId}/approval")
            ->assertOk()
            ->assertJsonPath('data.is_approved', true)
            ->assertJsonPath('data.active_buses_count', 1);
        $this->assertDatabaseHas('buses', [
            'id' => $busId,
            'is_active' => true,
        ]);

        $this->postJson('/api/v1/auth/login', [
            'login' => 'zola.driver@example.bj',
            'password' => 'secret123',
        ])->assertOk()
            ->assertJsonPath('user.is_approved', true);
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

    public function test_passenger_can_signal_an_waiting_point_to_live_drivers_on_a_line(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        $driver = User::where('email', 'chauffeur@tokpalive.bj')->firstOrFail();

        $bus = Bus::findOrFail('b1');
        $bus->latitude = 6.4184;
        $bus->longitude = 2.3418;
        $bus->last_position_at = now();
        $bus->save();

        Sanctum::actingAs($passenger);
        $this->getJson('/api/v1/buses?line_id=L1&online_only=1')
            ->assertOk()
            ->assertJsonPath('count', 1)
            ->assertJsonPath('data.0.id', 'b1');
        $waitingRequest = $this->postJson('/api/v1/waiting-requests', [
            'line_id' => 'L1',
            'latitude' => 6.4105,
            'longitude' => 2.3375,
        ])->assertCreated()
            ->assertJsonPath('data.line_code', 'L1')
            ->assertJsonPath('data.latitude', 6.4105);
        $this->assertDatabaseHas('waiting_requests', [
            'id' => $waitingRequest->json('data.id'),
            'passenger_id' => $passenger->id,
            'line_id' => 'L1',
            'status' => 'pending',
        ]);

        Sanctum::actingAs($driver);
        $this->getJson('/api/v1/waiting-requests')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.line_code', 'L1')
            ->assertJsonPath('data.0.latitude', 6.4105);
        $this->getJson('/api/v1/stats/overview')
            ->assertOk()
            ->assertJsonPath('data.lines_count', 5);
    }

    public function test_passenger_can_target_a_specific_driver_for_a_waiting_request(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        $driver = User::where('email', 'chauffeur@tokpalive.bj')->firstOrFail();

        $otherDriver = User::create([
            'name' => 'Autre Chauffeur',
            'email' => 'autre.chauffeur@tokpalive.bj',
            'password' => bcrypt('password123'),
            'role' => 'driver',
            'is_approved' => true,
            'is_suspended' => false,
        ]);

        $bus = Bus::findOrFail('b1');
        $bus->latitude = 6.4184;
        $bus->longitude = 2.3418;
        $bus->last_position_at = now();
        $bus->save();

        $otherBus = Bus::create([
            'id' => 'b_other',
            'plate' => 'ZZ 0001 RB',
            'line_id' => 'L1',
            'driver_id' => $otherDriver->id,
            'driver_name' => $otherDriver->name,
            'latitude' => 6.3900,
            'longitude' => 2.3500,
            'is_active' => true,
            'last_position_at' => now(),
        ]);

        Sanctum::actingAs($passenger);

        // Ciblage d’un véhicule qui ne dessert pas la ligne : refusé.
        $this->postJson('/api/v1/waiting-requests', [
            'line_id' => 'L2',
            'bus_id' => $bus->id,
            'latitude' => 6.4105,
            'longitude' => 2.3375,
        ])->assertUnprocessable();

        $created = $this->postJson('/api/v1/waiting-requests', [
            'line_id' => 'L1',
            'bus_id' => $bus->id,
            'latitude' => 6.4105,
            'longitude' => 2.3375,
        ])->assertCreated()
            ->assertJsonPath('data.bus_id', 'b1')
            ->assertJsonPath('data.driver_id', $driver->id);

        $this->assertDatabaseHas('waiting_requests', [
            'id' => $created->json('data.id'),
            'bus_id' => 'b1',
            'driver_id' => $driver->id,
        ]);

        // Le chauffeur ciblé la voit.
        Sanctum::actingAs($driver);
        $this->getJson('/api/v1/waiting-requests')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.bus_id', 'b1');

        // Un autre chauffeur de la même ligne ne la voit pas.
        Sanctum::actingAs($otherDriver);
        $this->getJson('/api/v1/waiting-requests')
            ->assertOk()
            ->assertJsonCount(0, 'data');
    }

    public function test_waiting_request_requires_a_recent_driver_gps_position(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        Sanctum::actingAs($passenger);

        $this->postJson('/api/v1/waiting-requests', [
            'line_id' => 'L1',
            'latitude' => 6.4105,
            'longitude' => 2.3375,
        ])->assertUnprocessable()
            ->assertJsonPath(
                'message',
                'Aucun chauffeur de cette ligne ne partage sa position actuellement.',
            );
    }

    public function test_reservation_api_is_no_longer_exposed(): void
    {
        Sanctum::actingAs(
            User::where('email', 'passager@tokpalive.bj')->firstOrFail(),
        );

        $this->getJson('/api/v1/reservations')->assertNotFound();
        $this->postJson('/api/v1/reservations', [
            'payment_method' => 'mtn_momo',
        ])->assertNotFound();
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

    public function test_driver_reports_are_persisted_and_admin_actions_are_role_protected(): void
    {
        $passenger = User::where('email', 'passager@tokpalive.bj')->firstOrFail();
        $driver = User::where('email', 'chauffeur@tokpalive.bj')->firstOrFail();
        $admin = User::where('email', 'admin@tokpalive.bj')->firstOrFail();

        Sanctum::actingAs($passenger);
        $created = $this->postJson('/api/v1/driver-reports', [
            'bus_id' => 'b1',
            'category' => 'dangerous_driving',
            'description' => 'Le chauffeur roulait trop vite près de Godomey.',
        ])->assertCreated()
            ->assertJsonPath('data.driver.id', $driver->id)
            ->assertJsonPath('data.status', 'open')
            ->assertJsonPath('data.priority', 'high');

        $reportId = $created->json('data.id');

        Sanctum::actingAs($driver);
        $this->getJson('/api/v1/admin/driver-reports')->assertForbidden();
        $this->patchJson("/api/v1/admin/drivers/{$driver->id}/suspension", [
            'is_suspended' => true,
        ])->assertForbidden();

        Sanctum::actingAs($admin);
        $this->getJson('/api/v1/admin/driver-reports')
            ->assertOk()
            ->assertJsonPath('count', 4);
        $this->patchJson("/api/v1/admin/driver-reports/{$reportId}", [
            'status' => 'in_progress',
            'admin_note' => 'Enquête ouverte auprès du chauffeur.',
        ])->assertOk()
            ->assertJsonPath('data.status', 'in_progress')
            ->assertJsonPath('data.admin_note', 'Enquête ouverte auprès du chauffeur.');
        $this->patchJson("/api/v1/admin/drivers/{$driver->id}/suspension", [
            'is_suspended' => true,
            'reason' => 'Enquête en cours.',
        ])->assertOk()
            ->assertJsonPath('data.is_suspended', true);

        Sanctum::actingAs($driver->fresh());
        $this->postJson('/api/v1/buses', [
            'plate' => 'ZZ 9988 RB',
            'line_id' => 'L1',
        ])->assertForbidden();

        Sanctum::actingAs($admin);
        $this->patchJson("/api/v1/admin/drivers/{$driver->id}/suspension", [
            'is_suspended' => false,
            'reason' => 'Enquête terminée.',
        ])->assertOk()
            ->assertJsonPath('data.is_suspended', false);
    }
}
