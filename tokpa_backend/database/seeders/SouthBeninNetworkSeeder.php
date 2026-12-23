<?php

namespace Database\Seeders;

use App\Models\Bus;
use App\Models\BusLine;
use App\Models\BusStop;
use App\Models\DriverReport;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

class SouthBeninNetworkSeeder extends Seeder
{
    public function run(): void
    {
        // 1. Comptes de démonstration
        $admin = User::updateOrCreate(
            ['email' => 'admin@tokpalive.bj'],
            [
                'name' => 'Admin Tokpa Live',
                'phone' => '+2290190000001',
                'role' => 'admin',
                'password' => Hash::make('password123'),
            ]
        );

        $driver = User::updateOrCreate(
            ['email' => 'chauffeur@tokpalive.bj'],
            [
                'name' => 'Koffi Mensah',
                'phone' => '+2290190000002',
                'role' => 'driver',
                'password' => Hash::make('password123'),
            ]
        );

        $passenger = User::updateOrCreate(
            ['email' => 'passager@tokpalive.bj'],
            [
                'name' => 'Aïcha Codjo',
                'phone' => '+2290190000003',
                'role' => 'passenger',
                'password' => Hash::make('password123'),
            ]
        );

        // 2. Les 5 lignes du Sud-Bénin (alignées avec tokpa_live/lib/data/south_benin_data.dart)
        $lines = [
            [
                'id' => 'L1',
                'code' => 'L1',
                'name' => 'Calavi (UAC) ⇄ Dantokpa',
                'corridor' => 'Abomey-Calavi – Cotonou',
                'fare_fcfa' => 400,
                'color_value' => 0xFF007A5E,
                'next_departure' => 'Dans 4 min',
                'frequency_minutes' => 8,
                'estimated_minutes' => 35,
                'operating_hours' => '05h00 – 22h00',
                'stops' => [
                    ['id' => 'l1_uac', 'name' => 'UAC (Portail)', 'zone' => 'Abomey-Calavi', 'hub_key' => null, 'latitude' => 6.4184, 'longitude' => 2.3418],
                    ['id' => 'l1_iita', 'name' => 'Carrefour IITA', 'zone' => 'Abomey-Calavi', 'hub_key' => null, 'latitude' => 6.4105, 'longitude' => 2.3375],
                    ['id' => 'l1_zogbadje', 'name' => 'Zogbadjè / Arconville', 'zone' => 'Abomey-Calavi', 'hub_key' => null, 'latitude' => 6.4018, 'longitude' => 2.3415],
                    ['id' => 'l1_godomey', 'name' => 'Godomey Échangeur', 'zone' => 'Godomey', 'hub_key' => 'hub_godomey', 'latitude' => 6.3847, 'longitude' => 2.3455],
                    ['id' => 'l1_etoile', 'name' => 'Étoile Rouge', 'zone' => 'Cotonou', 'hub_key' => 'hub_etoile_rouge', 'latitude' => 6.3702, 'longitude' => 2.4044],
                    ['id' => 'l1_dantokpa', 'name' => 'Marché Dantokpa', 'zone' => 'Cotonou', 'hub_key' => 'hub_dantokpa', 'latitude' => 6.3712, 'longitude' => 2.4317],
                ],
                'route_points' => [
                    ['latitude' => 6.4184, 'longitude' => 2.3418],
                    ['latitude' => 6.4140, 'longitude' => 2.3392],
                    ['latitude' => 6.4105, 'longitude' => 2.3375],
                    ['latitude' => 6.4018, 'longitude' => 2.3415],
                    ['latitude' => 6.3925, 'longitude' => 2.3438],
                    ['latitude' => 6.3847, 'longitude' => 2.3455],
                    ['latitude' => 6.3812, 'longitude' => 2.3620],
                    ['latitude' => 6.3775, 'longitude' => 2.3810],
                    ['latitude' => 6.3702, 'longitude' => 2.4044],
                    ['latitude' => 6.3706, 'longitude' => 2.4180],
                    ['latitude' => 6.3712, 'longitude' => 2.4317],
                ],
            ],
            [
                'id' => 'L2',
                'code' => 'L2',
                'name' => 'Cadjehoun ⇄ Stade M. Kérékou',
                'corridor' => 'Cotonou Centre',
                'fare_fcfa' => 300,
                'color_value' => 0xFFD97706,
                'next_departure' => 'Dans 6 min',
                'frequency_minutes' => 10,
                'estimated_minutes' => 22,
                'operating_hours' => '05h30 – 21h30',
                'stops' => [
                    ['id' => 'l2_cadjehoun', 'name' => 'Aéroport / Cadjehoun', 'zone' => 'Cotonou', 'hub_key' => null, 'latitude' => 6.3572, 'longitude' => 2.3844],
                    ['id' => 'l2_haie_vive', 'name' => 'Haie Vive', 'zone' => 'Cotonou', 'hub_key' => null, 'latitude' => 6.3549, 'longitude' => 2.4018],
                    ['id' => 'l2_ganhi', 'name' => 'Ganhi / Centre', 'zone' => 'Cotonou', 'hub_key' => null, 'latitude' => 6.3568, 'longitude' => 2.4265],
                    ['id' => 'l2_etoile', 'name' => 'Étoile Rouge', 'zone' => 'Cotonou', 'hub_key' => 'hub_etoile_rouge', 'latitude' => 6.3702, 'longitude' => 2.4044],
                    ['id' => 'l2_stade', 'name' => 'Stade M. Kérékou', 'zone' => 'Cotonou', 'hub_key' => null, 'latitude' => 6.3863, 'longitude' => 2.3752],
                ],
                'route_points' => [
                    ['latitude' => 6.3572, 'longitude' => 2.3844],
                    ['latitude' => 6.3549, 'longitude' => 2.4018],
                    ['latitude' => 6.3568, 'longitude' => 2.4265],
                    ['latitude' => 6.3642, 'longitude' => 2.4160],
                    ['latitude' => 6.3702, 'longitude' => 2.4044],
                    ['latitude' => 6.3782, 'longitude' => 2.3900],
                    ['latitude' => 6.3863, 'longitude' => 2.3752],
                ],
            ],
            [
                'id' => 'L3',
                'code' => 'L3',
                'name' => 'Dantokpa ⇄ Sèmè-Kpodji',
                'corridor' => 'Cotonou Est – Akpakpa',
                'fare_fcfa' => 450,
                'color_value' => 0xFF0284C7,
                'next_departure' => 'Dans 5 min',
                'frequency_minutes' => 10,
                'estimated_minutes' => 38,
                'operating_hours' => '05h00 – 21h30',
                'stops' => [
                    ['id' => 'l3_dantokpa', 'name' => 'Marché Dantokpa', 'zone' => 'Cotonou', 'hub_key' => 'hub_dantokpa', 'latitude' => 6.3712, 'longitude' => 2.4317],
                    ['id' => 'l3_akpakpa', 'name' => 'Akpakpa / Sobebra', 'zone' => 'Akpakpa', 'hub_key' => null, 'latitude' => 6.3645, 'longitude' => 2.4565],
                    ['id' => 'l3_pk6', 'name' => 'PK6 / Suru-Léré', 'zone' => 'Akpakpa', 'hub_key' => null, 'latitude' => 6.3640, 'longitude' => 2.4785],
                    ['id' => 'l3_ekpe', 'name' => 'Ekpè', 'zone' => 'Sèmè-Podji', 'hub_key' => null, 'latitude' => 6.3742, 'longitude' => 2.5210],
                    ['id' => 'l3_seme', 'name' => 'Sèmè-Kpodji', 'zone' => 'Sèmè-Podji', 'hub_key' => 'hub_seme', 'latitude' => 6.3700, 'longitude' => 2.6167],
                ],
                'route_points' => [
                    ['latitude' => 6.3712, 'longitude' => 2.4317],
                    ['latitude' => 6.3672, 'longitude' => 2.4445],
                    ['latitude' => 6.3645, 'longitude' => 2.4565],
                    ['latitude' => 6.3640, 'longitude' => 2.4785],
                    ['latitude' => 6.3698, 'longitude' => 2.5010],
                    ['latitude' => 6.3742, 'longitude' => 2.5210],
                    ['latitude' => 6.3730, 'longitude' => 2.5680],
                    ['latitude' => 6.3700, 'longitude' => 2.6167],
                ],
            ],
            [
                'id' => 'L4',
                'code' => 'L4',
                'name' => 'Godomey ⇄ Ouidah',
                'corridor' => 'Route des Pêches / RNIE 1',
                'fare_fcfa' => 600,
                'color_value' => 0xFF7C3AED,
                'next_departure' => 'Dans 9 min',
                'frequency_minutes' => 15,
                'estimated_minutes' => 48,
                'operating_hours' => '05h30 – 20h30',
                'stops' => [
                    ['id' => 'l4_godomey', 'name' => 'Godomey Échangeur', 'zone' => 'Godomey', 'hub_key' => 'hub_godomey', 'latitude' => 6.3847, 'longitude' => 2.3455],
                    ['id' => 'l4_cococodji', 'name' => 'Cococodji', 'zone' => 'Godomey', 'hub_key' => null, 'latitude' => 6.3755, 'longitude' => 2.2810],
                    ['id' => 'l4_pahou', 'name' => 'Pahou', 'zone' => 'Ouidah', 'hub_key' => null, 'latitude' => 6.3819, 'longitude' => 2.2194],
                    ['id' => 'l4_ouidah', 'name' => 'Gare de Ouidah', 'zone' => 'Ouidah', 'hub_key' => null, 'latitude' => 6.3631, 'longitude' => 2.0851],
                ],
                'route_points' => [
                    ['latitude' => 6.3847, 'longitude' => 2.3455],
                    ['latitude' => 6.3802, 'longitude' => 2.3130],
                    ['latitude' => 6.3755, 'longitude' => 2.2810],
                    ['latitude' => 6.3792, 'longitude' => 2.2500],
                    ['latitude' => 6.3819, 'longitude' => 2.2194],
                    ['latitude' => 6.3740, 'longitude' => 2.1540],
                    ['latitude' => 6.3631, 'longitude' => 2.0851],
                ],
            ],
            [
                'id' => 'L5',
                'code' => 'L5',
                'name' => 'Dantokpa ⇄ Porto-Novo',
                'corridor' => 'Cotonou – Capitale',
                'fare_fcfa' => 700,
                'color_value' => 0xFFBE123C,
                'next_departure' => 'Dans 11 min',
                'frequency_minutes' => 15,
                'estimated_minutes' => 55,
                'operating_hours' => '05h30 – 20h30',
                'stops' => [
                    ['id' => 'l5_dantokpa', 'name' => 'Marché Dantokpa', 'zone' => 'Cotonou', 'hub_key' => 'hub_dantokpa', 'latitude' => 6.3712, 'longitude' => 2.4317],
                    ['id' => 'l5_ekpe', 'name' => 'Ekpè', 'zone' => 'Sèmè-Podji', 'hub_key' => null, 'latitude' => 6.3742, 'longitude' => 2.5210],
                    ['id' => 'l5_seme', 'name' => 'Sèmè-Kpodji', 'zone' => 'Sèmè-Podji', 'hub_key' => 'hub_seme', 'latitude' => 6.3700, 'longitude' => 2.6167],
                    ['id' => 'l5_djassin', 'name' => 'Carrefour Djassin', 'zone' => 'Porto-Novo', 'hub_key' => null, 'latitude' => 6.4945, 'longitude' => 2.6085],
                    ['id' => 'l5_ouando', 'name' => 'Ouando / Porto-Novo', 'zone' => 'Porto-Novo', 'hub_key' => null, 'latitude' => 6.4969, 'longitude' => 2.6289],
                ],
                'route_points' => [
                    ['latitude' => 6.3712, 'longitude' => 2.4317],
                    ['latitude' => 6.3645, 'longitude' => 2.4565],
                    ['latitude' => 6.3742, 'longitude' => 2.5210],
                    ['latitude' => 6.3700, 'longitude' => 2.6167],
                    ['latitude' => 6.4180, 'longitude' => 2.6140],
                    ['latitude' => 6.4610, 'longitude' => 2.6095],
                    ['latitude' => 6.4945, 'longitude' => 2.6085],
                    ['latitude' => 6.4969, 'longitude' => 2.6289],
                ],
            ],
        ];

        foreach ($lines as $lineData) {
            $stops = $lineData['stops'];
            unset($lineData['stops']);

            BusLine::updateOrCreate(
                ['id' => $lineData['id']],
                array_merge($lineData, ['traffic_level' => 'fluide', 'is_active' => true])
            );

            foreach ($stops as $order => $stop) {
                BusStop::updateOrCreate(
                    ['id' => $stop['id']],
                    [
                        'line_id' => $lineData['id'],
                        'name' => $stop['name'],
                        'zone' => $stop['zone'],
                        'hub_key' => $stop['hub_key'],
                        'latitude' => $stop['latitude'],
                        'longitude' => $stop['longitude'],
                        'stop_order' => $order,
                    ]
                );
            }
        }

        // 3. Flotte initiale (8 bus)
        $buses = [
            ['id' => 'b1', 'plate' => 'BT 4521 RB', 'line_id' => 'L1', 'driver_id' => $driver->id, 'driver_name' => 'Koffi Mensah', 'current_point_index' => 2, 'direction' => 1, 'seats_remaining' => 8, 'status' => 'disponible'],
            ['id' => 'b2', 'plate' => 'AX 1180 RB', 'line_id' => 'L1', 'driver_id' => null, 'driver_name' => 'Sèna Dossou', 'current_point_index' => 7, 'direction' => -1, 'seats_remaining' => 2, 'status' => 'presque_plein'],
            ['id' => 'b3', 'plate' => 'CK 9034 RB', 'line_id' => 'L2', 'driver_id' => null, 'driver_name' => 'Yannick Hounkpatin', 'current_point_index' => 2, 'direction' => 1, 'seats_remaining' => 0, 'status' => 'complet'],
            ['id' => 'b4', 'plate' => 'BZ 3309 RB', 'line_id' => 'L2', 'driver_id' => null, 'driver_name' => 'Romaric Tossou', 'current_point_index' => 5, 'direction' => -1, 'seats_remaining' => 11, 'status' => 'disponible'],
            ['id' => 'b5', 'plate' => 'DM 7721 RB', 'line_id' => 'L3', 'driver_id' => null, 'driver_name' => 'Félicien Agossou', 'current_point_index' => 2, 'direction' => 1, 'seats_remaining' => 6, 'status' => 'disponible'],
            ['id' => 'b6', 'plate' => 'EP 5410 RB', 'line_id' => 'L3', 'driver_id' => null, 'driver_name' => 'Brice Zinsou', 'current_point_index' => 6, 'direction' => -1, 'seats_remaining' => 3, 'status' => 'presque_plein'],
            ['id' => 'b7', 'plate' => 'FQ 2088 RB', 'line_id' => 'L4', 'driver_id' => null, 'driver_name' => 'Gérard Koudjo', 'current_point_index' => 1, 'direction' => 1, 'seats_remaining' => 9, 'status' => 'disponible'],
            ['id' => 'b8', 'plate' => 'GR 6190 RB', 'line_id' => 'L5', 'driver_id' => null, 'driver_name' => 'Ismaël Bio', 'current_point_index' => 3, 'direction' => 1, 'seats_remaining' => 5, 'status' => 'disponible'],
        ];

        foreach ($buses as $bus) {
            Bus::updateOrCreate(
                ['id' => $bus['id']],
                array_merge($bus, [
                    'capacity' => 18,
                    'is_active' => true,
                    'last_position_at' => now(),
                ])
            );
        }

        DriverReport::updateOrCreate(
            ['id' => 1],
            [
                'reporter_id' => $passenger->id,
                'driver_id' => $driver->id,
                'bus_id' => 'b1',
                'category' => 'dangerous_driving',
                'description' => 'Signalement de démonstration : conduite dangereuse près de Godomey.',
                'status' => 'open',
                'priority' => 'high',
            ],
        );
        DriverReport::updateOrCreate(
            ['id' => 2],
            [
                'reporter_id' => $passenger->id,
                'driver_id' => $driver->id,
                'bus_id' => 'b1',
                'category' => 'missed_stop',
                'description' => 'Signalement de démonstration : arrêt Étoile Rouge non desservi.',
                'status' => 'open',
                'priority' => 'normal',
            ],
        );
        DriverReport::updateOrCreate(
            ['id' => 3],
            [
                'reporter_id' => $passenger->id,
                'driver_id' => $driver->id,
                'bus_id' => 'b1',
                'category' => 'inappropriate_behavior',
                'description' => 'Signalement de démonstration : comportement à vérifier.',
                'status' => 'in_progress',
                'priority' => 'normal',
            ],
        );

        // Ligne favorite par défaut pour le passager de démo
        $passenger->favoriteLines()->syncWithoutDetaching(['L1']);
    }
}
