# Tokpa-Tokpa Live — Back-end Laravel API 🇧🇯

API REST **Laravel 13 + Sanctum** pour la gestion et le suivi en temps réel des bus **Tokpa-Tokpa** dans le **sud du Bénin**, conçue pour fonctionner directement avec l'application Flutter [`../tokpa_live`](file:///D:/Tokpa-tokpa/tokpa_live).

## Démarrage rapide

```powershell
cd D:\Tokpa-tokpa\Tokpa_backend

# 1. Créer les tables et charger le réseau Sud-Bénin (5 lignes, 8 bus, comptes démo)
php artisan migrate:fresh --seed

# 2. Lancer le serveur API local
php artisan serve --host=0.0.0.0 --port=8000
```

> Depuis l'émulateur Android, l'API locale est accessible sur **`http://10.0.2.2:8000/api/v1`**.  
> Depuis un navigateur / Postman / Windows : **`http://127.0.0.1:8000/api/v1`**.

## Comptes de démonstration (seedés)

| Rôle | Email | Téléphone | Mot de passe |
| :--- | :--- | :--- | :--- |
| **Admin** | `admin@tokpalive.bj` | `+2290190000001` | `password123` |
| **Chauffeur** | `chauffeur@tokpalive.bj` | `+2290190000002` | `password123` |
| **Passager** | `passager@tokpalive.bj` | `+2290190000003` | `password123` |

## Endpoints principaux (`/api/v1`)

### Publics
| Méthode | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | Statut de l'API |
| `GET` | `/lines` | Toutes les lignes (`?q=`, `?traffic_level=`) avec arrêts & tracé GPS |
| `GET` | `/lines/{line}` | Détails complets d'une ligne + bus actifs |
| `GET` | `/lines/{line}/traffic` | Niveau de trafic actuel + derniers signalements |
| `GET` | `/stops` | Tous les arrêts (`?q=`, `?zone=`, `?line_id=`, `?unique=1`) |
| `GET` | `/stops/nearest?lat=&lng=` | Arrêt le plus proche (`&line_id=` optionnel) |
| `GET` | `/itineraries?origin_id=&destination_id=` | Itinéraires directs ou avec 1 correspondance (pôles `hub_key`) |
| `GET` | `/buses` | Flotte active (`?line_id=`, `?status=`, `?target_stop_id=`) |
| `GET` | `/buses/{bus}` | Détails d'un bus + ETA vers chaque arrêt de sa ligne |
| `GET` | `/safety/emergencies` | Numéros d'urgence Bénin (`117`, `166`, `118`, `112`) |

### Authentification (Sanctum Bearer Token)
| Méthode | Endpoint | Description |
| :--- | :--- | :--- |
| `POST` | `/auth/register` | Inscription passager (`name`, `email`, `phone?`, `password`, `password_confirmation`) |
| `POST` | `/auth/login` | Connexion par `email` ou `phone` + `password` |
| `GET` | `/auth/me` | Profil connecté |
| `POST` | `/auth/logout` | Révocation du token courant |

### Protégés — Passagers, Chauffeurs, Admins (`auth:sanctum`)
| Méthode | Endpoint | Description |
| :--- | :--- | :--- |
| `POST` | `/lines/{line}/traffic` | Signaler le trafic (`fluide`, `ralenti`, `bouchon`, `note?`) |
| `GET` | `/favorites` | Lignes favorites de l'utilisateur |
| `POST` | `/favorites/{line}` | Ajouter une ligne aux favoris |
| `DELETE` | `/favorites/{line}` | Retirer une ligne des favoris |
| `GET` | `/reservations` | Mes billets (ou tous les billets pour chauffeur/admin) |
| `POST` | `/reservations` | Réserver une ou plusieurs places (transaction atomique + décrémentation) |
| `GET` | `/reservations/{code}` | Détails d'un billet par son code (`TK-XXXXXX`) |
| `POST` | `/reservations/{code}/cancel` | Annuler un billet confirmé et restaurer les places |

### Protégés — Chauffeurs & Admins uniquement (`role:driver,admin`)
| Méthode | Endpoint | Description |
| :--- | :--- | :--- |
| `POST` | `/buses` | Mettre un nouveau Tokpa-Tokpa en service |
| `PATCH` | `/buses/{bus}` | Modifier statut, places, sens, chauffeur, ligne |
| `POST` | `/buses/{bus}/location` | Envoyer la position GPS (`latitude`, `longitude`, `direction`) |
| `POST` | `/buses/{bus}/advance` | Avancer le bus d'un point sur la polyline |
| `DELETE` | `/buses/{bus}` | Retirer un véhicule |
| `POST` | `/reservations/{code}/board` | Valider l'embarquement d'un passager |
| `GET` | `/stats/overview` | Statistiques globales (flotte, billets, chiffre simulé FCFA, trafic) |

## Structure du code

```text
Tokpa_backend/
├── app/
│   ├── Http/
│   │   ├── Controllers/Api/
│   │   │   ├── AuthController.php
│   │   │   ├── BusController.php
│   │   │   ├── BusLineController.php
│   │   │   ├── FavoriteAndStatsController.php
│   │   │   ├── ReservationController.php
│   │   │   └── StopAndItineraryController.php
│   │   └── Middleware/EnsureUserRole.php
│   ├── Models/ (User, BusLine, BusStop, Bus, Reservation, TrafficReport)
│   └── Services/RoutingService.php
├── database/
│   ├── migrations/
│   └── seeders/SouthBeninNetworkSeeder.php
├── routes/api.php
└── tests/Feature/TokpaApiTest.php
```

## Lancer les tests

```powershell
php artisan test
```
