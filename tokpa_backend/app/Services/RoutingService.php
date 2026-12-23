<?php

namespace App\Services;

use App\Models\Bus;
use App\Models\BusLine;
use App\Models\BusStop;
use Illuminate\Support\Collection;

class RoutingService
{
    public const AVERAGE_SPEED_KMH = 24.0;

    public const TRANSFER_WAIT_MINUTES = 6;

    /**
     * Distance Haversine en mètres entre deux points GPS.
     */
    public function distanceMeters(float $lat1, float $lng1, float $lat2, float $lng2): float
    {
        $earthRadius = 6371000.0;
        $dLat = deg2rad($lat2 - $lat1);
        $dLng = deg2rad($lng2 - $lng1);

        $a = sin($dLat / 2) ** 2
            + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin($dLng / 2) ** 2;

        $c = 2 * atan2(sqrt($a), sqrt(max(0.0, 1 - $a)));

        return $earthRadius * $c;
    }

    /**
     * Tarif indicatif partiel en FCFA (arrondi au multiple de 50 supérieur).
     */
    public function estimateSegmentFare(BusLine $line, int $fromStopIndex, int $toStopIndex, int $totalStops): int
    {
        $maxSegments = max(1, $totalStops - 1);
        $hops = max(1, min($maxSegments, abs($toStopIndex - $fromStopIndex)));
        $ratio = $hops / $maxSegments;
        $raw = $line->fare_fcfa * (0.45 + 0.55 * $ratio);
        $rounded = (int) (ceil($raw / 50) * 50);

        return max(150, min($line->fare_fcfa, $rounded));
    }

    /**
     * Estime le tarif entre deux arrêts d'une même ligne.
     */
    public function fareBetweenStops(BusLine $line, BusStop $origin, BusStop $destination): int
    {
        $stops = $line->relationLoaded('stops') ? $line->stops : $line->stops()->get();
        $fromIdx = $stops->search(fn (BusStop $s) => $s->canonical_key === $origin->canonical_key);
        $toIdx = $stops->search(fn (BusStop $s) => $s->canonical_key === $destination->canonical_key);

        if ($fromIdx === false || $toIdx === false || $fromIdx === $toIdx) {
            return $line->fare_fcfa;
        }

        return $this->estimateSegmentFare($line, (int) $fromIdx, (int) $toIdx, $stops->count());
    }

    /**
     * Trouve l'indice du point de polyline le plus proche d'un arrêt.
     */
    public function nearestPointIndex(array $routePoints, float $targetLat, float $targetLng): int
    {
        if ($routePoints === []) {
            return 0;
        }

        $bestIdx = 0;
        $bestDist = INF;

        foreach ($routePoints as $idx => $pt) {
            $d = $this->distanceMeters($targetLat, $targetLng, (float) $pt['latitude'], (float) $pt['longitude']);
            if ($d < $bestDist) {
                $bestDist = $d;
                $bestIdx = (int) $idx;
            }
        }

        return $bestIdx;
    }

    /**
     * Distance cumulée le long d'une polyline entre deux indices.
     */
    public function polylineDistanceMeters(array $routePoints, int $fromIndex, int $toIndex): float
    {
        $count = count($routePoints);
        if ($count < 2) {
            return 0.0;
        }

        $start = max(0, min($count - 1, $fromIndex));
        $end = max(0, min($count - 1, $toIndex));
        if ($start === $end) {
            return 0.0;
        }

        $step = $start < $end ? 1 : -1;
        $total = 0.0;

        for ($i = $start; $i !== $end; $i += $step) {
            $a = $routePoints[$i];
            $b = $routePoints[$i + $step];
            $total += $this->distanceMeters(
                (float) $a['latitude'],
                (float) $a['longitude'],
                (float) $b['latitude'],
                (float) $b['longitude'],
            );
        }

        return $total;
    }

    /**
     * Estime l'ETA en minutes d'un bus vers un arrêt donné.
     */
    public function estimateBusEtaMinutes(Bus $bus, BusLine $line, BusStop $targetStop): int
    {
        $pts = $line->route_points ?? [];
        $count = count($pts);
        if ($count === 0) {
            return 1;
        }

        $busIdx = max(0, min($count - 1, $bus->current_point_index));
        $targetIdx = $this->nearestPointIndex($pts, (float) $targetStop->latitude, (float) $targetStop->longitude);

        if (($bus->direction === 1 && $busIdx <= $targetIdx) || ($bus->direction === -1 && $busIdx >= $targetIdx)) {
            $meters = $this->polylineDistanceMeters($pts, $busIdx, $targetIdx);
        } else {
            $endIdx = $bus->direction === 1 ? $count - 1 : 0;
            $meters = $this->polylineDistanceMeters($pts, $busIdx, $endIdx)
                + $this->polylineDistanceMeters($pts, $endIdx, $targetIdx);
        }

        $metersPerMinute = (self::AVERAGE_SPEED_KMH * 1000.0) / 60.0;
        $rawMinutes = ($meters / $metersPerMinute) * $line->trafficDelayFactor();

        return max(1, min(180, (int) ceil($rawMinutes)));
    }

    /**
     * Recherche les meilleurs itinéraires (directs ou avec 1 correspondance via hub_key).
     *
     * @param  Collection<int, BusLine>  $lines
     * @return array<int, array<string, mixed>>
     */
    public function findItineraries(Collection $lines, BusStop $origin, BusStop $destination): array
    {
        if ($origin->canonical_key === $destination->canonical_key) {
            return [];
        }

        $results = [];

        // 1. Itinéraires directs
        foreach ($lines as $line) {
            $stops = $line->stops->values();
            $fromIdx = $stops->search(fn (BusStop $s) => $s->canonical_key === $origin->canonical_key);
            $toIdx = $stops->search(fn (BusStop $s) => $s->canonical_key === $destination->canonical_key);

            if ($fromIdx !== false && $toIdx !== false && $fromIdx !== $toIdx) {
                $leg = $this->buildLeg($line, $stops, (int) $fromIdx, (int) $toIdx);
                $results[] = [
                    'origin' => $stops[(int) $fromIdx]->toApiArray(),
                    'destination' => $stops[(int) $toIdx]->toApiArray(),
                    'has_transfer' => false,
                    'transfer_stop' => null,
                    'total_duration_minutes' => $leg['duration_minutes'],
                    'total_fare_fcfa' => $leg['fare_fcfa'],
                    'legs' => [$leg],
                    '_key' => $line->id,
                ];
            }
        }

        // 2. Itinéraires avec 1 correspondance via un pôle hub_key
        if ($results === []) {
            foreach ($lines as $firstLine) {
                $firstStops = $firstLine->stops->values();
                $fromIdx = $firstStops->search(fn (BusStop $s) => $s->canonical_key === $origin->canonical_key);
                if ($fromIdx === false) {
                    continue;
                }

                foreach ($lines as $secondLine) {
                    if ($secondLine->id === $firstLine->id) {
                        continue;
                    }
                    $secondStops = $secondLine->stops->values();
                    $toIdx = $secondStops->search(fn (BusStop $s) => $s->canonical_key === $destination->canonical_key);
                    if ($toIdx === false) {
                        continue;
                    }

                    foreach ($firstStops as $h1 => $stopA) {
                        if (! $stopA->hub_key || $h1 === $fromIdx) {
                            continue;
                        }

                        $h2 = $secondStops->search(fn (BusStop $s) => $s->canonical_key === $stopA->canonical_key);
                        if ($h2 === false || $h2 === $toIdx) {
                            continue;
                        }

                        $leg1 = $this->buildLeg($firstLine, $firstStops, (int) $fromIdx, (int) $h1);
                        $leg2 = $this->buildLeg($secondLine, $secondStops, (int) $h2, (int) $toIdx);

                        $results[] = [
                            'origin' => $firstStops[(int) $fromIdx]->toApiArray(),
                            'destination' => $secondStops[(int) $toIdx]->toApiArray(),
                            'has_transfer' => true,
                            'transfer_stop' => $stopA->toApiArray(),
                            'total_duration_minutes' => $leg1['duration_minutes'] + self::TRANSFER_WAIT_MINUTES + $leg2['duration_minutes'],
                            'total_fare_fcfa' => $leg1['fare_fcfa'] + $leg2['fare_fcfa'],
                            'legs' => [$leg1, $leg2],
                            '_key' => $firstLine->id.'->'.$secondLine->id.':'.$stopA->hub_key,
                        ];
                    }
                }
            }
        }

        usort($results, fn (array $a, array $b) => $a['total_duration_minutes'] <=> $b['total_duration_minutes']);

        $unique = [];
        $seen = [];
        foreach ($results as $r) {
            $key = $r['_key'];
            unset($r['_key']);
            if (! isset($seen[$key])) {
                $seen[$key] = true;
                $unique[] = $r;
            }
            if (count($unique) >= 3) {
                break;
            }
        }

        return $unique;
    }

    /**
     * @param  Collection<int, BusStop>  $stops
     * @return array<string, mixed>
     */
    private function buildLeg(BusLine $line, Collection $stops, int $fromIdx, int $toIdx): array
    {
        $fromStop = $stops[$fromIdx];
        $toStop = $stops[$toIdx];
        $totalStops = $stops->count();
        $maxSegments = max(1, $totalStops - 1);
        $hops = max(1, min($maxSegments, abs($toIdx - $fromIdx)));
        $perSegment = $line->estimated_minutes / $maxSegments;
        $duration = max(3, min((int) ceil($line->estimated_minutes * 2.0), (int) ceil($hops * $perSegment * $line->trafficDelayFactor())));
        $fare = $this->estimateSegmentFare($line, $fromIdx, $toIdx, $totalStops);

        $pts = $line->route_points ?? [];
        if ($pts === []) {
            $segmentPoints = [
                ['latitude' => (float) $fromStop->latitude, 'longitude' => (float) $fromStop->longitude],
                ['latitude' => (float) $toStop->latitude, 'longitude' => (float) $toStop->longitude],
            ];
        } else {
            $i1 = $this->nearestPointIndex($pts, (float) $fromStop->latitude, (float) $fromStop->longitude);
            $i2 = $this->nearestPointIndex($pts, (float) $toStop->latitude, (float) $toStop->longitude);
            $segmentPoints = $i1 <= $i2
                ? array_slice($pts, $i1, $i2 - $i1 + 1)
                : array_reverse(array_slice($pts, $i2, $i1 - $i2 + 1));
        }

        return [
            'line' => [
                'id' => $line->id,
                'code' => $line->code,
                'name' => $line->name,
                'color_value' => $line->color_value,
                'traffic_level' => $line->traffic_level,
            ],
            'from_stop' => $fromStop->toApiArray(),
            'to_stop' => $toStop->toApiArray(),
            'stop_count' => $hops,
            'duration_minutes' => $duration,
            'fare_fcfa' => $fare,
            'segment_points' => array_values($segmentPoints),
        ];
    }
}
