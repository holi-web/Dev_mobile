import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:autobus_app/main.dart';
import 'package:autobus_app/data/transit_api.dart';

Future<void> _pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets('requires a valid login before opening the driver space', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/waiting-requests')) {
          return http.Response(
            jsonEncode({'data': [], 'count': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, endsWith('/auth/login'));
        return http.Response(
          jsonEncode({
            'token': 'driver-token',
            'user': {
              'id': 2,
              'name': 'Chauffeur Démo',
              'email': 'chauffeur@tokpalive.bj',
              'role': 'driver',
              'is_suspended': false,
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(AutobusApp(apiClient: apiClient));

    expect(find.text('TOPKA-GO'), findsOneWidget);
    expect(find.text('Bonjour, Oholiab 👋'), findsOneWidget);

    await tester.tap(find.text('Profil'));
    await _pumpTransition(tester);
    await tester.tap(find.text('Chauffeur'));
    await _pumpTransition(tester);
    expect(find.text('COMPTES DE DÉMONSTRATION'), findsOneWidget);
    await tester.ensureVisible(find.text('Chauffeur').last);
    await tester.tap(find.text('Chauffeur').last);
    await tester.ensureVisible(find.text('Se connecter'));
    await tester.tap(find.text('Se connecter'));
    await _pumpTransition(tester);

    expect(find.text('ESPACE CHAUFFEUR'), findsOneWidget);
    expect(find.text('Démarrer ma tournée'), findsOneWidget);
  });

  testWidgets('revokes a session when login role does not match', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var logoutRequested = false;
    var authenticated = false;
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'token': 'passenger-token',
              'user': {
                'id': 1,
                'name': 'Passager Démo',
                'email': 'passager@tokpalive.bj',
                'role': 'passenger',
                'is_suspended': false,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        logoutRequested = request.url.path.endsWith('/auth/logout');
        return http.Response(
          jsonEncode({'message': 'Déconnexion réussie.'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          apiClient: apiClient,
          requiredRole: 'admin',
          onAuthenticated: (_) => authenticated = true,
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextField).first,
      'passager@tokpalive.bj',
    );
    await tester.enterText(find.byType(TextField).last, 'password123');
    await tester.ensureVisible(find.text('Se connecter'));
    await tester.tap(find.text('Se connecter'));
    await _pumpTransition(tester);

    expect(find.text('Ce compte n’a pas accès à cet espace.'), findsOneWidget);
    expect(logoutRequested, isTrue);
    expect(authenticated, isFalse);
  });

  testWidgets('registers a passenger and signs them in', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        expect(request.url.path, endsWith('/auth/register'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['name'], 'Aïcha Hounsinou');
        expect(body['email'], 'aicha@example.com');
        expect(body['phone'], '+229 0190000000');
        expect(body['password'], 'secret123');
        expect(body['password_confirmation'], 'secret123');
        expect(body.containsKey('role'), isFalse);
        return http.Response(
          jsonEncode({
            'token': 'new-passenger-token',
            'user': {
              'id': 42,
              'name': 'Aïcha Hounsinou',
              'email': 'aicha@example.com',
              'role': 'passenger',
              'is_suspended': false,
            },
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(AutobusApp(apiClient: apiClient));
    await tester.tap(find.text('Profil'));
    await _pumpTransition(tester);
    await tester.tap(find.text('Connexion'));
    await _pumpTransition(tester);
    await tester.ensureVisible(find.text('Pas encore de compte ? S’inscrire'));
    await tester.tap(find.text('Pas encore de compte ? S’inscrire'));
    await _pumpTransition(tester);

    expect(find.text('Créer un compte'), findsOneWidget);
    final signUpFields = find.descendant(
      of: find.byType(SignUpPage),
      matching: find.byType(TextField),
    );
    await tester.enterText(signUpFields.at(0), 'Aïcha Hounsinou');
    await tester.enterText(signUpFields.at(1), 'aicha@example.com');
    await tester.enterText(signUpFields.at(2), '+229 0190000000');
    await tester.enterText(signUpFields.at(3), 'secret123');
    await tester.enterText(signUpFields.at(4), 'secret123');
    await tester.ensureVisible(find.text('Créer mon compte'));
    await tester.tap(find.text('Créer mon compte'));
    await _pumpTransition(tester);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Créer un compte'), findsNothing);
    await tester.tap(find.text('Profil'));
    await _pumpTransition(tester);
    expect(find.text('Aïcha Hounsinou'), findsOneWidget);
    expect(find.text('aicha@example.com'), findsOneWidget);
  });

  testWidgets('driver signup sends vehicle details and waits for approval', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'L1',
                  'code': 'L1',
                  'name': 'Ligne Calavi',
                  'corridor': 'Calavi - Cotonou',
                  'fare_fcfa': 400,
                  'stops': [],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/stops')) {
          return http.Response(
            jsonEncode({'data': [], 'count': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, endsWith('/auth/register-driver'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['name'], 'Zola Adande');
        expect(body['email'], 'zola@example.com');
        expect(body['plate'], 'AB 123 CD');
        expect(body['line_id'], 'L1');
        expect(body['password_confirmation'], 'secret123');
        expect(body.containsKey('role'), isFalse);
        return http.Response(
          jsonEncode({
            'message': 'En attente de validation',
            'data': {
              'user': {
                'id': 42,
                'name': 'Zola Adande',
                'email': 'zola@example.com',
                'role': 'driver',
                'is_approved': false,
              },
              'vehicle': {
                'id': 'b_driver_42',
                'plate': 'AB 123 CD',
                'line_id': 'L1',
                'is_active': false,
              },
            },
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(AutobusApp(apiClient: apiClient));
    await tester.tap(find.text('Profil'));
    await _pumpTransition(tester);
    await tester.tap(find.text('Connexion'));
    await _pumpTransition(tester);
    await tester.ensureVisible(find.text('Pas encore de compte ? S’inscrire'));
    await tester.tap(find.text('Pas encore de compte ? S’inscrire'));
    await _pumpTransition(tester);
    await tester.tap(find.text('Conducteur'));
    await _pumpTransition(tester);

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await _pumpTransition(tester);
    await tester.tap(find.text('L1 • Ligne Calavi'));
    await _pumpTransition(tester);

    final signUpFields = find.descendant(
      of: find.byType(SignUpPage),
      matching: find.byType(TextField),
    );
    await tester.enterText(signUpFields.at(0), 'Zola Adande');
    await tester.enterText(signUpFields.at(1), 'zola@example.com');
    await tester.enterText(signUpFields.at(3), 'AB 123 CD');
    await tester.enterText(signUpFields.at(4), 'secret123');
    await tester.enterText(signUpFields.at(5), 'secret123');
    await tester.ensureVisible(find.text('Créer mon compte'));
    await tester.tap(find.text('Créer mon compte'));
    await _pumpTransition(tester);

    expect(find.text('Demande envoyée'), findsOneWidget);
    expect(find.textContaining('AB 123 CD'), findsOneWidget);
    expect(
      find.textContaining('en attente de validation par un administrateur'),
      findsOneWidget,
    );
  });

  testWidgets(
    'lets an admin review reports and suspend a driver in demo mode',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: AdminDashboard())),
      );

      expect(find.text('Supervision du réseau'), findsOneWidget);
      expect(find.text('Signalements chauffeurs'), findsOneWidget);
      expect(find.text('Conduite dangereuse'), findsOneWidget);

      await tester.ensureVisible(find.text('Examiner').first);
      await tester.tap(find.text('Examiner').first);
      await tester.pumpAndSettle();
      expect(find.text('INC-204 • Conduite dangereuse'), findsOneWidget);
      await tester.tap(find.text('Prendre en charge'));
      await tester.pumpAndSettle();
      expect(find.text('EN COURS'), findsOneWidget);

      await tester.ensureVisible(find.text('Examiner').first);
      await tester.tap(find.text('Examiner').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clôturer le signalement'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tout voir'));
      await tester.tap(find.text('Tout voir'));
      await tester.pumpAndSettle();
      expect(find.text('TRAITÉ'), findsOneWidget);

      await tester.ensureVisible(find.text('Suspendre').first);
      await tester.tap(find.text('Suspendre').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmer la suspension'));
      await tester.pumpAndSettle();
      expect(find.text('CHAUFFEUR SUSPENDU'), findsOneWidget);
    },
  );

  testWidgets('admin actions are saved through the API', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var reportStatus = 'open';
    var driverSuspended = false;
    var driverApproved = false;
    Map<String, Object?> report() => {
      'id': 21,
      'category': 'dangerous_driving',
      'description': 'Vitesse excessive signalée sur la ligne.',
      'status': reportStatus,
      'priority': 'high',
      'admin_note': null,
      'created_at': '2026-12-23T12:00:00+00:00',
      'reporter': {'id': 1, 'name': 'Passager Démo'},
      'driver': {
        'id': 2,
        'name': 'Chauffeur Démo',
        'is_suspended': driverSuspended,
      },
      'bus': {'id': 'bus-1', 'plate': 'BT 4521 RB', 'line_id': 'L1'},
    };

    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'token': 'admin-token',
              'user': {
                'id': 3,
                'name': 'Administrateur Démo',
                'email': 'admin@tokpalive.bj',
                'role': 'admin',
                'is_suspended': false,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/admin/driver-reports') &&
            request.method == 'GET') {
          expect(request.headers['authorization'], 'Bearer admin-token');
          return http.Response(
            jsonEncode({
              'data': [report()],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/admin/drivers') &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 2,
                  'name': 'Chauffeur Démo',
                  'email': 'chauffeur@tokpalive.bj',
                  'phone': null,
                  'is_suspended': driverSuspended,
                  'is_approved': driverApproved,
                  'active_buses_count': driverApproved ? 1 : 0,
                  'vehicles': [
                    {
                      'plate': 'BT 4521 RB',
                      'line_id': 'L1',
                      'is_active': driverApproved,
                    },
                  ],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/admin/drivers/2/approval')) {
          driverApproved = true;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 2,
                'name': 'Chauffeur Démo',
                'email': 'chauffeur@tokpalive.bj',
                'phone': null,
                'is_suspended': driverSuspended,
                'is_approved': true,
                'active_buses_count': 1,
                'vehicles': [
                  {'plate': 'BT 4521 RB', 'line_id': 'L1', 'is_active': true},
                ],
              },
              'message': 'Compte approuvé',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/admin/driver-reports/21')) {
          reportStatus =
              (jsonDecode(request.body) as Map<String, dynamic>)['status']
                  as String;
          return http.Response(
            jsonEncode({'data': report(), 'message': 'Signalement mis à jour'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/admin/drivers/2/suspension')) {
          driverSuspended =
              (jsonDecode(request.body) as Map<String, dynamic>)['is_suspended']
                  as bool;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 2,
                'name': 'Chauffeur Démo',
                'is_suspended': driverSuspended,
              },
              'message': 'Statut mis à jour',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'message': 'Route inattendue'}),
          404,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(AutobusApp(apiClient: apiClient));
    await tester.tap(find.text('Profil'));
    await _pumpTransition(tester);
    await tester.tap(find.text('Administrateur'));
    await _pumpTransition(tester);
    await tester.ensureVisible(find.text('Admin'));
    await tester.tap(find.text('Admin'));
    await tester.ensureVisible(find.text('Se connecter'));
    await tester.tap(find.text('Se connecter'));
    await _pumpTransition(tester);
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Connecté au serveur : les décisions sont enregistrées.'),
      findsOneWidget,
    );
    expect(find.text('Conduite dangereuse'), findsOneWidget);
    expect(find.textContaining('BT 4521 RB'), findsNWidgets(2));
    expect(find.text('Inscription en attente de validation'), findsOneWidget);
    await tester.ensureVisible(find.text('Approuver').first);
    await tester.tap(find.text('Approuver').first);
    await _pumpTransition(tester);
    await tester.tap(find.text('Approuver').last);
    await _pumpTransition(tester);
    expect(driverApproved, isTrue);
    expect(find.text('Inscription en attente de validation'), findsNothing);

    await tester.ensureVisible(find.text('Examiner').first);
    await tester.tap(find.text('Examiner').first);
    await _pumpTransition(tester);
    await tester.tap(find.text('Prendre en charge'));
    await _pumpTransition(tester);
    expect(reportStatus, 'in_progress');
    expect(find.text('EN COURS'), findsOneWidget);

    await tester.ensureVisible(find.text('Suspendre').first);
    await tester.tap(find.text('Suspendre').first);
    await _pumpTransition(tester);
    await tester.tap(find.text('Confirmer la suspension'));
    await _pumpTransition(tester);
    expect(driverSuspended, isTrue);
    expect(find.text('CHAUFFEUR SUSPENDU'), findsOneWidget);
  });

  testWidgets('driver quick actions open working destinations', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: DriverDashboard()));

    await tester.ensureVisible(find.text('Démarrer ma tournée'));
    await tester.tap(find.text('Démarrer ma tournée'));
    await _pumpTransition(tester);
    expect(
      find.text('Connectez-vous comme chauffeur pour partager votre GPS.'),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Navigation'));
    await tester.tap(find.text('Navigation'));
    await _pumpTransition(tester);
    expect(find.text('Navigation de tournée'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    expect(find.text('Valider un billet'), findsNothing);

    await tester.ensureVisible(find.text('Signaler un incident'));
    await tester.tap(find.text('Signaler un incident'));
    await _pumpTransition(tester);
    expect(find.text('Décrire un incident'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await _pumpTransition(tester);
    await tester.tap(find.text('Panne du véhicule').last);
    await _pumpTransition(tester);
    await tester.enterText(
      find.byType(TextField).first,
      'Le véhicule est en panne sur la ligne.',
    );
    await tester.ensureVisible(find.text('Préparer le signalement'));
    await tester.tap(find.text('Préparer le signalement'));
    await _pumpTransition(tester);
    expect(
      find.textContaining('n’est pas encore relié au serveur'),
      findsOneWidget,
    );
  });

  testWidgets('shared header does not show the demo preview badge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const AutobusApp());

    expect(find.text('APERÇU DÉMO'), findsNothing);
  });

  testWidgets('does not offer tickets or reservations', (tester) async {
    await tester.pumpWidget(const AutobusApp());

    expect(find.text('Billets'), findsNothing);
    expect(find.text('Mes billets'), findsNothing);
    expect(find.text('Réserver'), findsNothing);
    expect(find.text('Départs disponibles'), findsNothing);
    expect(find.text('Paiement en présentiel'), findsNothing);
    expect(find.text('Confirmer la réservation'), findsNothing);
    expect(find.textContaining('billet'), findsNothing);
    expect(find.byIcon(Icons.qr_code_2_rounded), findsNothing);
  });

  testWidgets('shows nearby GPS drivers for the selected line', (tester) async {
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'L1',
                  'code': 'L1',
                  'name': 'Calavi ⇄ Dantokpa',
                  'corridor': 'Abomey-Calavi – Cotonou',
                  'fare_fcfa': 400,
                  'stops': [
                    {
                      'id': 'l1_uac',
                      'line_id': 'L1',
                      'name': 'UAC',
                      'zone': 'Abomey-Calavi',
                      'latitude': 6.4184,
                      'longitude': 2.3418,
                    },
                    {
                      'id': 'l1_dantokpa',
                      'line_id': 'L1',
                      'name': 'Dantokpa',
                      'zone': 'Cotonou',
                      'latitude': 6.3712,
                      'longitude': 2.4317,
                    },
                  ],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/stops')) {
          return http.Response(
            jsonEncode({'data': [], 'count': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, endsWith('/buses'));
        expect(request.url.queryParameters['line_id'], 'L1');
        expect(request.url.queryParameters['online_only'], '1');
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'bus-1',
                'plate': 'BT 123 RB',
                'line_id': 'L1',
                'driver_id': 2,
                'driver_name': 'Koffi Mensah',
                'is_active': true,
                'latitude': 6.419,
                'longitude': 2.342,
                'last_position_at': DateTime.now().toIso8601String(),
              },
            ],
            'count': 1,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);
    final position = Position(
      longitude: 2.3418,
      latitude: 6.4184,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 10,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TrackingPage(
          apiClient: apiClient,
          sessionProvider: () => null,
          onLogin: () async {},
          locationProvider: () async => position,
          positionStreamProvider: () => const Stream<Position>.empty(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('Koffi Mensah'), findsOneWidget);
    expect(find.text('Véhicule BT 123 RB • L1'), findsOneWidget);
    expect(find.text('Choisissez un chauffeur'), findsOneWidget);
    expect(find.textContaining('paiement'), findsOneWidget);
    expect(
      find.text(
        'Aucun paiement dans l’application. Le règlement se fait en présentiel '
        'auprès du chauffeur.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('passenger picks a driver and signals their presence to them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Map<String, dynamic>? sentBody;
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'L1',
                  'code': 'L1',
                  'name': 'Calavi ⇄ Dantokpa',
                  'corridor': 'Abomey-Calavi – Cotonou',
                  'fare_fcfa': 400,
                  'stops': [],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/stops')) {
          return http.Response(
            jsonEncode({'data': [], 'count': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/buses')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'bus-1',
                  'plate': 'BT 123 RB',
                  'line_id': 'L1',
                  'driver_id': 2,
                  'driver_name': 'Koffi Mensah',
                  'is_active': true,
                  'latitude': 6.419,
                  'longitude': 2.342,
                  'last_position_at': DateTime.now().toIso8601String(),
                },
                {
                  'id': 'bus-2',
                  'plate': 'AX 9999 RB',
                  'line_id': 'L1',
                  'driver_id': 5,
                  'driver_name': 'Sèna Dossou',
                  'is_active': true,
                  'latitude': 6.400,
                  'longitude': 2.360,
                  'last_position_at': DateTime.now().toIso8601String(),
                },
              ],
              'count': 2,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, endsWith('/waiting-requests'));
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'message': 'Votre présence a été signalée.',
            'data': {
              'id': 1,
              'line_id': 'L1',
              'line_code': 'L1',
              'line_name': 'Calavi ⇄ Dantokpa',
              'bus_id': sentBody!['bus_id'],
              'driver_id': 2,
              'driver_name': 'Koffi Mensah',
              'latitude': 6.4184,
              'longitude': 2.3418,
              'created_at': DateTime.now().toIso8601String(),
              'expires_at': DateTime.now()
                  .add(const Duration(minutes: 10))
                  .toIso8601String(),
            },
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);
    final position = Position(
      longitude: 2.3418,
      latitude: 6.4184,
      timestamp: DateTime.now(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 10,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
    final session = TransitSession(
      token: '«FREEPI_SECRET:SECRET_10»',
      user: TransitUser(
        id: 1,
        name: 'Passager Démo',
        email: 'passager@tokpalive.bj',
        role: 'passenger',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TrackingPage(
          apiClient: apiClient,
          sessionProvider: () => session,
          onLogin: () async {},
          locationProvider: () async => position,
          positionStreamProvider: () => const Stream<Position>.empty(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Aucun chauffeur choisi : le bouton n’envoie rien.
    expect(find.text('Choisissez un chauffeur'), findsOneWidget);
    expect(
      find.text(
        'Choisissez un chauffeur dans la liste pour lui signaler votre présence.',
      ),
      findsOneWidget,
    );

    // Le passager choisit le chauffeur de son choix.
    await tester.ensureVisible(find.text('Koffi Mensah'));
    await tester.tap(find.text('Koffi Mensah'));
    await _pumpTransition(tester);
    expect(find.text('Signaler ma présence à Koffi'), findsOneWidget);

    await tester.ensureVisible(find.text('Signaler ma présence à Koffi'));
    await tester.tap(find.text('Signaler ma présence à Koffi'));
    await _pumpTransition(tester);

    expect(sentBody?['bus_id'], 'bus-1');
    expect(sentBody?['line_id'], 'L1');
    expect(sentBody?['latitude'], 6.4184);
    expect(
      find.textContaining('Votre présence a été signalée à Koffi Mensah'),
      findsOneWidget,
    );
  });

  testWidgets('driver sees waiting points for their line', (tester) async {
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        expect(request.url.path, endsWith('/waiting-requests'));
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 1,
                'line_id': 'L1',
                'line_code': 'L1',
                'line_name': 'Calavi ⇄ Dantokpa',
                'latitude': 6.4105,
                'longitude': 2.3375,
                'created_at': DateTime.now().toIso8601String(),
                'expires_at': DateTime.now()
                    .add(const Duration(minutes: 10))
                    .toIso8601String(),
              },
            ],
            'count': 1,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);
    final session = TransitSession(
      token: 'driver-token',
      user: TransitUser(
        id: 2,
        name: 'Koffi Mensah',
        email: 'koffi@example.bj',
        role: 'driver',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DriverDashboard(apiClient: apiClient, session: session),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Une personne attend • L1'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('choosing stops opens a map for that route', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    TransitStop stop({
      required String id,
      required String name,
      required String zone,
      required double latitude,
      required double longitude,
    }) => TransitStop(
      id: id,
      lineId: 'L1',
      name: name,
      zone: zone,
      latitude: latitude,
      longitude: longitude,
    );

    final departure = stop(
      id: 'l1_iita',
      name: 'Carrefour IITA',
      zone: 'Abomey-Calavi',
      latitude: 6.4105,
      longitude: 2.3375,
    );
    final destination = stop(
      id: 'l1_dantokpa',
      name: 'Marché Dantokpa',
      zone: 'Cotonou',
      latitude: 6.3712,
      longitude: 2.4317,
    );
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'L1',
                  'code': 'L1',
                  'name': 'Calavi ⇄ Dantokpa',
                  'corridor': 'Abomey-Calavi – Cotonou',
                  'fare_fcfa': 400,
                  'stops': [
                    {
                      'id': departure.id,
                      'line_id': departure.lineId,
                      'name': departure.name,
                      'zone': departure.zone,
                      'latitude': departure.latitude,
                      'longitude': departure.longitude,
                    },
                    {
                      'id': destination.id,
                      'line_id': destination.lineId,
                      'name': destination.name,
                      'zone': destination.zone,
                      'latitude': destination.latitude,
                      'longitude': destination.longitude,
                    },
                  ],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/buses')) {
          return http.Response(
            jsonEncode({'data': [], 'count': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'data': [
              for (final stop in [departure, destination])
                {
                  'id': stop.id,
                  'line_id': stop.lineId,
                  'name': stop.name,
                  'zone': stop.zone,
                  'latitude': stop.latitude,
                  'longitude': stop.longitude,
                },
            ],
            'count': 2,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(AutobusApp(apiClient: apiClient));
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Consultez les lignes et arrêts du réseau'),
      findsOneWidget,
    );

    // Le départ se choisit via la recherche d’arrêt.
    await tester.tap(find.text('Où êtes-vous ?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'IITA');
    await tester.pumpAndSettle();
    expect(find.text('Dantokpa'), findsNothing);
    await tester.tap(find.text('Carrefour IITA').last);
    await tester.pumpAndSettle();
    expect(find.text('Carrefour IITA • Abomey-Calavi'), findsOneWidget);

    // Puis la destination, aussi par recherche.
    await tester.tap(find.text('Où allez-vous ?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Dantokpa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marché Dantokpa').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rechercher'));
    await _pumpTransition(tester);

    expect(find.text('Carrefour IITA → Marché Dantokpa'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);

    expect(find.text('Carrefour IITA → Marché Dantokpa'), findsWidgets);
    expect(find.text('Départs disponibles'), findsNothing);
    expect(find.text('Choisir'), findsNothing);
    expect(find.text('Confirmer la réservation'), findsNothing);
  });

  testWidgets('fleet page does not claim a live seat count', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: FleetPage())),
    );

    expect(find.text('12 places libres'), findsNothing);
  });

  testWidgets('driver pages do not show unverified passenger totals', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DriverDashboard())),
    );
    expect(find.text('12 / 18'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ActivityPage())),
    );
    expect(find.text('3 nouveaux passagers'), findsNothing);
    expect(find.text('Comptage des passagers indisponible'), findsOneWidget);
  });

  testWidgets('search rejects an identical departure and destination', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'L1',
                  'code': 'L1',
                  'name': 'Calavi ⇄ Dantokpa',
                  'corridor': 'Abomey-Calavi – Cotonou',
                  'fare_fcfa': 400,
                  'stops': [
                    {
                      'id': 'l1_uac',
                      'line_id': 'L1',
                      'name': 'UAC (Portail)',
                      'zone': 'Abomey-Calavi',
                      'latitude': 6.4184,
                      'longitude': 2.3418,
                    },
                  ],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'l1_uac',
                'line_id': 'L1',
                'name': 'UAC (Portail)',
                'zone': 'Abomey-Calavi',
                'latitude': 6.4184,
                'longitude': 2.3418,
              },
            ],
            'count': 1,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(AutobusApp(apiClient: apiClient));
    await tester.pump(const Duration(milliseconds: 500));

    for (final hint in ['Où êtes-vous ?', 'Où allez-vous ?']) {
      await tester.tap(find.text(hint));
      await tester.pumpAndSettle();
      await tester.tap(find.text('UAC (Portail)').last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Rechercher'));
    await _pumpTransition(tester);

    expect(find.text('Choisis deux arrêts différents.'), findsOneWidget);
  });

  testWidgets('loads lines and stops from the API and filters both', (
    tester,
  ) async {
    final requests = <Uri>[];
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        requests.add(request.url);
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'L1',
                  'code': 'L1',
                  'name': 'Ligne Université',
                  'corridor': 'UAC - Dantokpa',
                  'fare_fcfa': 400,
                  'adjusted_minutes': 18,
                  'active_buses_count': 2,
                  'stops': [
                    {
                      'id': 'l1_uac',
                      'line_id': 'L1',
                      'name': 'Université',
                      'zone': 'Abomey-Calavi',
                    },
                    {
                      'id': 'l1_dantokpa',
                      'line_id': 'L1',
                      'name': 'Dantokpa',
                      'zone': 'Cotonou',
                    },
                  ],
                },
              ],
              'count': 1,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'l1_uac',
                'line_id': 'L1',
                'name': 'Université',
                'zone': 'Abomey-Calavi',
              },
              {
                'id': 'l1_dantokpa',
                'line_id': 'L1',
                'name': 'Dantokpa',
                'zone': 'Cotonou',
              },
            ],
            'count': 2,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LinesPage(apiClient: apiClient)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ligne Université'), findsOneWidget);
    expect(find.text('18 min estimées • 2 bus en service'), findsOneWidget);
    expect(find.text('Université'), findsOneWidget);
    expect(find.text('Dantokpa'), findsOneWidget);
    expect(requests, hasLength(2));
    expect(
      requests.any(
        (uri) =>
            uri.path.endsWith('/stops') && uri.queryParameters['unique'] == '1',
      ),
      isTrue,
    );

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Abomey-Calavi');
    await tester.pumpAndSettle();

    expect(find.text('Ligne Université'), findsOneWidget);
    expect(find.text('Université'), findsOneWidget);
    expect(find.text('Dantokpa'), findsNothing);
  });

  testWidgets('shows an API error and can retry loading the network', (
    tester,
  ) async {
    var shouldFail = true;
    final apiClient = TransitApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      client: MockClient((request) async {
        if (shouldFail) {
          return http.Response(
            jsonEncode({'message': 'Service indisponible'}),
            503,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/lines')) {
          return http.Response(
            jsonEncode({'data': [], 'count': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'data': [], 'count': 0}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LinesPage(apiClient: apiClient)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Impossible de charger les lignes et les arrêts.'),
      findsOneWidget,
    );
    expect(find.text('Erreur API 503 : Service indisponible'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Lignes (0)'), findsOneWidget);
    expect(find.text('Arrêts (0)'), findsOneWidget);
  });
}
