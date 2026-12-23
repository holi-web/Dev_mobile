<?php

namespace App\Console\Commands;

use App\Models\Bus;
use App\Models\BusLine;
use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Hash;

class SimulateTraffic extends Command
{
    protected $signature = 'tokpa:simulate-traffic
        {--per-line=3 : Nombre de bus simulés par ligne}
        {--line= : Limiter à une ligne (id ou code)}
        {--watch : Faire avancer les bus en continu pour garder le trafic « en ligne »}
        {--interval=20 : Secondes entre deux mises à jour GPS (mode --watch)}
        {--reset : Supprimer les bus simulés avant de recréer}';

    protected $description = 'Génère un trafic de chauffeurs simulés avec positions GPS réparties le long des lignes (pour tester la carte et la liste des chauffeurs proches).';

    /** @var array<string, float> */
    private array $progress = [];

    /** @var array<string, int> */
    private array $directions = [];

    public function handle(): int
    {
        $lines = BusLine::query()
            ->when(
                $this->option('line'),
                fn ($query, $value) => $query->where('id', $value)->orWhere('code', $value),
            )
            ->orderBy('id')
            ->get();

        if ($lines->isEmpty()) {
            $this->error('Aucune ligne trouvée. Lance `php artisan migrate --seed` d’abord.');

            return self::FAILURE;
        }

        if ($this->option('reset')) {
            $removed = Bus::query()->where('id', 'like', 'sim_%')->delete();
            User::query()->where('email', 'like', 'sim.driver.%@tokpalive.bj')->delete();
            $this->line("  <comment>↺</comment> {$removed} bus simulés supprimés.");
        }

        $perLine = max(1, (int) $this->option('per-line'));
        $created = 0;

        foreach ($lines as $line) {
            $points = $this->routePoints($line);

            if (count($points) < 2) {
                $this->warn("  Ligne {$line->code} ignorée : tracé GPS insuffisant.");

                continue;
            }

            for ($i = 1; $i <= $perLine; $i++) {
                $slug = sprintf('%s_%02d', strtolower($line->code), $i);
                $driver = $this->driverFor($slug, $line, $i);
                $position = $this->pointAt($points, $i / ($perLine + 1));

                $bus = Bus::updateOrCreate(
                    ['id' => "sim_{$slug}"],
                    [
                        'plate' => strtoupper("SIM {$line->code}{$i}"),
                        'line_id' => $line->id,
                        'driver_id' => $driver->id,
                        'driver_name' => $driver->name,
                        'capacity' => 18,
                        'seats_remaining' => (18 - ($i * 3)) % 18,
                        'current_point_index' => 0,
                        'direction' => 1,
                        'status' => ['disponible', 'presque_plein', 'disponible'][$i % 3],
                        'latitude' => $position['latitude'],
                        'longitude' => $position['longitude'],
                        'is_active' => true,
                        'last_position_at' => now(),
                    ],
                );

                $this->progress[$bus->id] = $i / ($perLine + 1);
                $this->directions[$bus->id] = 1;
                $created++;

                $this->line(sprintf(
                    '  <info>●</info> %s (%s) — %s @ %.5f, %.5f',
                    $bus->plate,
                    $line->code,
                    $bus->driver_name,
                    $bus->latitude,
                    $bus->longitude,
                ));
            }
        }

        $this->newLine();
        $this->info("{$created} chauffeurs simulés sont visibles sur /buses?online_only=1.");

        if (! $this->option('watch')) {
            $this->line('Astuce : relance avec --watch pour les faire rouler et garder le trafic en ligne.');

            return self::SUCCESS;
        }

        $interval = max(5, (int) $this->option('interval'));
        $this->line("Avancement continu toutes les {$interval}s — Ctrl+C pour arrêter.");

        while (true) {
            sleep($interval);
            $this->advance($lines);
        }
    }

    /**
     * @param  \Illuminate\Support\Collection<int, BusLine>  $lines
     */
    private function advance($lines): void
    {
        foreach ($lines as $line) {
            $points = $this->routePoints($line);

            if (count($points) < 2) {
                continue;
            }

            foreach ($this->progress as $busId => $progress) {
                $bus = Bus::query()->find($busId);

                if ($bus === null || $bus->line_id !== $line->id) {
                    continue;
                }

                $direction = $this->directions[$busId] ?? 1;
                $progress += 0.035 * $direction;

                if ($progress >= 1.0) {
                    $progress = 1.0;
                    $this->directions[$busId] = -1;
                } elseif ($progress <= 0.0) {
                    $progress = 0.0;
                    $this->directions[$busId] = 1;
                }

                $this->progress[$busId] = $progress;
                $position = $this->pointAt($points, $progress);

                $bus->forceFill([
                    'latitude' => $position['latitude'],
                    'longitude' => $position['longitude'],
                    'direction' => $this->directions[$busId],
                    'last_position_at' => now(),
                    'is_active' => true,
                ])->save();
            }

            unset($progress);
        }

        $this->line('  <comment>↻</comment> '.now()->format('H:i:s').' — positions mises à jour.');
    }

    private function driverFor(string $slug, BusLine $line, int $index): User
    {
        $name = $this->driverName($line, $index);

        $driver = User::query()->firstOrCreate(
            ['email' => "sim.driver.{$slug}@tokpalive.bj"],
            [
                'name' => $name,
                'phone' => null,
                'password' => Hash::make('password123'),
                'role' => 'driver',
                'is_approved' => true,
            ],
        );

        $driver->forceFill([
            'role' => 'driver',
            'is_approved' => true,
            'is_suspended' => false,
        ])->save();

        return $driver;
    }

    private function driverName(BusLine $line, int $index): string
    {
        $first = ['Koffi', 'Sèna', 'Yannick', 'Romaric', 'Félicien', 'Brice', 'Gérard', 'Ismaël', 'Arnaud', 'Marius'];
        $last = ['Mensah', 'Dossou', 'Hounkpatin', 'Tossou', 'Agossou', 'Zinsou', 'Koudjo', 'Bio', 'Ahouandjinou', 'Sossou'];

        $seed = crc32($line->code.$index);

        return $first[$seed % count($first)].' '.$last[intdiv($seed, 7) % count($last)];
    }

    /**
     * @return array<int, array{latitude: float, longitude: float}>
     */
    private function routePoints(BusLine $line): array
    {
        return collect($line->route_points ?? [])
            ->map(fn ($point) => [
                'latitude' => (float) ($point['latitude'] ?? 0),
                'longitude' => (float) ($point['longitude'] ?? 0),
            ])
            ->filter(fn (array $point) => $point['latitude'] !== 0.0 || $point['longitude'] !== 0.0)
            ->values()
            ->all();
    }

    /**
     * Point interpolé à la fraction $t (0 → départ, 1 → terminus) du tracé.
     *
     * @param  array<int, array{latitude: float, longitude: float}>  $points
     * @return array{latitude: float, longitude: float}
     */
    private function pointAt(array $points, float $t): array
    {
        $segments = [];
        $total = 0.0;

        for ($i = 1; $i < count($points); $i++) {
            $from = $points[$i - 1];
            $to = $points[$i];
            $length = hypot(
                $to['latitude'] - $from['latitude'],
                $to['longitude'] - $from['longitude'],
            );

            if ($length <= 0.0) {
                continue;
            }

            $segments[] = ['from' => $from, 'to' => $to, 'length' => $length];
            $total += $length;
        }

        if ($total <= 0.0 || $segments === []) {
            return $points[0];
        }

        $target = max(0.0, min(1.0, $t)) * $total;

        foreach ($segments as $segment) {
            if ($target <= $segment['length']) {
                $ratio = $target / $segment['length'];

                return [
                    'latitude' => $segment['from']['latitude'] + ($segment['to']['latitude'] - $segment['from']['latitude']) * $ratio,
                    'longitude' => $segment['from']['longitude'] + ($segment['to']['longitude'] - $segment['from']['longitude']) * $ratio,
                ];
            }

            $target -= $segment['length'];
        }

        return $points[count($points) - 1];
    }
}
