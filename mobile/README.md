# Topka-Go

Application Flutter de mobilité Topka-Go au Bénin.

## Aperçu dans un navigateur

Avec Flutter installé, lance l’application Web sans Android Studio ni émulateur :

```bash
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 7357
```

Puis ouvre <http://127.0.0.1:7357> dans Firefox. Garde la commande active pour conserver l’aperçu et le rechargement à chaud.

## API des lignes et arrêts

L’accueil et l’onglet **Lignes** chargent les lignes et arrêts depuis `GET /api/v1/lines` et `GET /api/v1/stops?unique=1`. Par défaut, Flutter Web utilise `http://127.0.0.1:8000/api/v1`; l’émulateur Android utilise `http://10.0.2.2:8000/api/v1`.

La recherche utilise les arrêts géolocalisés de l’API. Les cartes interactives affichent les tuiles OpenStreetMap et nécessitent une connexion Internet. Pour la production, choisir un fournisseur de tuiles adapté au trafic prévu et respecter la [politique d’utilisation des tuiles OpenStreetMap](https://operations.osmfoundation.org/policies/tiles/).

Le backend de démonstration est dans le worktree voisin `../autobus-backend/tokpa_backend/`. Pour le préparer une première fois :

```bash
cd ../autobus-backend/tokpa_backend
composer install
cp .env.example .env
php artisan key:generate
touch database/database.sqlite
php artisan migrate --seed
php artisan serve --host 0.0.0.0 --port 8000
```

Garde le serveur Laravel actif pendant l’utilisation de l’application. Pour changer l’adresse de l’API, lance Flutter avec `--dart-define=API_BASE_URL=https://adresse-de-ton-api/api/v1`. Le réseau Android en HTTP est autorisé uniquement pour les builds de débogage.

## Connexion et espace administrateur

Les passagers peuvent créer un compte depuis **Pas encore de compte ? S’inscrire** sur l’écran de connexion. L’inscription demande le nom, l’e-mail, un téléphone facultatif et un mot de passe; le compte est créé avec le rôle passager et la session est ouverte automatiquement. Les conducteurs peuvent choisir **Conducteur**, saisir leur matricule et sélectionner une ligne. Leur compte et leur véhicule restent inactifs jusqu’à l’approbation par un administrateur; les identifiants chauffeur ne fonctionnent qu’après cette approbation. Les espaces admin nécessitent un compte existant.

Depuis le tableau chauffeur, **Navigation** ouvre l’itinéraire et **Signaler un incident** ouvre le formulaire. L’application permet de consulter les lignes, les arrêts et les itinéraires; elle ne propose pas de réservation, de billet, de code QR ni de paiement.

Le tableau admin charge les signalements et les chauffeurs du backend. Il affiche les matricules inscrits et permet d’approuver les nouveaux conducteurs; cette approbation active leur véhicule. La prise en charge, la clôture ou le classement d’un signalement ainsi que la suspension/réactivation d’un chauffeur sont également enregistrés via l’API. En mode invité, l’écran admin conserve un jeu de données fictif local, clairement signalé comme démo.

Comptes locaux de démonstration (mot de passe commun `password123`) :

| Rôle | E-mail |
| --- | --- |
| Administrateur | `admin@tokpalive.bj` |
| Chauffeur | `chauffeur@tokpalive.bj` |
| Passager | `passager@tokpalive.bj` |

Ces comptes et mots de passe sont destinés au développement local, jamais à la production. Le suivi GPS en direct reste une simulation; aucun nombre de places disponibles en temps réel ni siège attribué n’est affiché. Les fonctions de réservation et de paiement ne sont pas disponibles.
