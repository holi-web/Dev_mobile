# API Tokpa-Tokpa Live

Liste des routes définies dans `routes/api.php`.

- Préfixe : `/api/v1` (`/api` est le préfixe par défaut de Laravel).
- Accès « Connecté » : envoyer l’en-tête `Authorization: Bearer <token>` (Sanctum).

## Santé

| Méthode | Route | Accès | Rôle de la route |
|---|---|---|---|
| GET | `/health` | Public | Vérifier que l’API répond |

## Authentification

| Méthode | Route | Accès | Rôle de la route |
|---|---|---|---|
| POST | `/auth/register` | Public | Inscription |
| POST | `/auth/register-driver` | Public | Inscription d’un chauffeur |
| POST | `/auth/login` | Public | Connexion |
| GET | `/auth/me` | Connecté | Utilisateur connecté |
| POST | `/auth/logout` | Connecté | Déconnexion |

## Réseau

| Méthode | Route | Accès | Rôle de la route |
|---|---|---|---|
| GET | `/lines` | Public | Liste des lignes |
| GET | `/lines/{line}` | Public | Détail d’une ligne |
| GET | `/lines/{line}/traffic` | Public | Trafic d’une ligne |
| POST | `/lines/{line}/traffic` | Connecté | Signaler le trafic |
| GET | `/stops` | Public | Liste des arrêts |
| GET | `/stops/nearest` | Public | Arrêts les plus proches |
| GET | `/itineraries` | Public | Itinéraires |
| GET | `/safety/emergencies` | Public | Urgences |

## Bus

| Méthode | Route | Accès | Rôle de la route |
|---|---|---|---|
| GET | `/buses` | Public | Liste des bus |
| GET | `/buses/{bus}` | Public | Détail d’un bus |
| POST | `/buses` | Chauffeur, admin | Ajouter un bus |
| PATCH | `/buses/{bus}` | Chauffeur, admin | Modifier un bus |
| POST | `/buses/{bus}/location` | Chauffeur, admin | Mettre à jour la position |
| POST | `/buses/{bus}/advance` | Chauffeur, admin | Faire avancer le bus |
| DELETE | `/buses/{bus}` | Chauffeur, admin | Supprimer un bus |

## Favoris et demandes

| Méthode | Route | Accès | Rôle de la route |
|---|---|---|---|
| GET | `/favorites` | Connecté | Mes favoris |
| POST | `/favorites/{line}` | Connecté | Ajouter un favori |
| DELETE | `/favorites/{line}` | Connecté | Retirer un favori |
| POST | `/driver-reports` | Passager | Signaler un chauffeur |
| POST | `/waiting-requests` | Passager | Créer une demande d’attente |
| GET | `/waiting-requests` | Chauffeur | Voir les demandes d’attente |

## Statistiques et administration

| Méthode | Route | Accès | Rôle de la route |
|---|---|---|---|
| GET | `/stats/overview` | Chauffeur, admin | Vue d’ensemble |
| GET | `/admin/driver-reports` | Admin | Liste des signalements |
| PATCH | `/admin/driver-reports/{reportId}` | Admin | Traiter un signalement |
| GET | `/admin/drivers` | Admin | Liste des chauffeurs |
| PATCH | `/admin/drivers/{driverId}/approval` | Admin | Approuver un chauffeur |
| PATCH | `/admin/drivers/{driverId}/suspension` | Admin | Gérer la suspension d’un chauffeur |
