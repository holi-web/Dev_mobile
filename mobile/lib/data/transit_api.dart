import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class TransitApiException implements Exception {
  const TransitApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TransitApiClient {
  TransitApiClient({http.Client? client, Uri? baseUri})
    : _client = client ?? http.Client(),
      _baseUri = _withTrailingSlash(baseUri ?? _defaultBaseUri);

  final http.Client _client;
  final Uri _baseUri;
  Future<TransitCatalog>? _catalog;

  static Uri get _defaultBaseUri {
    const configuredBaseUrl = String.fromEnvironment('API_BASE_URL');
    if (configuredBaseUrl.trim().isNotEmpty) {
      return Uri.parse(configuredBaseUrl.trim());
    }

    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    return Uri.parse('http://$host:8000/api/v1/');
  }

  static Uri _withTrailingSlash(Uri uri) {
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return uri.replace(path: path);
  }

  Future<TransitCatalog> fetchCatalog() {
    final cached = _catalog;
    if (cached != null) {
      return cached;
    }

    final request = _loadCatalog();
    _catalog = request;
    request.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_catalog, request)) {
          _catalog = null;
        }
      },
    );
    return request;
  }

  Future<TransitCatalog> refreshCatalog() {
    _catalog = null;
    return fetchCatalog();
  }

  Future<TransitCatalog> _loadCatalog() async {
    final results = await Future.wait([
      _getCollection('lines'),
      _getCollection('stops?unique=1'),
    ]);

    return TransitCatalog(
      lines: results[0].map(TransitLine.fromJson).toList(growable: false),
      stops: results[1].map(TransitStop.fromJson).toList(growable: false),
    );
  }

  Future<TransitSession> login({
    required String identifier,
    required String password,
  }) async {
    final json = await _requestJson(
      'POST',
      'auth/login',
      body: {'login': identifier.trim(), 'password': password},
    );
    return _sessionFromJson(json);
  }

  Future<TransitSession> registerPassenger({
    required String name,
    required String email,
    String? phone,
    required String password,
  }) async {
    final json = await _requestJson(
      'POST',
      'auth/register',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'password_confirmation': password,
      },
    );
    return _sessionFromJson(json);
  }

  Future<TransitDriverApplication> registerDriver({
    required String name,
    required String email,
    String? phone,
    required String password,
    required String plate,
    required String lineId,
  }) async {
    final json = await _requestJson(
      'POST',
      'auth/register-driver',
      body: {
        'name': name.trim(),
        'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'password': password,
        'password_confirmation': password,
        'plate': plate.trim(),
        'line_id': lineId,
      },
    );
    final data = json['data'];
    if (data is! Map<String, dynamic> ||
        data['user'] is! Map<String, dynamic> ||
        data['vehicle'] is! Map<String, dynamic>) {
      throw const TransitApiException(
        'La réponse de demande chauffeur est invalide.',
      );
    }

    final user = data['user'] as Map<String, dynamic>;
    final vehicle = data['vehicle'] as Map<String, dynamic>;
    if (user['is_approved'] == true) {
      throw const TransitApiException(
        'Une demande chauffeur doit attendre la validation admin.',
      );
    }
    return TransitDriverApplication(
      name: _requiredString(user, 'name'),
      email: _requiredString(user, 'email'),
      plate: _requiredString(vehicle, 'plate'),
      lineId: _requiredString(vehicle, 'line_id'),
    );
  }

  TransitSession _sessionFromJson(Map<String, dynamic> json) {
    final userValue = json['user'];
    if (userValue is! Map<String, dynamic>) {
      throw const TransitApiException(
        'La réponse d’authentification est invalide.',
      );
    }

    return TransitSession(
      token: _requiredString(json, 'token'),
      user: TransitUser.fromJson(userValue),
    );
  }

  Future<void> logout(TransitSession session) async {
    await _requestJson(
      'POST',
      'auth/logout',
      token: session.token,
      body: const {},
    );
  }

  Future<List<TransitDriverReport>> fetchDriverReports(
    TransitSession session,
  ) async {
    final rows = await _getCollection(
      'admin/driver-reports',
      token: session.token,
    );
    return rows.map(TransitDriverReport.fromJson).toList(growable: false);
  }

  Future<TransitDriverReport> updateDriverReport(
    TransitSession session, {
    required int reportId,
    required String status,
    String? adminNote,
  }) async {
    final json = await _requestJson(
      'PATCH',
      'admin/driver-reports/$reportId',
      token: session.token,
      body: {'status': status, 'admin_note': adminNote},
    );
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const TransitApiException(
        'La réponse du signalement est invalide.',
      );
    }
    return TransitDriverReport.fromJson(data);
  }

  Future<List<TransitDriver>> fetchDrivers(TransitSession session) async {
    final rows = await _getCollection('admin/drivers', token: session.token);
    return rows.map(TransitDriver.fromJson).toList(growable: false);
  }

  Future<List<TransitBus>> fetchBuses({
    String? lineId,
    bool onlineOnly = false,
  }) async {
    final query = <String, String>{};
    if (lineId != null) query['line_id'] = lineId;
    if (onlineOnly) query['online_only'] = '1';
    final path = query.isEmpty
        ? 'buses'
        : 'buses?${Uri(queryParameters: query).query}';
    final rows = await _getCollection(path);
    return rows.map(TransitBus.fromJson).toList(growable: false);
  }

  Future<void> updateBusLocation(
    TransitSession session, {
    required String busId,
    required double latitude,
    required double longitude,
  }) async {
    final json = await _requestJson(
      'POST',
      'buses/$busId/location',
      token: session.token,
      body: {'latitude': latitude, 'longitude': longitude},
    );
    if (json['data'] is! Map<String, dynamic>) {
      throw const TransitApiException(
        'La réponse de mise à jour de position est invalide.',
      );
    }
  }

  Future<TransitWaitingRequest> createWaitingRequest(
    TransitSession session, {
    required String lineId,
    required double latitude,
    required double longitude,
    String? busId,
  }) async {
    final json = await _requestJson(
      'POST',
      'waiting-requests',
      token: session.token,
      body: {
        'line_id': lineId,
        'latitude': latitude,
        'longitude': longitude,
        'bus_id': ?busId,
      },
    );
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const TransitApiException(
        'La réponse de demande d’attente est invalide.',
      );
    }
    return TransitWaitingRequest.fromJson(data);
  }

  Future<List<TransitWaitingRequest>> fetchWaitingRequests(
    TransitSession session,
  ) async {
    final rows = await _getCollection('waiting-requests', token: session.token);
    return rows.map(TransitWaitingRequest.fromJson).toList(growable: false);
  }

  Future<TransitDriver> setDriverSuspension(
    TransitSession session, {
    required int driverId,
    required bool suspended,
    String? reason,
  }) async {
    final json = await _requestJson(
      'PATCH',
      'admin/drivers/$driverId/suspension',
      token: session.token,
      body: {'is_suspended': suspended, 'reason': reason},
    );
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const TransitApiException('La réponse du chauffeur est invalide.');
    }
    return TransitDriver.fromJson(data);
  }

  Future<TransitDriver> approveDriver(
    TransitSession session, {
    required int driverId,
  }) async {
    final json = await _requestJson(
      'PATCH',
      'admin/drivers/$driverId/approval',
      token: session.token,
      body: const {},
    );
    final data = json['data'];
    if (data is! Map<String, dynamic>) {
      throw const TransitApiException('La réponse du chauffeur est invalide.');
    }
    return TransitDriver.fromJson(data);
  }

  Future<List<Map<String, dynamic>>> _getCollection(
    String path, {
    String? token,
  }) async {
    final uri = _baseUri.resolve(path);
    final decoded = await _requestJson('GET', path, token: token);
    if (decoded['data'] is! List) {
      throw TransitApiException(
        'Format de réponse inattendu pour ${uri.path}.',
      );
    }

    final rows = decoded['data'] as List;
    return rows
        .map((row) {
          if (row is! Map<String, dynamic>) {
            throw TransitApiException(
              'Élément invalide reçu depuis ${uri.path}.',
            );
          }
          return row;
        })
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    final uri = _baseUri.resolve(path);
    final request = http.Request(method, uri)
      ..headers.addAll({
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
    if (body != null) {
      request.body = jsonEncode(body);
    }

    late final http.Response response;
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 10));
      response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 10));
    } on http.ClientException catch (error) {
      throw TransitApiException('Connexion à l’API impossible : $error');
    } on TimeoutException {
      throw TransitApiException('L’API ne répond pas après 10 secondes.');
    }
    final decoded = _decodeResponse(response, uri);
    if (decoded is! Map<String, dynamic>) {
      throw TransitApiException(
        'Format de réponse inattendu pour ${uri.path}.',
      );
    }
    return decoded;
  }

  Object? _decodeResponse(http.Response response, Uri uri) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw TransitApiException(
        'Réponse JSON invalide reçue depuis ${uri.path}.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['message']
          : null;
      throw TransitApiException(
        'Erreur API ${response.statusCode}'
        '${message is String ? ' : $message' : ''}',
      );
    }

    return decoded;
  }

  void close() => _client.close();
}

class TransitCatalog {
  const TransitCatalog({required this.lines, required this.stops});

  final List<TransitLine> lines;
  final List<TransitStop> stops;
}

class TransitLine {
  const TransitLine({
    required this.id,
    required this.code,
    required this.name,
    required this.corridor,
    required this.fareFcfa,
    required this.stops,
    this.estimatedMinutes,
    this.activeBusesCount,
  });

  final String id;
  final String code;
  final String name;
  final String corridor;
  final int fareFcfa;
  final int? estimatedMinutes;
  final int? activeBusesCount;
  final List<TransitStop> stops;

  factory TransitLine.fromJson(Map<String, dynamic> json) {
    final stopsValue = json['stops'];
    if (stopsValue is! List) {
      throw const TransitApiException(
        'Une ligne reçue ne contient pas la liste de ses arrêts.',
      );
    }

    final stops = stopsValue
        .map((stop) {
          if (stop is! Map<String, dynamic>) {
            throw const TransitApiException(
              'Un arrêt associé à une ligne est invalide.',
            );
          }
          return TransitStop.fromJson(stop);
        })
        .toList(growable: false);

    return TransitLine(
      id: _requiredString(json, 'id'),
      code: _requiredString(json, 'code'),
      name: _requiredString(json, 'name'),
      corridor: _requiredString(json, 'corridor'),
      fareFcfa: _requiredInt(json, 'fare_fcfa'),
      estimatedMinutes:
          _optionalInt(json, 'adjusted_minutes') ??
          _optionalInt(json, 'estimated_minutes'),
      activeBusesCount: _optionalInt(json, 'active_buses_count'),
      stops: stops,
    );
  }
}

class TransitStop {
  const TransitStop({
    required this.id,
    required this.lineId,
    required this.name,
    required this.zone,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String lineId;
  final String name;
  final String zone;
  final double? latitude;
  final double? longitude;

  bool get hasCoordinates => latitude != null && longitude != null;

  factory TransitStop.fromJson(Map<String, dynamic> json) {
    return TransitStop(
      id: _requiredString(json, 'id'),
      lineId: _requiredString(json, 'line_id'),
      name: _requiredString(json, 'name'),
      zone: _requiredString(json, 'zone'),
      latitude: _optionalDouble(json, 'latitude'),
      longitude: _optionalDouble(json, 'longitude'),
    );
  }
}

class TransitBus {
  const TransitBus({
    required this.id,
    required this.plate,
    required this.lineId,
    required this.driverId,
    required this.driverName,
    required this.isActive,
    this.latitude,
    this.longitude,
    this.lastPositionAt,
  });

  final String id;
  final String plate;
  final String lineId;
  final int? driverId;
  final String driverName;
  final bool isActive;
  final double? latitude;
  final double? longitude;
  final DateTime? lastPositionAt;

  bool get hasCoordinates => latitude != null && longitude != null;

  factory TransitBus.fromJson(Map<String, dynamic> json) {
    return TransitBus(
      id: _requiredString(json, 'id'),
      plate: _requiredString(json, 'plate'),
      lineId: _requiredString(json, 'line_id'),
      driverId: _optionalInt(json, 'driver_id'),
      driverName: _requiredString(json, 'driver_name'),
      isActive: json['is_active'] == true,
      latitude: _optionalDouble(json, 'latitude'),
      longitude: _optionalDouble(json, 'longitude'),
      lastPositionAt: _optionalDateTime(json, 'last_position_at'),
    );
  }
}

class TransitWaitingRequest {
  const TransitWaitingRequest({
    required this.id,
    required this.lineId,
    required this.lineCode,
    required this.lineName,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    required this.expiresAt,
    this.busId,
    this.driverId,
    this.driverName,
  });

  final int id;
  final String lineId;
  final String lineCode;
  final String lineName;
  final double latitude;
  final double longitude;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? busId;
  final int? driverId;
  final String? driverName;

  factory TransitWaitingRequest.fromJson(Map<String, dynamic> json) {
    return TransitWaitingRequest(
      id: _requiredInt(json, 'id'),
      lineId: _requiredString(json, 'line_id'),
      lineCode: _requiredString(json, 'line_code'),
      lineName: _requiredString(json, 'line_name'),
      latitude: _requiredDouble(json, 'latitude'),
      longitude: _requiredDouble(json, 'longitude'),
      createdAt: _requiredDateTime(json, 'created_at'),
      expiresAt: _requiredDateTime(json, 'expires_at'),
      busId: json['bus_id'] is String ? json['bus_id'] as String : null,
      driverId: json['driver_id'] is int ? json['driver_id'] as int : null,
      driverName: json['driver_name'] is String
          ? json['driver_name'] as String
          : null,
    );
  }
}

class TransitSession {
  const TransitSession({required this.token, required this.user});

  final String token;
  final TransitUser user;
}

class TransitUser {
  const TransitUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.isSuspended = false,
    this.isApproved = true,
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final bool isSuspended;
  final bool isApproved;

  factory TransitUser.fromJson(Map<String, dynamic> json) {
    return TransitUser(
      id: _requiredInt(json, 'id'),
      name: _requiredString(json, 'name'),
      email: _requiredString(json, 'email'),
      role: _requiredString(json, 'role'),
      isSuspended: json['is_suspended'] == true,
      isApproved: json['is_approved'] != false,
    );
  }
}

class TransitDriverApplication {
  const TransitDriverApplication({
    required this.name,
    required this.email,
    required this.plate,
    required this.lineId,
  });

  final String name;
  final String email;
  final String plate;
  final String lineId;
}

class TransitDriverReport {
  const TransitDriverReport({
    required this.id,
    required this.category,
    required this.description,
    required this.status,
    required this.priority,
    required this.driverId,
    required this.driverName,
    required this.busId,
    required this.busPlate,
    required this.lineId,
    required this.reportedAt,
    this.adminNote,
  });

  final int id;
  final String category;
  final String description;
  final String status;
  final String priority;
  final int driverId;
  final String driverName;
  final String busId;
  final String busPlate;
  final String lineId;
  final String reportedAt;
  final String? adminNote;

  factory TransitDriverReport.fromJson(Map<String, dynamic> json) {
    final driver = json['driver'];
    final bus = json['bus'];
    if (driver is! Map<String, dynamic>) {
      throw const TransitApiException(
        'Un signalement ne contient pas les détails du chauffeur.',
      );
    }
    return TransitDriverReport(
      id: _requiredInt(json, 'id'),
      category: _requiredString(json, 'category'),
      description: _requiredString(json, 'description'),
      status: _requiredString(json, 'status'),
      priority: _requiredString(json, 'priority'),
      driverId: _requiredInt(driver, 'id'),
      driverName: _requiredString(driver, 'name'),
      busId: bus is Map<String, dynamic> ? _requiredString(bus, 'id') : '',
      busPlate: bus is Map<String, dynamic>
          ? _requiredString(bus, 'plate')
          : 'Véhicule supprimé',
      lineId: bus is Map<String, dynamic>
          ? _requiredString(bus, 'line_id')
          : '—',
      reportedAt: _requiredString(json, 'created_at'),
      adminNote: json['admin_note'] as String?,
    );
  }
}

class TransitDriver {
  const TransitDriver({
    required this.id,
    required this.name,
    required this.email,
    required this.isSuspended,
    this.isApproved = true,
    this.phone,
    this.activeBusesCount = 0,
    this.vehiclePlates = const [],
  });

  final int id;
  final String name;
  final String email;
  final String? phone;
  final bool isSuspended;
  final bool isApproved;
  final int activeBusesCount;
  final List<String> vehiclePlates;

  factory TransitDriver.fromJson(Map<String, dynamic> json) {
    final vehiclesValue = json['vehicles'];
    final vehiclePlates = vehiclesValue == null
        ? const <String>[]
        : vehiclesValue is List
        ? vehiclesValue
              .map((vehicle) {
                if (vehicle is! Map<String, dynamic>) {
                  throw const TransitApiException(
                    'Un véhicule associé au chauffeur est invalide.',
                  );
                }
                return _requiredString(vehicle, 'plate');
              })
              .toList(growable: false)
        : throw const TransitApiException(
            'La liste des véhicules du chauffeur est invalide.',
          );
    return TransitDriver(
      id: _requiredInt(json, 'id'),
      name: _requiredString(json, 'name'),
      email: json['email'] is String ? json['email'] as String : '',
      phone: json['phone'] as String?,
      isSuspended: json['is_suspended'] == true,
      isApproved: json['is_approved'] is bool
          ? json['is_approved'] as bool
          : true,
      activeBusesCount: _optionalInt(json, 'active_buses_count') ?? 0,
      vehiclePlates: vehiclePlates,
    );
  }
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) {
    return value;
  }
  if (value is num) {
    return value.toString();
  }
  throw TransitApiException('Champ API manquant ou invalide : $key.');
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num) {
    return value.toInt();
  }
  throw TransitApiException('Champ API manquant ou invalide : $key.');
}

int? _optionalInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toInt();
  }
  throw TransitApiException('Champ API invalide : $key.');
}

double? _optionalDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toDouble();
  }
  throw TransitApiException('Champ API invalide : $key.');
}

double _requiredDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num) {
    return value.toDouble();
  }
  throw TransitApiException('Champ API manquant ou invalide : $key.');
}

DateTime? _optionalDateTime(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    return null;
  }
  if (value is String) {
    try {
      return DateTime.parse(value);
    } on FormatException {
      throw TransitApiException('Champ API invalide : $key.');
    }
  }
  throw TransitApiException('Champ API invalide : $key.');
}

DateTime _requiredDateTime(Map<String, dynamic> json, String key) {
  final value = _optionalDateTime(json, key);
  if (value != null) {
    return value;
  }
  throw TransitApiException('Champ API manquant ou invalide : $key.');
}
