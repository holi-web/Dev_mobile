import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'data/transit_api.dart';

void main() {
  runApp(const AutobusApp());
}

class AutobusApp extends StatelessWidget {
  const AutobusApp({this.apiClient, super.key});

  final TransitApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Topka-Go — mobilité au Bénin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.canvas,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.green,
          primary: AppColors.green,
          secondary: AppColors.gold,
          surface: Colors.white,
        ),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.canvas,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.canvas,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: AppShell(apiClient: apiClient),
    );
  }
}

class AppColors {
  static const green = Color(0xFF087A3D);
  static const darkGreen = Color(0xFF07532F);
  static const lightGreen = Color(0xFFE9F5EC);
  static const gold = Color(0xFFF4BB28);
  static const red = Color(0xFFD84343);
  static const canvas = Color(0xFFF5F7F2);
  static const ink = Color(0xFF17231C);
  static const muted = Color(0xFF748078);
  static const line = Color(0xFFE8ECE7);
}

const _sampleDeparture = TransitStop(
  id: 'l1_uac',
  lineId: 'L1',
  name: 'UAC (Portail)',
  zone: 'Abomey-Calavi',
  latitude: 6.4184,
  longitude: 2.3418,
);
const _sampleDestination = TransitStop(
  id: 'l1_dantokpa',
  lineId: 'L1',
  name: 'Marché Dantokpa',
  zone: 'Cotonou',
  latitude: 6.3712,
  longitude: 2.4317,
);
const _sampleRouteStops = <TransitStop>[
  _sampleDeparture,
  TransitStop(
    id: 'l1_iita',
    lineId: 'L1',
    name: 'Carrefour IITA',
    zone: 'Abomey-Calavi',
    latitude: 6.4105,
    longitude: 2.3375,
  ),
  TransitStop(
    id: 'l1_zogbadje',
    lineId: 'L1',
    name: 'Zogbadjè / Arconville',
    zone: 'Abomey-Calavi',
    latitude: 6.4018,
    longitude: 2.3415,
  ),
  TransitStop(
    id: 'l1_godomey',
    lineId: 'L1',
    name: 'Godomey Échangeur',
    zone: 'Abomey-Calavi',
    latitude: 6.3847,
    longitude: 2.3455,
  ),
  TransitStop(
    id: 'l1_etoile',
    lineId: 'L1',
    name: 'Étoile Rouge',
    zone: 'Cotonou',
    latitude: 6.3702,
    longitude: 2.4044,
  ),
  _sampleDestination,
];

enum UserMode { passenger, driver, admin }

class LocationAccessException implements Exception {
  const LocationAccessException(this.message);

  final String message;
}

Future<Position> _getCurrentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LocationAccessException(
      'Activez la localisation de votre appareil pour afficher les chauffeurs proches.',
    );
  }

  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever ||
      permission == LocationPermission.unableToDetermine) {
    throw const LocationAccessException(
      'Autorisez la localisation pour voir les chauffeurs autour de vous.',
    );
  }

  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
  );
}

/// Position de repli (Abomey-Calavi / UAC) utilisée quand le GPS ne répond pas,
/// est trop imprécis, ou situe l’utilisateur hors du réseau du sud du Bénin.
Position _demoPosition() {
  return Position(
    latitude: 6.4184,
    longitude: 2.3418,
    timestamp: DateTime.now(),
    accuracy: 10,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

/// Centre approximatif du réseau (Cotonou) pour détecter une position hors zone.
const _networkCenter = LatLng(6.3654, 2.4183);

/// Au-delà de cette distance, la position n’est plus représentative du réseau.
const _maxNetworkDistanceMeters = 50000.0;

/// Délai maximal d’attente de la position avant de basculer en mode démonstration.
const _locationTimeout = Duration(seconds: 8);

class AppShell extends StatefulWidget {
  const AppShell({this.apiClient, super.key});

  final TransitApiClient? apiClient;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedTab = 0;
  UserMode _mode = UserMode.passenger;
  bool _linesPageOpened = false;
  TransitSession? _session;
  late final _apiClient = widget.apiClient ?? TransitApiClient();

  void _selectTab(int index) {
    setState(() {
      _selectedTab = index;
      if (index == 1 && _mode == UserMode.passenger) {
        _linesPageOpened = true;
      }
    });
  }

  void _openPage(Widget page) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (context) => page));
  }

  UserMode _modeForRole(String role) => switch (role) {
    'driver' => UserMode.driver,
    'admin' => UserMode.admin,
    _ => UserMode.passenger,
  };

  Future<void> _openLogin({String? requiredRole}) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LoginPage(
          apiClient: _apiClient,
          requiredRole: requiredRole,
          onAuthenticated: (session) {
            if (!mounted) return;
            setState(() {
              _session = session;
              _mode = _modeForRole(session.user.role);
              _selectedTab = 0;
            });
          },
        ),
      ),
    );
  }

  void _chooseMode(UserMode mode) {
    final role = switch (mode) {
      UserMode.passenger => 'passenger',
      UserMode.driver => 'driver',
      UserMode.admin => 'admin',
    };
    if (_session?.user.role == role) {
      setState(() {
        _mode = mode;
        _selectedTab = 0;
      });
      return;
    }

    _openLogin(requiredRole: role);
  }

  Future<void> _logout() async {
    final session = _session;
    if (session != null) {
      try {
        await _apiClient.logout(session);
      } on TransitApiException catch (error) {
        if (mounted) _showMessage(context, error.message);
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _session = null;
      _mode = UserMode.passenger;
      _selectedTab = 0;
    });
  }

  @override
  void dispose() {
    _apiClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final tabs = _mode == UserMode.passenger
        ? const [
            NavigationDestination(
              icon: Icon(Icons.home_rounded),
              label: 'Accueil',
            ),
            NavigationDestination(
              icon: Icon(Icons.alt_route_rounded),
              label: 'Lignes',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              label: 'Profil',
            ),
          ]
        : const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              label: 'Tableau de bord',
            ),
            NavigationDestination(
              icon: Icon(Icons.directions_bus_outlined),
              label: 'Véhicules',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              label: 'Activité',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              label: 'Profil',
            ),
          ];

    final pages = _mode == UserMode.passenger
        ? <Widget>[
            PassengerHome(
              apiClient: _apiClient,
              onSearch: (departure, destination, routeStops) => _openPage(
                RouteDetailsPage(
                  apiClient: _apiClient,
                  sessionProvider: () => _session,
                  onLogin: () => _openLogin(requiredRole: 'passenger'),
                  departure: departure,
                  destination: destination,
                  routeStops: routeStops,
                ),
              ),
              onOpenLines: () => _selectTab(1),
              onTrack: () => _openPage(
                TrackingPage(
                  apiClient: _apiClient,
                  sessionProvider: () => _session,
                  onLogin: () => _openLogin(requiredRole: 'passenger'),
                ),
              ),
            ),
            _linesPageOpened
                ? LinesPage(
                    key: const ValueKey('network-lines'),
                    apiClient: _apiClient,
                  )
                : const SizedBox.shrink(),
            ProfilePage(
              mode: _mode,
              session: _session,
              onModeChanged: _chooseMode,
              onLogin: () => _openLogin(),
              onLogout: _logout,
            ),
          ]
        : <Widget>[
            _mode == UserMode.driver
                ? DriverDashboard(apiClient: _apiClient, session: _session)
                : AdminDashboard(apiClient: _apiClient, session: _session),
            const FleetPage(),
            const ActivityPage(),
            ProfilePage(
              mode: _mode,
              session: _session,
              onModeChanged: _chooseMode,
              onLogin: () => _openLogin(),
              onLogout: _logout,
            ),
          ];

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: wide ? 28 : 18,
        title: BrandLockup(compact: !wide),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () =>
                _showMessage(context, 'Aucune nouvelle notification.'),
            icon: Badge(
              smallSize: 8,
              backgroundColor: AppColors.red,
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 20),
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: () => _selectTab(_mode == UserMode.passenger ? 2 : 3),
              child: const CircleAvatar(
                radius: 19,
                backgroundColor: AppColors.lightGreen,
                child: Icon(Icons.person_rounded, color: AppColors.green),
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: _selectedTab,
              onDestinationSelected: _selectTab,
              labelType: NavigationRailLabelType.all,
              backgroundColor: Colors.white,
              destinations: tabs
                  .map(
                    (tab) => NavigationRailDestination(
                      icon: tab.icon,
                      selectedIcon: tab.selectedIcon ?? tab.icon,
                      label: Text(tab.label),
                    ),
                  )
                  .toList(),
            ),
          Expanded(
            child: IndexedStack(index: _selectedTab, children: pages),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selectedTab,
              onDestinationSelected: _selectTab,
              destinations: tabs,
            ),
    );
  }
}

class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/images/autobus_mark.png',
          semanticLabel: 'Logo Topka-Go, le Bénin et un bus',
          width: compact ? 40 : 48,
          height: compact ? 44 : 52,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 11),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'TOPKA-GO',
              style: TextStyle(
                color: AppColors.darkGreen,
                fontSize: compact ? 16 : 19,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.1,
              ),
            ),
            if (!compact)
              const Text(
                'Voyagez. Connectez. Avancez.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            constraints.maxWidth < 600 ? 18 : 32,
            24,
            constraints.maxWidth < 600 ? 18 : 32,
            32,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            child: Text(
              action!,
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080D3921),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon ?? Icons.arrow_forward_rounded, size: 19),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class PassengerHome extends StatelessWidget {
  const PassengerHome({
    required this.apiClient,
    required this.onSearch,
    required this.onOpenLines,
    required this.onTrack,
    super.key,
  });

  final TransitApiClient apiClient;
  final void Function(
    TransitStop departure,
    TransitStop destination,
    List<TransitStop> routeStops,
  )
  onSearch;
  final VoidCallback onOpenLines;
  final VoidCallback onTrack;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aujourd’hui  •  Cotonou',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Bonjour, Oholiab 👋',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'On vous emmène où aujourd’hui ?',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              if (wide)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.wb_sunny_outlined, color: AppColors.gold),
                      SizedBox(width: 8),
                      Text(
                        'Cotonou  •  29°',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (DateTime.now().month == 12) ...[
            const SizedBox(height: 16),
            const _HolidayBanner(),
          ],
          const SizedBox(height: 24),
          _SearchCard(apiClient: apiClient, onSearch: onSearch),
          const SizedBox(height: 25),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _NetworkStopsPreview(
                    apiClient: apiClient,
                    onOpenLines: onOpenLines,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(child: _LiveBusCard(onTrack: onTrack)),
              ],
            )
          else ...[
            _SectionTitle(
              'Bus à proximité',
              action: 'Voir la carte',
              onAction: onTrack,
            ),
            _LiveBusCard(onTrack: onTrack),
            const SizedBox(height: 23),
            _SectionTitle(
              'Arrêts du réseau',
              action: 'Tout voir',
              onAction: onOpenLines,
            ),
            _NetworkStopsPreview(
              apiClient: apiClient,
              onOpenLines: onOpenLines,
            ),
          ],
          const SizedBox(height: 23),
          _SectionTitle(
            'Lignes populaires',
            action: 'Toutes les lignes',
            onAction: onOpenLines,
          ),
          _PopularLinesPreview(apiClient: apiClient, onOpenLines: onOpenLines),
        ],
      ),
    );
  }
}

class _HolidayBanner extends StatelessWidget {
  const _HolidayBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFF4E5BC)),
      ),
      child: Row(
        children: [
          const _HolidayRibbon(color: AppColors.gold),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Joyeuses fêtes, Oholiab !',
                  style: TextStyle(
                    color: AppColors.darkGreen,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Que chaque trajet vous rapproche de ceux que vous aimez.',
                  style: TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const _HolidayRibbon(color: AppColors.red),
          const SizedBox(width: 5),
          const Icon(
            Icons.directions_bus_filled_rounded,
            color: AppColors.green,
          ),
        ],
      ),
    );
  }
}

class _HolidayRibbon extends StatelessWidget {
  const _HolidayRibbon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 27,
      height: 25,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 1,
            top: 3,
            child: Transform.rotate(
              angle: -.45,
              child: Container(
                width: 15,
                height: 10,
                decoration: BoxDecoration(
                  border: Border.all(color: color, width: 3),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ),
          Positioned(
            right: 1,
            top: 3,
            child: Transform.rotate(
              angle: .45,
              child: Container(
                width: 15,
                height: 10,
                decoration: BoxDecoration(
                  border: Border.all(color: color, width: 3),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ),
          Positioned(
            left: 7,
            bottom: 0,
            child: Transform.rotate(
              angle: .22,
              child: Container(
                width: 6,
                height: 11,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          Positioned(
            right: 7,
            bottom: 0,
            child: Transform.rotate(
              angle: -.22,
              child: Container(
                width: 6,
                height: 11,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}

/// Champ de choix d’arrêt avec recherche intégrée (remplace la liste déroulante).
class _StopSearchField extends StatelessWidget {
  const _StopSearchField({
    required this.hint,
    required this.icon,
    required this.iconColor,
    required this.stops,
    required this.selected,
    required this.onSelected,
  });

  final String hint;
  final IconData icon;
  final Color iconColor;
  final List<TransitStop> stops;
  final TransitStop? selected;
  final ValueChanged<TransitStop> onSelected;

  Future<void> _open(BuildContext context) async {
    final choice = await showModalBottomSheet<TransitStop>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _StopSearchSheet(
        title: hint,
        stops: stops,
        selectedId: selected?.id,
      ),
    );

    if (choice != null) onSelected(choice);
  }

  @override
  Widget build(BuildContext context) {
    final value = selected;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  value == null ? hint : '${value.name} • ${value.zone}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: value == null ? AppColors.muted : AppColors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(
                Icons.search_rounded,
                color: AppColors.muted,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Feuille de recherche d’arrêt : saisie libre + résultats filtrés.
class _StopSearchSheet extends StatefulWidget {
  const _StopSearchSheet({
    required this.title,
    required this.stops,
    this.selectedId,
  });

  final String title;
  final List<TransitStop> stops;
  final String? selectedId;

  @override
  State<_StopSearchSheet> createState() => _StopSearchSheetState();
}

class _StopSearchSheetState extends State<_StopSearchSheet> {
  String _query = '';

  List<TransitStop> get _results {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.stops;

    return widget.stops
        .where(
          (stop) =>
              stop.name.toLowerCase().contains(query) ||
              stop.zone.toLowerCase().contains(query) ||
              stop.lineId.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    autofocus: true,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Rechercher un arrêt ou une zone…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      filled: true,
                      fillColor: const Color(0xFFF4F7F5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? const Center(
                      child: Text(
                        'Aucun arrêt ne correspond à cette recherche.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final stop = results[index];
                        final isSelected = stop.id == widget.selectedId;
                        return ListTile(
                          onTap: () => Navigator.of(context).pop(stop),
                          leading: CircleAvatar(
                            backgroundColor: isSelected
                                ? AppColors.green
                                : AppColors.lightGreen,
                            child: Icon(
                              Icons.place_rounded,
                              size: 18,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.green,
                            ),
                          ),
                          title: Text(
                            stop.name,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text('${stop.zone} • ${stop.lineId}'),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.green,
                                )
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Liste sélectionnable des chauffeurs d’une ligne (partagée par la carte
/// « Chauffeurs proches » et la page d’itinéraire).
class _DriverPicker extends StatelessWidget {
  const _DriverPicker({
    required this.buses,
    required this.selectedBusId,
    required this.onSelect,
    required this.distanceLabel,
  });

  final List<TransitBus> buses;
  final String? selectedBusId;
  final ValueChanged<TransitBus> onSelect;
  final String Function(TransitBus bus) distanceLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final bus in buses)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Card(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => onSelect(bus),
                selected: bus.id == selectedBusId,
                leading: CircleAvatar(
                  backgroundColor: bus.id == selectedBusId
                      ? AppColors.green
                      : AppColors.lightGreen,
                  child: Icon(
                    Icons.directions_bus_filled_rounded,
                    color: bus.id == selectedBusId
                        ? Colors.white
                        : AppColors.green,
                  ),
                ),
                title: Text(
                  bus.driverName,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text('Véhicule ${bus.plate} • ${bus.lineId}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      distanceLabel(bus),
                      style: const TextStyle(
                        color: AppColors.darkGreen,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      bus.id == selectedBusId
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: bus.id == selectedBusId
                          ? AppColors.green
                          : AppColors.muted,
                      size: 21,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SearchCard extends StatefulWidget {
  const _SearchCard({required this.apiClient, required this.onSearch});

  final TransitApiClient apiClient;
  final void Function(
    TransitStop departure,
    TransitStop destination,
    List<TransitStop> routeStops,
  )
  onSearch;

  @override
  State<_SearchCard> createState() => _SearchCardState();
}

class _SearchCardState extends State<_SearchCard> {
  late Future<TransitCatalog> _catalogFuture;
  TransitStop? _departure;
  TransitStop? _destination;
  String? _error;

  @override
  void initState() {
    super.initState();
    _catalogFuture = widget.apiClient.fetchCatalog();
  }

  void _retry() {
    setState(() {
      _catalogFuture = widget.apiClient.refreshCatalog();
      _error = null;
    });
  }

  void _search(TransitCatalog catalog) {
    final departure = _departure;
    final destination = _destination;
    if (departure == null || destination == null) {
      setState(() => _error = 'Choisis un départ et une destination.');
      return;
    }
    if (departure.id == destination.id) {
      setState(() => _error = 'Choisis deux arrêts différents.');
      return;
    }
    if (!departure.hasCoordinates || !destination.hasCoordinates) {
      setState(
        () => _error = 'Les coordonnées de ces arrêts ne sont pas disponibles.',
      );
      return;
    }

    widget.onSearch(
      departure,
      destination,
      _routeStops(catalog, departure, destination),
    );
  }

  List<TransitStop> _routeStops(
    TransitCatalog catalog,
    TransitStop departure,
    TransitStop destination,
  ) {
    for (final line in catalog.lines) {
      if (line.id != departure.lineId || line.id != destination.lineId) {
        continue;
      }
      final startIndex = line.stops.indexWhere(
        (stop) => stop.id == departure.id,
      );
      final endIndex = line.stops.indexWhere(
        (stop) => stop.id == destination.id,
      );
      if (startIndex < 0 || endIndex < 0) continue;

      final first = startIndex < endIndex ? startIndex : endIndex;
      final last = startIndex < endIndex ? endIndex : startIndex;
      final stops = line.stops.sublist(first, last + 1);
      return startIndex <= endIndex ? stops : stops.reversed.toList();
    }
    return [departure, destination];
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.darkGreen,
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          colors: [AppColors.darkGreen, AppColors.green],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.route_rounded, color: AppColors.gold, size: 21),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Trouvez votre trajet',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          FutureBuilder<TransitCatalog>(
            future: _catalogFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Impossible de charger les arrêts.',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: _retry,
                      child: const Text('Réessayer'),
                    ),
                  ],
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                );
              }

              final stops = snapshot.data!.stops
                  .where((stop) => stop.hasCoordinates)
                  .toList(growable: false);
              if (stops.isEmpty) {
                return const Text(
                  'Aucun arrêt géolocalisé disponible.',
                  style: TextStyle(color: Colors.white),
                );
              }

              final selectors = [
                _StopSearchField(
                  hint: 'Où êtes-vous ?',
                  icon: Icons.trip_origin_rounded,
                  iconColor: AppColors.green,
                  stops: stops,
                  selected: _departure,
                  onSelected: (stop) => setState(() {
                    _departure = stop;
                    _error = null;
                  }),
                ),
                _StopSearchField(
                  hint: 'Où allez-vous ?',
                  icon: Icons.location_on_rounded,
                  iconColor: AppColors.red,
                  stops: stops,
                  selected: _destination,
                  onSelected: (stop) => setState(() {
                    _destination = stop;
                    _error = null;
                  }),
                ),
              ];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide)
                    Row(
                      children: [
                        Expanded(child: selectors[0]),
                        const SizedBox(width: 12),
                        Expanded(child: selectors[1]),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 170,
                          child: _PrimaryButton(
                            label: 'Rechercher',
                            icon: Icons.search_rounded,
                            onPressed: () => _search(snapshot.data!),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    selectors[0],
                    const SizedBox(height: 10),
                    selectors[1],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: _PrimaryButton(
                        label: 'Rechercher un trajet',
                        icon: Icons.search_rounded,
                        onPressed: () => _search(snapshot.data!),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 13),
          const Text(
            'Consultez les lignes et arrêts du réseau',
            style: TextStyle(color: Color(0xFFD8EBDD), fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _LiveBusCard extends StatelessWidget {
  const _LiveBusCard({required this.onTrack});

  final VoidCallback onTrack;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: AppColors.lightGreen,
            child: Icon(
              Icons.directions_bus_filled_rounded,
              color: AppColors.green,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chauffeurs proches',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 4),
                Text(
                  'Consultez les positions partagées en direct.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onTrack,
            child: const Text(
              'Voir la carte',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniRouteLine extends StatefulWidget {
  const _MiniRouteLine();

  @override
  State<_MiniRouteLine> createState() => _MiniRouteLineState();
}

class _MiniRouteLineState extends State<_MiniRouteLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = .62;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxBusLeft = (constraints.maxWidth - 40)
              .clamp(0.0, double.infinity)
              .toDouble();
          return Stack(
            alignment: Alignment.centerLeft,
            children: [
              Positioned(
                left: 7,
                right: 7,
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: AppColors.lightGreen,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const Positioned(
                left: 0,
                child: Icon(Icons.circle, size: 12, color: AppColors.green),
              ),
              const Positioned(
                right: 0,
                child: Icon(
                  Icons.location_on_rounded,
                  size: 17,
                  color: AppColors.red,
                ),
              ),
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Positioned(
                  left: 10 + maxBusLeft * _controller.value,
                  child: child!,
                ),
                child: Container(
                  key: const ValueKey('mini-route-bus'),
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.lightGreen),
                  ),
                  child: const Icon(
                    Icons.directions_bus_filled_rounded,
                    size: 17,
                    color: AppColors.green,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NetworkStopsPreview extends StatelessWidget {
  const _NetworkStopsPreview({
    required this.apiClient,
    required this.onOpenLines,
  });

  final TransitApiClient apiClient;
  final VoidCallback onOpenLines;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TransitCatalog>(
      future: apiClient.fetchCatalog(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _NetworkNotice(
            icon: Icons.sync_rounded,
            message: 'Chargement des arrêts…',
            showProgress: true,
          );
        }

        if (snapshot.hasError) {
          return _NetworkNotice(
            icon: Icons.cloud_off_rounded,
            message: 'Les arrêts du réseau sont indisponibles.',
            actionLabel: 'Voir les lignes',
            onAction: onOpenLines,
          );
        }

        final stops = snapshot.data!.stops.take(3).toList();
        if (stops.isEmpty) {
          return const _Card(
            child: Text(
              'Aucun arrêt disponible pour le moment.',
              style: TextStyle(color: AppColors.muted),
            ),
          );
        }

        return _Card(
          child: Column(
            children: [
              for (var index = 0; index < stops.length; index++) ...[
                if (index > 0) const Divider(height: 20, color: AppColors.line),
                _StopRow(
                  name: stops[index].name,
                  distance: stops[index].zone,
                  onTap: onOpenLines,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _PopularLinesPreview extends StatelessWidget {
  const _PopularLinesPreview({
    required this.apiClient,
    required this.onOpenLines,
  });

  final TransitApiClient apiClient;
  final VoidCallback onOpenLines;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TransitCatalog>(
      future: apiClient.fetchCatalog(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _NetworkNotice(
            icon: Icons.sync_rounded,
            message: 'Chargement des lignes…',
            showProgress: true,
          );
        }

        if (snapshot.hasError) {
          return _NetworkNotice(
            icon: Icons.cloud_off_rounded,
            message: 'Les lignes du réseau sont indisponibles.',
            actionLabel: 'Réessayer',
            onAction: onOpenLines,
          );
        }

        final lines = snapshot.data!.lines.take(3).toList();
        if (lines.isEmpty) {
          return const Text(
            'Aucune ligne disponible pour le moment.',
            style: TextStyle(color: AppColors.muted),
          );
        }

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: lines
              .map(
                (line) => _RouteChip(
                  code: line.code,
                  name: line.name,
                  fare: '${line.fareFcfa} FCFA',
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({
    required this.name,
    required this.distance,
    required this.onTap,
  });

  final String name;
  final String distance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.lightGreen,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.location_on_outlined,
              color: AppColors.green,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  distance,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _RouteChip extends StatelessWidget {
  const _RouteChip({
    required this.code,
    required this.name,
    required this.fare,
  });

  final String code;
  final String name;
  final String fare;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: AppColors.lightGreen,
            child: Text(
              code,
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.w900,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              Text(
                fare,
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: .3,
        ),
      ),
    );
  }
}

class LinesPage extends StatefulWidget {
  const LinesPage({required this.apiClient, super.key});

  final TransitApiClient apiClient;

  @override
  State<LinesPage> createState() => _LinesPageState();
}

class _LinesPageState extends State<LinesPage> {
  late Future<TransitCatalog> _catalog;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _catalog = widget.apiClient.fetchCatalog();
  }

  void _retry() {
    setState(() {
      _catalog = widget.apiClient.refreshCatalog();
    });
  }

  void _showLineDetails(TransitLine line) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${line.code} • ${line.name}',
                  style: const TextStyle(
                    color: AppColors.darkGreen,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  line.corridor,
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 14),
                Text(
                  '${line.fareFcfa} FCFA'
                  '${line.estimatedMinutes == null ? '' : ' • ${line.estimatedMinutes} min estimées'}',
                  style: const TextStyle(
                    color: AppColors.green,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Arrêts de la ligne',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                ...line.stops.map(
                  (stop) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          color: AppColors.green,
                          size: 18,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            stop.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          stop.zone,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'RÉSEAU TOKPA-TOKPA',
            title: 'Lignes & itinéraires',
            subtitle: 'Consultez les lignes et arrêts réellement disponibles.',
          ),
          const SizedBox(height: 20),
          TextField(
            onChanged: (value) => setState(() => _query = value.trim()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Rechercher une ligne, un quartier ou un arrêt',
            ),
          ),
          const SizedBox(height: 18),
          FutureBuilder<TransitCatalog>(
            future: _catalog,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const _NetworkNotice(
                  icon: Icons.sync_rounded,
                  message: 'Chargement des lignes et des arrêts…',
                  showProgress: true,
                );
              }

              if (snapshot.hasError) {
                return _NetworkNotice(
                  icon: Icons.cloud_off_rounded,
                  message: 'Impossible de charger les lignes et les arrêts.',
                  details: snapshot.error.toString(),
                  actionLabel: 'Réessayer',
                  onAction: _retry,
                );
              }

              final catalog = snapshot.data!;
              final query = _query.toLowerCase();
              final lines = catalog.lines.where((line) {
                return query.isEmpty ||
                    line.code.toLowerCase().contains(query) ||
                    line.name.toLowerCase().contains(query) ||
                    line.corridor.toLowerCase().contains(query) ||
                    line.stops.any(
                      (stop) =>
                          stop.name.toLowerCase().contains(query) ||
                          stop.zone.toLowerCase().contains(query),
                    );
              }).toList();
              final stops = catalog.stops.where((stop) {
                return query.isEmpty ||
                    stop.name.toLowerCase().contains(query) ||
                    stop.zone.toLowerCase().contains(query);
              }).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle('Lignes (${lines.length})'),
                  if (lines.isEmpty)
                    _emptyResults(
                      'Aucune ligne ne correspond à cette recherche.',
                    )
                  else
                    ...lines.map(_buildLineCard),
                  const SizedBox(height: 18),
                  _SectionTitle('Arrêts (${stops.length})'),
                  if (stops.isEmpty)
                    _emptyResults(
                      'Aucun arrêt ne correspond à cette recherche.',
                    )
                  else
                    ...stops.map(_buildStopCard),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLineCard(TransitLine line) {
    final endpoints = line.stops.isEmpty
        ? line.corridor
        : '${line.stops.first.name} → ${line.stops.last.name}';
    final details = <String>[
      if (line.estimatedMinutes != null)
        '${line.estimatedMinutes} min estimées',
      if (line.activeBusesCount != null)
        '${line.activeBusesCount} bus en service',
    ].join(' • ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _showLineDetails(line),
        borderRadius: BorderRadius.circular(20),
        child: _Card(
          child: Row(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: AppColors.lightGreen,
                child: Text(
                  line.code,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      endpoints,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        details,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${line.fareFcfa} FCFA',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: AppColors.darkGreen,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.muted,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStopCard(TransitStop stop) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Card(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        child: Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              color: AppColors.green,
              size: 20,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                stop.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              '${stop.zone} • ${stop.lineId}',
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyResults(String message) {
    return _Card(
      child: Text(message, style: const TextStyle(color: AppColors.muted)),
    );
  }
}

class _NetworkNotice extends StatelessWidget {
  const _NetworkNotice({
    required this.icon,
    required this.message,
    this.details,
    this.actionLabel,
    this.onAction,
    this.showProgress = false,
  });

  final IconData icon;
  final String message;
  final String? details;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (showProgress)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, color: AppColors.red),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (details != null) ...[
            const SizedBox(height: 8),
            Text(
              details!,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: AppColors.green,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w900,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(color: AppColors.muted, height: 1.4),
        ),
      ],
    );
  }
}

class _DetailPair extends StatelessWidget {
  const _DetailPair({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({
    required this.mode,
    required this.session,
    required this.onModeChanged,
    required this.onLogin,
    required this.onLogout,
    super.key,
  });

  final UserMode mode;
  final TransitSession? session;
  final ValueChanged<UserMode> onModeChanged;
  final VoidCallback onLogin;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'VOTRE ESPACE',
            title: 'Profil & préférences',
            subtitle: 'Gérez votre compte et choisissez votre espace de démonstration.',
          ),
          const SizedBox(height: 20),
          _Card(
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.lightGreen,
                  child: Icon(
                    Icons.person_rounded,
                    color: AppColors.green,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session?.user.name ?? 'Passager invité',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        session?.user.email ?? 'Mode découverte',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: session == null ? onLogin : onLogout,
                  child: Text(session == null ? 'Connexion' : 'Déconnexion'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Choisir un espace'),
          const SizedBox(height: 8),
          _ModeChoice(
            title: 'Passager',
            subtitle: 'Consulter les lignes et les arrêts',
            icon: Icons.person_pin_circle_outlined,
            selected: mode == UserMode.passenger,
            onTap: () => onModeChanged(UserMode.passenger),
          ),
          const SizedBox(height: 10),
          _ModeChoice(
            title: 'Chauffeur',
            subtitle: 'Suivre une tournée et gérer les passagers',
            icon: Icons.directions_bus_outlined,
            selected: mode == UserMode.driver,
            onTap: () => onModeChanged(UserMode.driver),
          ),
          const SizedBox(height: 10),
          _ModeChoice(
            title: 'Administrateur',
            subtitle: 'Superviser les signalements et le réseau',
            icon: Icons.admin_panel_settings_outlined,
            selected: mode == UserMode.admin,
            onTap: () => onModeChanged(UserMode.admin),
          ),
          const SizedBox(height: 20),
          const _DemoNote(),
        ],
      ),
    );
  }
}

class _ModeChoice extends StatelessWidget {
  const _ModeChoice({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: _Card(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: selected
                  ? AppColors.lightGreen
                  : AppColors.canvas,
              child: Icon(
                icon,
                color: selected ? AppColors.green : AppColors.muted,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AppColors.green : AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoNote extends StatelessWidget {
  const _DemoNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5D7),
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: AppColors.darkGreen,
            size: 19,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Les lignes viennent de l’API. Les trajets, paiements et autres éléments de démonstration sont fictifs.',
              style: TextStyle(
                color: AppColors.darkGreen,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({
    required this.apiClient,
    required this.onAuthenticated,
    this.requiredRole,
    super.key,
  });

  final TransitApiClient apiClient;
  final ValueChanged<TransitSession> onAuthenticated;
  final String? requiredRole;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _error;
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _selectDemoAccount(String role) {
    final identifier = switch (role) {
      'admin' => 'admin@tokpalive.bj',
      'driver' => 'chauffeur@tokpalive.bj',
      _ => 'passager@tokpalive.bj',
    };
    _identifierController.text = identifier;
    _passwordController.text = 'password123';
    setState(() => _error = null);
  }

  Future<void> _login() async {
    if (_isSubmitting) return;
    if (_identifierController.text.trim().isEmpty ||
        _passwordController.text.isEmpty) {
      setState(
        () => _error = 'Saisis ton e-mail ou téléphone et ton mot de passe.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final session = await widget.apiClient.login(
        identifier: _identifierController.text,
        password: _passwordController.text,
      );
      if (session.user.isSuspended) {
        await _rejectSession(session, 'Ce compte chauffeur est suspendu.');
        return;
      }
      if (widget.requiredRole != null &&
          session.user.role != widget.requiredRole) {
        await _rejectSession(session, 'Ce compte n’a pas accès à cet espace.');
        return;
      }
      if (!mounted) return;
      widget.onAuthenticated(session);
      Navigator.of(context).pop();
    } on TransitApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _rejectSession(TransitSession session, String message) async {
    try {
      await widget.apiClient.logout(session);
    } on TransitApiException catch (error) {
      message =
          '$message La session n’a pas pu être révoquée : ${error.message}';
    }
    if (mounted) setState(() => _error = message);
  }

  void _openSignUp() {
    final navigator = Navigator.of(context);
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SignUpPage(
          apiClient: widget.apiClient,
          onAuthenticated: widget.onAuthenticated,
          initialRole: widget.requiredRole == 'driver' ? 'driver' : 'passenger',
          allowRoleSelection: widget.requiredRole == null,
          onReturnToLogin: () => navigator.pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => LoginPage(
                apiClient: widget.apiClient,
                requiredRole: widget.requiredRole,
                onAuthenticated: widget.onAuthenticated,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const BrandLockup(compact: true)),
      body: _PageBody(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _Card(
              padding: const EdgeInsets.all(25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Image.asset(
                      'assets/images/autobus_logo.png',
                      semanticLabel: 'Logo Topka-Go',
                      width: 190,
                      height: 165,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Heureux de vous revoir !',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.requiredRole == null
                        ? 'Connecte-toi à ton compte Topka-Go.'
                        : 'Connecte-toi avec un compte ${widget.requiredRole == 'admin'
                              ? 'administrateur'
                              : widget.requiredRole == 'driver'
                              ? 'chauffeur'
                              : 'passager'}.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'E-mail ou téléphone',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  const SizedBox(height: 7),
                  TextField(
                    controller: _identifierController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      hintText: 'ex. +229 01 90 00 00 00',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Mot de passe',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  const SizedBox(height: 7),
                  TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      hintText: 'Votre mot de passe',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.red,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _PrimaryButton(
                    label: 'Se connecter',
                    icon: Icons.login_rounded,
                    onPressed: _login,
                  ),
                  if (widget.requiredRole != 'admin') ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _openSignUp,
                      child: const Text('Pas encore de compte ? S’inscrire'),
                    ),
                  ],
                  if (_isSubmitting) ...[
                    const SizedBox(height: 12),
                    const Center(child: CircularProgressIndicator()),
                  ],
                  const SizedBox(height: 20),
                  const Text(
                    'COMPTES DE DÉMONSTRATION',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .6,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (role, label) in [
                        ('passenger', 'Passager'),
                        ('driver', 'Chauffeur'),
                        ('admin', 'Admin'),
                      ])
                        OutlinedButton(
                          onPressed: () => _selectDemoAccount(role),
                          child: Text(label),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Mot de passe des comptes de démonstration : password123',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SignUpPage extends StatefulWidget {
  const SignUpPage({
    required this.apiClient,
    required this.onAuthenticated,
    required this.onReturnToLogin,
    required this.initialRole,
    required this.allowRoleSelection,
    super.key,
  });

  final TransitApiClient apiClient;
  final ValueChanged<TransitSession> onAuthenticated;
  final VoidCallback onReturnToLogin;
  final String initialRole;
  final bool allowRoleSelection;

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _plateController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  late String _accountType;
  String? _selectedLineId;
  Future<TransitCatalog>? _catalogFuture;
  TransitDriverApplication? _driverApplication;
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _accountType = widget.initialRole;
    if (_accountType == 'driver') {
      _catalogFuture = widget.apiClient.fetchCatalog();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _plateController.dispose();
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  void _selectAccountType(String accountType) {
    setState(() {
      _accountType = accountType;
      _error = null;
      if (accountType == 'passenger') {
        _selectedLineId = null;
      } else {
        _catalogFuture ??= widget.apiClient.fetchCatalog();
      }
    });
  }

  void _retryLoadingLines() {
    setState(() {
      _catalogFuture = widget.apiClient.refreshCatalog();
      _error = null;
    });
  }

  Widget _buildLinePicker() {
    final catalogFuture = _catalogFuture;
    if (catalogFuture == null) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<TransitCatalog>(
      future: catalogFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Impossible de charger les lignes.',
                style: TextStyle(color: AppColors.red, fontSize: 12),
              ),
              TextButton(
                onPressed: _retryLoadingLines,
                child: const Text('Réessayer'),
              ),
            ],
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final lines = snapshot.data!.lines;
        if (lines.isEmpty) {
          return const Text(
            'Aucune ligne disponible pour le moment.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          );
        }
        return DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: lines.any((line) => line.id == _selectedLineId)
              ? _selectedLineId
              : null,
          decoration: const InputDecoration(
            hintText: 'Choisis une ligne',
            prefixIcon: Icon(Icons.alt_route_rounded),
          ),
          items: lines
              .map(
                (line) => DropdownMenuItem(
                  value: line.id,
                  child: Text(
                    '${line.code} • ${line.name}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(growable: false),
          onChanged: (lineId) => setState(() => _selectedLineId = lineId),
        );
      },
    );
  }

  Future<void> _signUp() async {
    if (_isSubmitting) return;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      setState(
        () => _error = 'Remplis ton nom, ton e-mail et ton mot de passe.',
      );
      return;
    }
    if (_accountType == 'driver' && _plateController.text.trim().isEmpty) {
      setState(() => _error = 'Saisis le matricule de ton véhicule.');
      return;
    }
    if (_accountType == 'driver' && _selectedLineId == null) {
      setState(() => _error = 'Choisis la ligne prévue pour ton véhicule.');
      return;
    }
    if (!email.contains('@')) {
      setState(() => _error = 'Saisis une adresse e-mail valide.');
      return;
    }
    if (password.length < 6) {
      setState(
        () => _error = 'Le mot de passe doit contenir au moins 6 caractères.',
      );
      return;
    }
    if (password != _confirmationController.text) {
      setState(() => _error = 'Les deux mots de passe ne correspondent pas.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      if (_accountType == 'driver') {
        final application = await widget.apiClient.registerDriver(
          name: name,
          email: email,
          phone: _phoneController.text,
          password: password,
          plate: _plateController.text,
          lineId: _selectedLineId!,
        );
        if (!mounted) return;
        setState(() => _driverApplication = application);
      } else {
        final session = await widget.apiClient.registerPassenger(
          name: name,
          email: email,
          phone: _phoneController.text,
          password: password,
        );
        if (!mounted) return;
        widget.onAuthenticated(session);
        Navigator.of(context).pop();
      }
    } on TransitApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Retour à la connexion',
          onPressed: widget.onReturnToLogin,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const BrandLockup(compact: true),
      ),
      body: _PageBody(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _Card(
              padding: const EdgeInsets.all(25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_driverApplication != null) ...[
                    const Icon(
                      Icons.hourglass_top_rounded,
                      color: AppColors.gold,
                      size: 52,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Demande envoyée',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Merci ${_driverApplication!.name}. Ton compte chauffeur '
                      'et le véhicule ${_driverApplication!.plate} sont en attente '
                      'de validation par un administrateur.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _PrimaryButton(
                      label: 'Retour à la connexion',
                      icon: Icons.login_rounded,
                      onPressed: widget.onReturnToLogin,
                    ),
                  ] else ...[
                    Text(
                      _accountType == 'driver'
                          ? 'Inscription conducteur'
                          : 'Créer un compte',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _accountType == 'driver'
                          ? 'Enregistre ton véhicule et demande l’accès à l’espace chauffeur.'
                          : 'Inscris-toi gratuitement pour voyager avec Topka-Go.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 24),
                    if (widget.allowRoleSelection) ...[
                      const _AuthFieldLabel('Type de compte'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Passager'),
                            selected: _accountType == 'passenger',
                            onSelected: (_) => _selectAccountType('passenger'),
                          ),
                          ChoiceChip(
                            label: const Text('Conducteur'),
                            selected: _accountType == 'driver',
                            onSelected: (_) => _selectAccountType('driver'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                    ] else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Text(
                          _accountType == 'driver'
                              ? 'Compte conducteur'
                              : 'Compte passager',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    const _AuthFieldLabel('Nom complet'),
                    const SizedBox(height: 7),
                    TextField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Ex. Aïcha Hounsinou',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 15),
                    const _AuthFieldLabel('Adresse e-mail'),
                    const SizedBox(height: 7),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'exemple@email.com',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 15),
                    const _AuthFieldLabel('Téléphone (facultatif)'),
                    const SizedBox(height: 7),
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: '+229 01 90 00 00 00',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    if (_accountType == 'driver') ...[
                      const SizedBox(height: 15),
                      const _AuthFieldLabel('Matricule du véhicule'),
                      const SizedBox(height: 7),
                      TextField(
                        controller: _plateController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: 'Ex. BT 4521 RB',
                          prefixIcon: Icon(Icons.directions_bus_outlined),
                        ),
                      ),
                      const SizedBox(height: 15),
                      const _AuthFieldLabel('Ligne souhaitée'),
                      const SizedBox(height: 7),
                      _buildLinePicker(),
                    ],
                    const SizedBox(height: 15),
                    const _AuthFieldLabel('Mot de passe'),
                    const SizedBox(height: 7),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: '6 caractères minimum',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    const _AuthFieldLabel('Confirmer le mot de passe'),
                    const SizedBox(height: 7),
                    TextField(
                      controller: _confirmationController,
                      obscureText: _obscureConfirmation,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _signUp(),
                      decoration: InputDecoration(
                        hintText: 'Retape ton mot de passe',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscureConfirmation = !_obscureConfirmation,
                          ),
                          icon: Icon(
                            _obscureConfirmation
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.red,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    _PrimaryButton(
                      label: 'Créer mon compte',
                      icon: Icons.person_add_alt_1_rounded,
                      onPressed: _signUp,
                    ),
                    if (_isSubmitting) ...[
                      const SizedBox(height: 12),
                      const Center(child: CircularProgressIndicator()),
                    ],
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: widget.onReturnToLogin,
                      child: const Text('Déjà un compte ? Se connecter'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthFieldLabel extends StatelessWidget {
  const _AuthFieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
    );
  }
}

class RouteDetailsPage extends StatefulWidget {
  const RouteDetailsPage({
    required this.apiClient,
    required this.sessionProvider,
    required this.onLogin,
    this.departure = _sampleDeparture,
    this.destination = _sampleDestination,
    this.routeStops = _sampleRouteStops,
    super.key,
  });

  final TransitApiClient apiClient;
  final TransitSession? Function() sessionProvider;
  final Future<void> Function() onLogin;
  final TransitStop departure;
  final TransitStop destination;
  final List<TransitStop> routeStops;

  @override
  State<RouteDetailsPage> createState() => _RouteDetailsPageState();
}

class _RouteDetailsPageState extends State<RouteDetailsPage> {
  List<TransitBus> _buses = const [];
  String? _selectedBusId;
  String? _error;
  String? _requestMessage;
  bool _isLoading = true;
  bool _isSending = false;
  bool _requestSent = false;
  Timer? _refreshTimer;

  String get _lineId => widget.departure.lineId;

  @override
  void initState() {
    super.initState();
    _refreshBuses();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshBuses(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshBuses() async {
    try {
      final buses = await widget.apiClient.fetchBuses(
        lineId: _lineId,
        onlineOnly: true,
      );
      if (!mounted) return;
      final online = buses
          .where(
            (bus) =>
                bus.isActive && bus.driverId != null && bus.hasCoordinates,
          )
          .toList(growable: false);
      setState(() {
        _buses = online;
        if (_selectedBusId != null &&
            !online.any((bus) => bus.id == _selectedBusId)) {
          _selectedBusId = null;
          _requestSent = false;
          _requestMessage = null;
        }
        _isLoading = false;
        _error = null;
      });
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.message;
      });
    }
  }

  TransitBus? get _selectedBus {
    final busId = _selectedBusId;
    if (busId == null) return null;
    for (final bus in _buses) {
      if (bus.id == busId) return bus;
    }
    return null;
  }

  void _selectBus(TransitBus bus) {
    setState(() {
      _selectedBusId = _selectedBusId == bus.id ? null : bus.id;
      _requestSent = false;
      _requestMessage = null;
      _error = null;
    });
  }

  Future<void> _signalWaiting() async {
    final bus = _selectedBus;
    if (bus == null) return;

    var session = widget.sessionProvider();
    if (session == null) {
      await widget.onLogin();
      if (!mounted) return;
      session = widget.sessionProvider();
    }
    if (session == null) return;

    setState(() {
      _isSending = true;
      _error = null;
      _requestMessage = null;
    });

    try {
      await widget.apiClient.createWaitingRequest(
        session,
        lineId: _lineId,
        latitude: widget.departure.latitude!,
        longitude: widget.departure.longitude!,
        busId: bus.id,
      );
      if (!mounted) return;
      setState(() {
        _requestSent = true;
        _requestMessage =
            'Votre présence a été signalée à ${bus.driverName} (véhicule ${bus.plate}). Il vous voit sur sa carte pendant 10 minutes.';
      });
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final departure = widget.departure;
    final destination = widget.destination;
    final selected = _selectedBus;
    final hasStopCoordinates =
        departure.hasCoordinates && destination.hasCoordinates;

    String distanceLabel(TransitBus bus) {
      if (!departure.hasCoordinates) return '';
      final meters = const Distance().as(
        LengthUnit.Meter,
        LatLng(departure.latitude!, departure.longitude!),
        LatLng(bus.latitude!, bus.longitude!),
      );
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Chauffeurs proches',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _PageBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PageHeading(
              eyebrow: 'VOTRE ITINÉRAIRE',
              title: '${departure.name} → ${destination.name}',
              subtitle:
                  'Choisissez un chauffeur de la ligne $_lineId pour lui signaler votre présence.',
            ),
            const SizedBox(height: 16),
            _RouteMapCard(
              departure: departure,
              destination: destination,
              routeStops: widget.routeStops,
              buses: _buses,
              selectedBusId: _selectedBusId,
            ),
            const SizedBox(height: 16),
            _SectionTitle('Chauffeurs sur $_lineId'),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_buses.isEmpty)
              const _Card(
                child: Text(
                  'Aucun chauffeur ne partage actuellement sa position sur cette ligne. Réessayez dans quelques instants.',
                  style: TextStyle(color: AppColors.muted),
                ),
              )
            else
              _DriverPicker(
                buses: _buses,
                selectedBusId: _selectedBusId,
                onSelect: _selectBus,
                distanceLabel: distanceLabel,
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              _Card(
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (_requestSent && _requestMessage != null)
              _Card(
                child: Text(
                  _requestMessage!,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else if (_buses.isNotEmpty && hasStopCoordinates) ...[
              if (selected == null)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Center(
                    child: Text(
                      'Choisissez un chauffeur dans la liste pour lui signaler votre présence.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ),
                ),
              _PrimaryButton(
                label: _isSending
                    ? 'Envoi en cours…'
                    : selected == null
                    ? 'Choisissez un chauffeur'
                    : 'Signaler ma présence à ${selected.driverName.split(' ').first}',
                icon: Icons.notifications_active_outlined,
                onPressed: _isSending || selected == null
                    ? null
                    : _signalWaiting,
              ),
            ],
            const SizedBox(height: 10),
            const Center(
              child: Text(
                'Aucun paiement dans l’application. Le règlement se fait en présentiel auprès du chauffeur.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteMapCard extends StatelessWidget {
  const _RouteMapCard({
    this.departure = _sampleDeparture,
    this.destination = _sampleDestination,
    this.routeStops = _sampleRouteStops,
    this.livePosition,
    this.buses = const [],
    this.selectedBusId,
  });

  final TransitStop departure;
  final TransitStop destination;
  final List<TransitStop> routeStops;
  final LatLng? livePosition;
  final List<TransitBus> buses;
  final String? selectedBusId;

  @override
  Widget build(BuildContext context) {
    if (!departure.hasCoordinates || !destination.hasCoordinates) {
      return const _Card(
        child: Text(
          'La carte ne peut pas afficher ces arrêts sans coordonnées.',
          style: TextStyle(color: AppColors.muted),
        ),
      );
    }

    final start = LatLng(departure.latitude!, departure.longitude!);
    final end = LatLng(destination.latitude!, destination.longitude!);
    final routePoints = routeStops
        .where((stop) => stop.hasCoordinates)
        .map((stop) => LatLng(stop.latitude!, stop.longitude!))
        .toList(growable: false);
    final points = routePoints.length > 1 ? routePoints : [start, end];
    final currentPosition = livePosition;
    final cameraPoints = List<LatLng>.of(points);
    if (currentPosition != null) cameraPoints.add(currentPosition);

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 300,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: LatLng(
              (start.latitude + end.latitude) / 2,
              (start.longitude + end.longitude) / 2,
            ),
            initialZoom: 12,
            initialCameraFit: CameraFit.coordinates(
              coordinates: cameraPoints,
              padding: const EdgeInsets.all(72),
              minZoom: 8,
              maxZoom: 14,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.autobus_app',
              maxNativeZoom: 19,
            ),
            PolylineLayer(
              polylines: [
                Polyline(
                  points: points,
                  strokeWidth: 5,
                  color: AppColors.green,
                ),
              ],
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: start,
                  width: 160,
                  height: 70,
                  alignment: Alignment.bottomCenter,
                  child: _MapPin(label: departure.name, color: AppColors.green),
                ),
                Marker(
                  point: end,
                  width: 160,
                  height: 70,
                  alignment: Alignment.bottomCenter,
                  child: _MapPin(label: destination.name, color: AppColors.red),
                ),
                if (currentPosition case final point?)
                  Marker(
                    point: point,
                    width: 48,
                    height: 48,
                    child: const Icon(
                      Icons.directions_bus_filled_rounded,
                      color: AppColors.gold,
                      size: 38,
                    ),
                  ),
                for (final bus in buses)
                  if (bus.hasCoordinates)
                    Marker(
                      point: LatLng(bus.latitude!, bus.longitude!),
                      width: 56,
                      height: 56,
                      child: Tooltip(
                        message: '${bus.driverName} • ${bus.plate}',
                        child: Icon(
                          Icons.directions_bus_filled_rounded,
                          color: bus.id == selectedBusId
                              ? AppColors.darkGreen
                              : AppColors.green,
                          size: bus.id == selectedBusId ? 50 : 36,
                        ),
                      ),
                    ),
              ],
            ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 160),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
          ),
        ),
        Icon(Icons.location_on_rounded, color: color, size: 24),
      ],
    );
  }
}

class TrackingPage extends StatefulWidget {
  const TrackingPage({
    required this.apiClient,
    required this.sessionProvider,
    required this.onLogin,
    this.locationProvider,
    this.positionStreamProvider,
    super.key,
  });

  final TransitApiClient apiClient;
  final TransitSession? Function() sessionProvider;
  final Future<void> Function() onLogin;
  final Future<Position> Function()? locationProvider;
  final Stream<Position> Function()? positionStreamProvider;

  @override
  State<TrackingPage> createState() => _TrackingPageState();
}

class _TrackingPageState extends State<TrackingPage> {
  TransitCatalog? _catalog;
  TransitLine? _selectedLine;
  Position? _position;
  List<TransitBus> _buses = const [];
  StreamSubscription<Position>? _positionSubscription;
  Timer? _refreshTimer;
  String? _error;
  String? _requestMessage;
  bool _isLoading = true;
  bool _isSending = false;
  bool _requestSent = false;
  bool _isDemoPosition = false;
  String? _selectedBusId;

  @override
  void initState() {
    super.initState();
    _loadMap();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshBuses(),
    );
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadMap() async {
    final position = await _resolvePosition();

    try {
      final catalog = await widget.apiClient.fetchCatalog();
      if (!mounted) return;
      setState(() {
        _position = position;
        _catalog = catalog;
        _selectedLine = catalog.lines.isEmpty ? null : catalog.lines.first;
        _isLoading = false;
        _error = null;
      });
      if (!_isDemoPosition) {
        _listenForLocationUpdates();
      }
      await _refreshBuses();
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  /// Récupère la position réelle, avec repli sur une position de démonstration
  /// (GPS muet, refusé, imprécis ou hors du réseau) pour ne jamais bloquer l’écran.
  Future<Position> _resolvePosition() async {
    Position? position;

    try {
      position = await (widget.locationProvider ?? _getCurrentPosition)()
          .timeout(_locationTimeout);
    } on TimeoutException {
      position = null;
    } on LocationAccessException {
      position = null;
    } on Exception {
      position = null;
    }

    final withoutGps =
        position == null || position.accuracy > 150;
    final outsideNetwork = position != null &&
        const Distance().as(
              LengthUnit.Meter,
              _networkCenter,
              LatLng(position.latitude, position.longitude),
            ) >
            _maxNetworkDistanceMeters;

    if (withoutGps || outsideNetwork) {
      _isDemoPosition = true;
      return _demoPosition();
    }

    _isDemoPosition = false;
    return position;
  }

  void _listenForLocationUpdates() {
    _positionSubscription?.cancel();
    final positionStream =
        widget.positionStreamProvider?.call() ??
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          ),
        );
    _positionSubscription = positionStream.listen(
      (position) {
        if (!mounted || position.accuracy > 150) return;
        setState(() => _position = position);
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(
          () => _error = 'La mise à jour de la position a échoué : $error',
        );
      },
    );
  }

  Future<void> _refreshBuses() async {
    final line = _selectedLine;
    if (line == null) return;

    try {
      final buses = await widget.apiClient.fetchBuses(
        lineId: line.id,
        onlineOnly: true,
      );
      if (!mounted) return;
      final online = buses
          .where(
            (bus) =>
                bus.isActive && bus.driverId != null && bus.hasCoordinates,
          )
          .toList(growable: false);
      setState(() {
        _buses = online;
        // Le chauffeur choisi a pu se déconnecter entre deux rafraîchissements.
        if (_selectedBusId != null &&
            !online.any((bus) => bus.id == _selectedBusId)) {
          _selectedBusId = null;
          _requestSent = false;
          _requestMessage = null;
        }
        _error = null;
      });
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  void _selectLine(String? lineId) {
    if (lineId == null || _catalog == null) return;
    final selected = _catalog!.lines.where((line) => line.id == lineId);
    if (selected.isEmpty) return;
    setState(() {
      _selectedLine = selected.first;
      _buses = const [];
      _requestSent = false;
      _requestMessage = null;
    });
    unawaited(_refreshBuses());
  }

  List<TransitBus> get _nearestBuses {
    final position = _position;
    if (position == null) return const [];
    final origin = LatLng(position.latitude, position.longitude);
    final buses = [..._buses]
      ..sort((first, second) {
        final firstDistance = _distanceTo(origin, first);
        final secondDistance = _distanceTo(origin, second);
        return firstDistance.compareTo(secondDistance);
      });
    return buses;
  }

  double _distanceTo(LatLng origin, TransitBus bus) {
    return const Distance().as(
      LengthUnit.Meter,
      origin,
      LatLng(bus.latitude!, bus.longitude!),
    );
  }

  TransitBus? get _selectedBus {
    final busId = _selectedBusId;
    if (busId == null) return null;
    for (final bus in _buses) {
      if (bus.id == busId) return bus;
    }
    return null;
  }

  void _selectBus(TransitBus bus) {
    setState(() {
      if (_selectedBusId == bus.id) {
        _selectedBusId = null;
      } else {
        _selectedBusId = bus.id;
      }
      _requestSent = false;
      _requestMessage = null;
      _error = null;
    });
  }

  Future<void> _signalWaiting() async {
    final position = _position;
    final line = _selectedLine;
    final bus = _selectedBus;
    if (position == null || line == null || bus == null) return;

    var session = widget.sessionProvider();
    if (session == null) {
      await widget.onLogin();
      if (!mounted) return;
      session = widget.sessionProvider();
    }
    if (session == null) return;

    setState(() {
      _isSending = true;
      _error = null;
      _requestMessage = null;
    });
    try {
      await widget.apiClient.createWaitingRequest(
        session,
        lineId: line.id,
        latitude: position.latitude,
        longitude: position.longitude,
        busId: bus.id,
      );
      if (!mounted) return;
      setState(() {
        _requestSent = true;
        _requestMessage =
            'Votre présence a été signalée à ${bus.driverName} (véhicule ${bus.plate}). Il vous voit sur sa carte pendant 10 minutes.';
      });
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final position = _position;
    final line = _selectedLine;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Chauffeurs proches',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _PageBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PageHeading(
              eyebrow: 'CARTE EN DIRECT',
              title: 'Trouvez un chauffeur proche',
              subtitle:
                  'Choisissez une ligne pour voir les véhicules connectés.',
            ),
            if (_isDemoPosition) ...[
              const SizedBox(height: 12),
              _Card(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.green,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Position de démonstration (Abomey-Calavi) : votre GPS '
                        'n’a pas répondu. Les chauffeurs affichés sont réels.',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_catalog != null)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: line?.id,
                decoration: const InputDecoration(
                  labelText: 'Ligne souhaitée',
                  prefixIcon: Icon(Icons.alt_route_rounded),
                ),
                items: _catalog!.lines
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.id,
                        child: Text('${item.code} • ${item.name}'),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _selectLine,
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _Card(
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _error = null;
                  });
                  _loadMap();
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Réessayer'),
              ),
            ],
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (position != null) ...[
              const SizedBox(height: 16),
              _Card(
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 350,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: LatLng(
                          position.latitude,
                          position.longitude,
                        ),
                        initialZoom: 14,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.autobus_app',
                          maxNativeZoom: 19,
                        ),
                        if (line != null && line.stops.length > 1)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: line.stops
                                    .where((stop) => stop.hasCoordinates)
                                    .map(
                                      (stop) => LatLng(
                                        stop.latitude!,
                                        stop.longitude!,
                                      ),
                                    )
                                    .toList(growable: false),
                                strokeWidth: 4,
                                color: AppColors.green,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(
                                position.latitude,
                                position.longitude,
                              ),
                              width: 48,
                              height: 48,
                              child: const Tooltip(
                                message: 'Votre position',
                                child: Icon(
                                  Icons.person_pin_circle_rounded,
                                  color: AppColors.red,
                                  size: 42,
                                ),
                              ),
                            ),
                            for (final bus in _nearestBuses)
                              Marker(
                                point: LatLng(bus.latitude!, bus.longitude!),
                                width: 56,
                                height: 56,
                                child: Tooltip(
                                  message: '${bus.driverName} • ${bus.plate}',
                                  child: Icon(
                                    Icons.directions_bus_filled_rounded,
                                    color: bus.id == _selectedBusId
                                        ? AppColors.darkGreen
                                        : AppColors.green,
                                    size: bus.id == _selectedBusId ? 50 : 36,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        SimpleAttributionLayer.singleLink(
                          text: '© OpenStreetMap contributors',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle(
                line == null
                    ? 'Chauffeurs disponibles'
                    : 'Chauffeurs sur ${line.code}',
              ),
              if (_nearestBuses.isEmpty)
                const _Card(
                  child: Text(
                    'Aucun chauffeur ne partage actuellement sa position sur cette ligne. Réessayez dans quelques instants.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              else
                _DriverPicker(
                  buses: _nearestBuses,
                  selectedBusId: _selectedBusId,
                  onSelect: _selectBus,
                  distanceLabel: (bus) =>
                      '${(_distanceTo(LatLng(position.latitude, position.longitude), bus) / 1000).toStringAsFixed(1)} km',
                ),
              const SizedBox(height: 8),
              if (_requestSent && _requestMessage != null)
                _Card(
                  child: Text(
                    _requestMessage!,
                    style: const TextStyle(
                      color: AppColors.green,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else if (_nearestBuses.isNotEmpty) ...[
                if (_selectedBus == null)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Center(
                      child: Text(
                        'Choisissez un chauffeur dans la liste pour lui signaler votre présence.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                _PrimaryButton(
                  label: _isSending
                      ? 'Envoi en cours…'
                      : _selectedBus == null
                      ? 'Choisissez un chauffeur'
                      : 'Signaler ma présence à ${_selectedBus!.driverName.split(' ').first}',
                  icon: Icons.notifications_active_outlined,
                  onPressed: _isSending || _selectedBus == null
                      ? null
                      : _signalWaiting,
                ),
              ],
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Aucun paiement dans l’application. Le règlement se fait en présentiel auprès du chauffeur.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class DriverDashboard extends StatelessWidget {
  const DriverDashboard({this.apiClient, this.session, super.key});

  final TransitApiClient? apiClient;
  final TransitSession? session;

  @override
  Widget build(BuildContext context) {
    final apiClient = this.apiClient;
    final session = this.session;
    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'ESPACE CHAUFFEUR',
            title: 'Demandes d’attente',
            subtitle:
                'Les passagers proches signalent leur point sur la carte.',
          ),
          if (apiClient != null && session != null) ...[
            const SizedBox(height: 18),
            _DriverWaitingRequests(apiClient: apiClient, session: session),
          ],
          const SizedBox(height: 18),
          const _Card(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppColors.lightGreen,
                child: Icon(Icons.my_location_rounded, color: AppColors.green),
              ),
              title: Text(
                'Position du véhicule',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                'Elle est partagée uniquement pendant une tournée active.',
              ),
            ),
          ),
          const SizedBox(height: 18),
          _PrimaryButton(
            label: 'Démarrer ma tournée',
            icon: Icons.play_arrow_rounded,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DriverNavigationPage(
                  apiClient: apiClient,
                  session: session,
                  started: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const _SectionTitle('Actions rapides'),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _ActionTile(
                icon: Icons.navigation_outlined,
                label: 'Navigation',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DriverNavigationPage(
                      apiClient: apiClient,
                      session: session,
                    ),
                  ),
                ),
              ),
              _ActionTile(
                icon: Icons.report_outlined,
                label: 'Signaler un incident',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DriverIncidentReportPage(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DriverWaitingRequests extends StatefulWidget {
  const _DriverWaitingRequests({
    required this.apiClient,
    required this.session,
  });

  final TransitApiClient apiClient;
  final TransitSession session;

  @override
  State<_DriverWaitingRequests> createState() => _DriverWaitingRequestsState();
}

class _DriverWaitingRequestsState extends State<_DriverWaitingRequests> {
  List<TransitWaitingRequest> _requests = const [];
  Timer? _timer;
  String? _error;
  bool _isLoading = true;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      final requests = await widget.apiClient.fetchWaitingRequests(
        widget.session,
      );
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _error = null;
        _isLoading = false;
      });
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    } finally {
      _isRefreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Passagers en attente'),
        if (_isLoading)
          const _Card(child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Réessayer'),
                ),
              ],
            ),
          )
        else if (_requests.isEmpty)
          const _Card(
            child: Text(
              'Aucun point d’attente signalé sur vos lignes pour le moment.',
              style: TextStyle(color: AppColors.muted),
            ),
          )
        else
          ..._requests.map(
            (request) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _WaitingPointCard(request: request),
            ),
          ),
      ],
    );
  }
}

class _WaitingPointCard extends StatelessWidget {
  const _WaitingPointCard({required this.request});

  final TransitWaitingRequest request;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(request.latitude, request.longitude);
    final expiry = request.expiresAt.toLocal();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Une personne attend • ${request.lineCode}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 150,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: FlutterMap(
                options: MapOptions(initialCenter: point, initialZoom: 15),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.autobus_app',
                    maxNativeZoom: 19,
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 42,
                        height: 48,
                        child: const Icon(
                          Icons.person_pin_circle_rounded,
                          color: AppColors.red,
                          size: 40,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${request.lineName} • Point partagé jusqu’à ${expiry.hour.toString().padLeft(2, '0')}:${expiry.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class DriverNavigationPage extends StatefulWidget {
  const DriverNavigationPage({
    this.apiClient,
    this.session,
    this.started = false,
    super.key,
  });

  final TransitApiClient? apiClient;
  final TransitSession? session;
  final bool started;

  @override
  State<DriverNavigationPage> createState() => _DriverNavigationPageState();
}

class _DriverNavigationPageState extends State<DriverNavigationPage> {
  late bool _isStarted = widget.started;
  bool _isStarting = false;
  StreamSubscription<Position>? _positionSubscription;
  TransitBus? _bus;
  TransitLine? _line;
  LatLng? _driverPosition;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    if (_isStarted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startTracking());
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }

  Future<void> _startTracking() async {
    final apiClient = widget.apiClient;
    final session = widget.session;
    if (apiClient == null || session == null) {
      if (mounted) {
        setState(() {
          _isStarted = false;
          _locationError =
              'Connectez-vous comme chauffeur pour partager votre GPS.';
        });
      }
      return;
    }

    setState(() {
      _isStarting = true;
      _locationError = null;
    });
    try {
      final position = await _getCurrentPosition();
      if (position.accuracy > 150) {
        throw const LocationAccessException(
          'La précision GPS est trop faible. Réessayez dans un endroit dégagé.',
        );
      }

      final buses = await apiClient.fetchBuses();
      final driverBuses = buses
          .where((bus) => bus.driverId == session.user.id && bus.isActive)
          .toList(growable: false);
      if (driverBuses.isEmpty) {
        throw const TransitApiException(
          'Aucun véhicule actif n’est associé à ce compte chauffeur.',
        );
      }
      final bus = driverBuses.first;
      final catalog = await apiClient.fetchCatalog();
      final lines = catalog.lines.where((line) => line.id == bus.lineId);
      if (lines.isEmpty) {
        throw const TransitApiException(
          'La ligne de votre véhicule est introuvable.',
        );
      }
      await apiClient.updateBusLocation(
        session,
        busId: bus.id,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;

      setState(() {
        _bus = bus;
        _line = lines.first;
        _driverPosition = LatLng(position.latitude, position.longitude);
        _isStarted = true;
      });
      _positionSubscription?.cancel();
      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 10,
            ),
          ).listen(
            (nextPosition) {
              if (nextPosition.accuracy <= 150) {
                unawaited(_publishPosition(nextPosition));
              }
            },
            onError: (Object error) {
              if (mounted) {
                setState(
                  () =>
                      _locationError = 'Le suivi GPS a été interrompu : $error',
                );
              }
            },
          );
    } on LocationAccessException catch (error) {
      if (mounted) {
        setState(() {
          _isStarted = false;
          _locationError = error.message;
        });
      }
    } on TransitApiException catch (error) {
      if (mounted) {
        setState(() {
          _isStarted = false;
          _locationError = error.message;
        });
      }
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Future<void> _publishPosition(Position position) async {
    final apiClient = widget.apiClient;
    final session = widget.session;
    final bus = _bus;
    if (apiClient == null || session == null || bus == null) return;

    try {
      await apiClient.updateBusLocation(
        session,
        busId: bus.id,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;
      setState(() {
        _driverPosition = LatLng(position.latitude, position.longitude);
        _locationError = null;
      });
    } on TransitApiException catch (error) {
      if (mounted) setState(() => _locationError = error.message);
    }
  }

  Future<void> _toggleTour() async {
    if (_isStarted) {
      await _positionSubscription?.cancel();
      _positionSubscription = null;
      if (mounted) {
        setState(() {
          _isStarted = false;
          _locationError = null;
        });
      }
      return;
    }

    await _startTracking();
  }

  @override
  Widget build(BuildContext context) {
    final line = _line;
    final session = widget.session;
    final apiClient = widget.apiClient;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Navigation de tournée',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _PageBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PageHeading(
              eyebrow: _isStarted ? 'TOURNÉE EN COURS' : 'ITINÉRAIRE',
              title: _isStarted ? 'Position partagée' : 'Préparer la tournée',
              subtitle:
                  line?.name ??
                  'Démarrez la tournée pour partager votre position GPS.',
            ),
            const SizedBox(height: 20),
            if (line != null && line.stops.length > 1)
              _RouteMapCard(
                departure: line.stops.first,
                destination: line.stops.last,
                routeStops: line.stops,
                livePosition: _driverPosition,
              )
            else
              const _Card(
                child: Text(
                  'La carte de votre ligne s’affichera après le démarrage de la tournée.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            if (_locationError != null) ...[
              const SizedBox(height: 12),
              _Card(
                child: Text(
                  _locationError!,
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            if (apiClient != null && session != null && _isStarted) ...[
              const SizedBox(height: 18),
              _DriverWaitingRequests(apiClient: apiClient, session: session),
            ],
            const SizedBox(height: 18),
            _PrimaryButton(
              label: _isStarting
                  ? 'Activation du GPS…'
                  : _isStarted
                  ? 'Terminer ma tournée'
                  : 'Démarrer ma tournée',
              icon: _isStarted ? Icons.stop_rounded : Icons.play_arrow_rounded,
              onPressed: _isStarting ? () {} : _toggleTour,
            ),
            const SizedBox(height: 10),
            const Text(
              'La position GPS est partagée avec les passagers uniquement pendant la tournée active.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class DriverIncidentReportPage extends StatefulWidget {
  const DriverIncidentReportPage({super.key});

  @override
  State<DriverIncidentReportPage> createState() =>
      _DriverIncidentReportPageState();
}

class _DriverIncidentReportPageState extends State<DriverIncidentReportPage> {
  final _descriptionController = TextEditingController();
  String? _category;
  String? _message;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  void _prepareReport() {
    if (_category == null) {
      setState(() => _message = 'Choisis le type d’incident.');
      return;
    }
    if (_descriptionController.text.trim().length < 10) {
      setState(() => _message = 'Décris l’incident en 10 caractères minimum.');
      return;
    }
    setState(
      () => _message = 'Le formulaire est complet, mais l’envoi des incidents chauffeurs n’est pas encore relié au serveur.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Signaler un incident',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: _PageBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PageHeading(
              eyebrow: 'ASSISTANCE',
              title: 'Décrire un incident',
              subtitle: 'Transmets les informations utiles à la supervision.',
            ),
            const SizedBox(height: 20),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _category,
                    decoration: const InputDecoration(
                      labelText: 'Type d’incident',
                      prefixIcon: Icon(Icons.warning_amber_rounded),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'breakdown',
                        child: Text('Panne du véhicule'),
                      ),
                      DropdownMenuItem(
                        value: 'accident',
                        child: Text('Accident ou danger'),
                      ),
                      DropdownMenuItem(
                        value: 'delay',
                        child: Text('Retard ou arrêt manqué'),
                      ),
                      DropdownMenuItem(value: 'other', child: Text('Autre')),
                    ],
                    onChanged: (value) => setState(() {
                      _category = value;
                      _message = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _descriptionController,
                    minLines: 4,
                    maxLines: 7,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Décris ce qui s’est passé…',
                      alignLabelWithHint: true,
                    ),
                    onChanged: (_) {
                      if (_message != null) {
                        setState(() => _message = null);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  _PrimaryButton(
                    label: 'Préparer le signalement',
                    icon: Icons.send_outlined,
                    onPressed: _prepareReport,
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _message!,
                      style: const TextStyle(
                        color: AppColors.darkGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _IncidentStatus { open, inProgress, resolved, dismissed }

class _DemoIncident {
  _DemoIncident({
    required this.id,
    required this.category,
    required this.driver,
    required this.bus,
    required this.line,
    required this.description,
    required this.reportedAt,
    required this.priority,
    this.reportId,
    this.driverId,
  });

  final String id;
  final String category;
  final String driver;
  final String bus;
  final String line;
  final String description;
  final String reportedAt;
  final bool priority;
  final int? reportId;
  final int? driverId;
  _IncidentStatus status = _IncidentStatus.open;
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({this.apiClient, this.session, super.key});

  final TransitApiClient? apiClient;
  final TransitSession? session;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  bool _isLoading = false;
  String? _loadError;
  final _drivers = <TransitDriver>[];
  bool get _isRemote => widget.apiClient != null && widget.session != null;

  final _incidents = [
    _DemoIncident(
      id: 'INC-204',
      category: 'Conduite dangereuse',
      driver: 'Koffi Mensah',
      bus: 'BT 4521 RB',
      line: 'L1 • UAC — Dantokpa',
      description: 'Un passager signale une conduite dangereuse sur le trajet vers Dantokpa.',
      reportedAt: 'Aujourd’hui • 14:32',
      priority: true,
    ),
    _DemoIncident(
      id: 'INC-203',
      category: 'Arrêt non desservi',
      driver: 'Sèna Dossou',
      bus: 'AX 1180 RB',
      line: 'L1 • UAC — Dantokpa',
      description: 'Le bus aurait dépassé l’arrêt Étoile Rouge sans prendre de passagers.',
      reportedAt: 'Aujourd’hui • 13:18',
      priority: false,
    ),
    _DemoIncident(
      id: 'INC-202',
      category: 'Comportement inapproprié',
      driver: 'Romaric Tossou',
      bus: 'BZ 3309 RB',
      line: 'L2 • Étoile Rouge — Haie Vive',
      description: 'Un voyageur demande une vérification suite à un échange conflictuel.',
      reportedAt: 'Aujourd’hui • 11:46',
      priority: false,
    ),
  ];
  final _suspendedDrivers = <String>{};
  bool _showResolvedIncidents = false;

  int get _openIncidentCount => _incidents
      .where(
        (incident) =>
            incident.status != _IncidentStatus.resolved &&
            incident.status != _IncidentStatus.dismissed,
      )
      .length;

  @override
  void initState() {
    super.initState();
    if (_isRemote) {
      _incidents.clear();
      _loadAdminData();
    }
  }

  Future<void> _loadAdminData() async {
    final apiClient = widget.apiClient;
    final session = widget.session;
    if (apiClient == null || session == null) return;

    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object>([
        apiClient.fetchDriverReports(session),
        apiClient.fetchDrivers(session),
      ]);
      final reportsValue = results[0];
      final driversValue = results[1];
      if (reportsValue is! List<TransitDriverReport> ||
          driversValue is! List<TransitDriver>) {
        throw const TransitApiException(
          'Les données du tableau de bord sont invalides.',
        );
      }
      final reports = reportsValue;
      final drivers = driversValue;
      if (!mounted) return;
      setState(() {
        _incidents
          ..clear()
          ..addAll(reports.map(_toIncident));
        _drivers
          ..clear()
          ..addAll(drivers);
        _suspendedDrivers
          ..clear()
          ..addAll(
            drivers
                .where((driver) => driver.isSuspended)
                .map((driver) => driver.id.toString()),
          );
        _isLoading = false;
      });
    } on TransitApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = error.message;
      });
    }
  }

  _DemoIncident _toIncident(TransitDriverReport report) {
    final status = switch (report.status) {
      'in_progress' => _IncidentStatus.inProgress,
      'resolved' => _IncidentStatus.resolved,
      'dismissed' => _IncidentStatus.dismissed,
      _ => _IncidentStatus.open,
    };
    final category = switch (report.category) {
      'dangerous_driving' => 'Conduite dangereuse',
      'missed_stop' => 'Arrêt non desservi',
      'inappropriate_behavior' => 'Comportement inapproprié',
      _ => report.category.replaceAll('_', ' '),
    };
    return _DemoIncident(
      id: 'INC-${report.id}',
      category: category,
      driver: report.driverName,
      bus: report.busPlate,
      line: report.lineId,
      description: report.description,
      reportedAt: report.reportedAt,
      priority: report.priority == 'high',
      reportId: report.id,
      driverId: report.driverId,
    )..status = status;
  }

  Future<void> _reviewIncident(_DemoIncident incident) async {
    final action = await showDialog<_IncidentStatus>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${incident.id} • ${incident.category}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(incident.description),
            const SizedBox(height: 14),
            Text(
              'Chauffeur : ${incident.driver}\n'
              'Véhicule : ${incident.bus}\n'
              'Ligne : ${incident.line}\n'
              'Signalé : ${incident.reportedAt}',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          if (incident.status == _IncidentStatus.open)
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, _IncidentStatus.inProgress),
              child: const Text('Prendre en charge'),
            ),
          if (incident.status != _IncidentStatus.resolved &&
              incident.status != _IncidentStatus.dismissed)
            FilledButton(
              onPressed: () => Navigator.pop(context, _IncidentStatus.resolved),
              child: const Text('Clôturer le signalement'),
            ),
          if (incident.status != _IncidentStatus.resolved &&
              incident.status != _IncidentStatus.dismissed)
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, _IncidentStatus.dismissed),
              child: const Text('Classer sans suite'),
            ),
        ],
      ),
    );

    if (action == null || !mounted) return;
    if (_isRemote) {
      final reportId = incident.reportId;
      final apiClient = widget.apiClient!;
      final session = widget.session!;
      final status = switch (action) {
        _IncidentStatus.inProgress => 'in_progress',
        _IncidentStatus.resolved => 'resolved',
        _IncidentStatus.dismissed => 'dismissed',
        _IncidentStatus.open => 'open',
      };
      try {
        await apiClient.updateDriverReport(
          session,
          reportId: reportId!,
          status: status,
        );
      } on TransitApiException catch (error) {
        if (mounted) _showMessage(context, error.message);
        return;
      }
    }
    if (!mounted) return;
    setState(() => incident.status = action);
    _showMessage(
      context,
      _isRemote
          ? 'Signalement ${incident.id} mis à jour.'
          : action == _IncidentStatus.resolved
          ? 'Signalement ${incident.id} clôturé (démo).'
          : 'Signalement ${incident.id} pris en charge (démo).',
    );
  }

  Future<void> _suspendDriver(_DemoIncident incident) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Suspendre ce chauffeur ?'),
        content: Text(
          _isRemote
              ? 'Confirmer la suspension de ${incident.driver} ?'
              : 'La suspension de ${incident.driver} sera simulée. '
                    'Aucune modification ne sera enregistrée dans le backend.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer la suspension'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    if (_isRemote) {
      try {
        final response = await widget.apiClient!.setDriverSuspension(
          widget.session!,
          driverId: incident.driverId!,
          suspended: true,
          reason: 'Suspension après ${incident.id}',
        );
        if (!mounted) return;
        final driver = _preserveDriverDetails(incident.driverId!, response);
        setState(() {
          _suspendedDrivers.add(driver.id.toString());
          final index = _drivers.indexWhere((item) => item.id == driver.id);
          if (index >= 0) _drivers[index] = driver;
        });
      } on TransitApiException catch (error) {
        if (mounted) _showMessage(context, error.message);
        return;
      }
      _showMessage(context, '${incident.driver} suspendu.');
      return;
    }
    setState(() => _suspendedDrivers.add(incident.driver));
    _showMessage(context, '${incident.driver} suspendu (démo).');
  }

  Future<void> _toggleDriverSuspension(TransitDriver driver) async {
    final suspended = !driver.isSuspended;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          suspended ? 'Suspendre ce chauffeur ?' : 'Réactiver ce chauffeur ?',
        ),
        content: Text(
          '${driver.name} ${suspended ? 'ne pourra plus gérer ses trajets' : 'pourra de nouveau utiliser son compte'}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(suspended ? 'Confirmer la suspension' : 'Réactiver'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final response = await widget.apiClient!.setDriverSuspension(
        widget.session!,
        driverId: driver.id,
        suspended: suspended,
        reason: suspended ? 'Suspension effectuée par un administrateur' : null,
      );
      if (!mounted) return;
      final updated = _preserveDriverDetails(driver.id, response);
      setState(() {
        final index = _drivers.indexWhere((item) => item.id == driver.id);
        if (index >= 0) _drivers[index] = updated;
        if (suspended) {
          _suspendedDrivers.add(driver.id.toString());
        } else {
          _suspendedDrivers.remove(driver.id.toString());
        }
      });
      _showMessage(
        context,
        suspended ? '${driver.name} suspendu.' : '${driver.name} réactivé.',
      );
    } on TransitApiException catch (error) {
      if (mounted) _showMessage(context, error.message);
    }
  }

  Future<void> _approveDriver(TransitDriver driver) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Valider cette inscription ?'),
        content: Text(
          'Confirmer le compte de ${driver.name} et le véhicule '
          '${driver.vehiclePlates.join(', ')} ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Approuver'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final response = await widget.apiClient!.approveDriver(
        widget.session!,
        driverId: driver.id,
      );
      if (!mounted) return;
      final updated = _preserveDriverDetails(driver.id, response);
      setState(() {
        final index = _drivers.indexWhere((item) => item.id == driver.id);
        if (index >= 0) _drivers[index] = updated;
      });
      _showMessage(context, '${driver.name} approuvé et activé.');
    } on TransitApiException catch (error) {
      if (mounted) _showMessage(context, error.message);
    }
  }

  TransitDriver _preserveDriverDetails(int driverId, TransitDriver response) {
    final existing = _drivers.where((driver) => driver.id == driverId);
    if (existing.isEmpty) return response;
    final driver = existing.first;
    return TransitDriver(
      id: response.id,
      name: response.name,
      email: driver.email,
      phone: driver.phone,
      isSuspended: response.isSuspended,
      isApproved: response.isApproved,
      activeBusesCount: driver.activeBusesCount,
      vehiclePlates: response.vehiclePlates.isEmpty
          ? driver.vehiclePlates
          : response.vehiclePlates,
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleIncidents = _incidents
        .where(
          (incident) =>
              _showResolvedIncidents ||
              (incident.status != _IncidentStatus.resolved &&
                  incident.status != _IncidentStatus.dismissed),
        )
        .toList();
    final handledIncidents = _incidents
        .where(
          (incident) =>
              incident.status == _IncidentStatus.resolved ||
              incident.status == _IncidentStatus.dismissed,
        )
        .length;
    final activeBusCount = _drivers.fold<int>(
      0,
      (total, driver) => total + driver.activeBusesCount,
    );

    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'ESPACE ADMINISTRATEUR',
            title: 'Supervision du réseau',
            subtitle:
                'Traitez les signalements et gérez les comptes chauffeurs.',
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: _isRemote ? AppColors.lightGreen : const Color(0xFFFFF5D7),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              children: [
                Icon(
                  _isRemote
                      ? Icons.cloud_done_outlined
                      : Icons.info_outline_rounded,
                  color: AppColors.darkGreen,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _isRemote
                        ? 'Connecté au serveur : les décisions sont enregistrées.'
                        : 'Mode démonstration : les données et décisions sont fictives.',
                    style: const TextStyle(
                      color: AppColors.darkGreen,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
          ] else if (_loadError != null) ...[
            const SizedBox(height: 16),
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _loadError!,
                    style: const TextStyle(color: AppColors.red),
                  ),
                  TextButton(
                    onPressed: _loadAdminData,
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricCard(
                label: _isRemote
                    ? 'Bus actifs assignés'
                    : 'Bus du réseau (démo)',
                value: _isRemote ? '$activeBusCount' : '8',
                icon: Icons.directions_bus_rounded,
              ),
              _MetricCard(
                label: 'À traiter',
                value: '$_openIncidentCount',
                icon: Icons.flag_outlined,
              ),
              _MetricCard(
                label: 'Chauffeurs suspendus',
                value: '${_suspendedDrivers.length}',
                icon: Icons.person_off_outlined,
              ),
              _MetricCard(
                label: 'Signalements clôturés',
                value: '$handledIncidents',
                icon: Icons.task_alt_rounded,
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(child: _SectionTitle('Signalements chauffeurs')),
              TextButton(
                onPressed: () => setState(
                  () => _showResolvedIncidents = !_showResolvedIncidents,
                ),
                child: Text(_showResolvedIncidents ? 'À traiter' : 'Tout voir'),
              ),
            ],
          ),
          if (visibleIncidents.isEmpty)
            const _Card(
              child: Text(
                'Aucun signalement à afficher.',
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            ...visibleIncidents.map(
              (incident) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _IncidentCard(
                  incident: incident,
                  isDriverSuspended: _suspendedDrivers.contains(
                    incident.driverId?.toString() ?? incident.driver,
                  ),
                  isRemote: _isRemote,
                  onReview: () => _reviewIncident(incident),
                  onSuspend: () => _suspendDriver(incident),
                ),
              ),
            ),
          if (_isRemote) ...[
            const SizedBox(height: 14),
            const _SectionTitle('Gestion des chauffeurs'),
            const SizedBox(height: 8),
            if (_drivers.isEmpty)
              const _Card(
                child: Text(
                  'Aucun chauffeur enregistré.',
                  style: TextStyle(color: AppColors.muted),
                ),
              )
            else
              ..._drivers.map(
                (driver) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DriverAdminCard(
                    driver: driver,
                    onApprove: () => _approveDriver(driver),
                    onToggleSuspension: () => _toggleDriverSuspension(driver),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          const _SectionTitle('Responsabilités admin'),
          const _Card(
            child: Column(
              children: [
                _AdminResponsibility(
                  icon: Icons.fact_check_outlined,
                  title: 'Examiner les signalements',
                  description: 'Écouter les parties avant toute décision.',
                ),
                Divider(color: AppColors.line),
                _AdminResponsibility(
                  icon: Icons.directions_bus_outlined,
                  title: 'Superviser les véhicules',
                  description: 'Vérifier les lignes et l’état de la flotte.',
                ),
                Divider(color: AppColors.line),
                _AdminResponsibility(
                  icon: Icons.history_rounded,
                  title: 'Garder une trace',
                  description: 'Chaque décision doit être justifiée et suivie.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IncidentCard extends StatelessWidget {
  const _IncidentCard({
    required this.incident,
    required this.isDriverSuspended,
    required this.isRemote,
    required this.onReview,
    required this.onSuspend,
  });

  final _DemoIncident incident;
  final bool isDriverSuspended;
  final bool isRemote;
  final VoidCallback onReview;
  final VoidCallback onSuspend;

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor) = switch (incident.status) {
      _IncidentStatus.open => ('À EXAMINER', AppColors.red),
      _IncidentStatus.inProgress => ('EN COURS', AppColors.gold),
      _IncidentStatus.resolved => ('TRAITÉ', AppColors.green),
      _IncidentStatus.dismissed => ('CLASSÉ', AppColors.muted),
    };

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  incident.category,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              _StatusPill(label: statusLabel, color: statusColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${incident.driver} • ${incident.bus}',
            style: const TextStyle(color: AppColors.ink, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            '${incident.line} • ${incident.reportedAt}',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
          if (incident.priority) ...[
            const SizedBox(height: 10),
            const _StatusPill(label: 'PRIORITÉ HAUTE', color: AppColors.red),
          ],
          if (isDriverSuspended) ...[
            const SizedBox(height: 10),
            const _StatusPill(
              label: 'CHAUFFEUR SUSPENDU',
              color: AppColors.red,
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: onReview,
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: const Text('Examiner'),
              ),
              if (!isDriverSuspended)
                TextButton.icon(
                  onPressed: onSuspend,
                  icon: const Icon(Icons.person_off_outlined, size: 17),
                  label: const Text('Suspendre'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.red),
                ),
            ],
          ),
          if (isDriverSuspended && !isRemote)
            const Padding(
              padding: EdgeInsets.only(top: 5),
              child: Text(
                'Suspension simulée en mode démo.',
                style: TextStyle(color: AppColors.muted, fontSize: 10),
              ),
            ),
        ],
      ),
    );
  }
}

class _DriverAdminCard extends StatelessWidget {
  const _DriverAdminCard({
    required this.driver,
    required this.onApprove,
    required this.onToggleSuspension,
  });

  final TransitDriver driver;
  final VoidCallback onApprove;
  final VoidCallback onToggleSuspension;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: driver.isSuspended
                ? const Color(0xFFFFE9E9)
                : AppColors.lightGreen,
            child: Icon(
              driver.isSuspended
                  ? Icons.person_off_outlined
                  : Icons.person_outline_rounded,
              color: driver.isSuspended ? AppColors.red : AppColors.green,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  driver.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  driver.vehiclePlates.isEmpty
                      ? driver.email
                      : '${driver.vehiclePlates.join(', ')} • ${driver.email}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                if (!driver.isApproved)
                  const Text(
                    'Inscription en attente de validation',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  Text(
                    '${driver.activeBusesCount} bus actif(s)',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                if (driver.isSuspended)
                  const Text(
                    'Compte suspendu',
                    style: TextStyle(
                      color: AppColors.red,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: driver.isApproved ? onToggleSuspension : onApprove,
            child: Text(
              driver.isApproved
                  ? driver.isSuspended
                        ? 'Réactiver'
                        : 'Suspendre'
                  : 'Approuver',
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminResponsibility extends StatelessWidget {
  const _AdminResponsibility({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Icon(icon, color: AppColors.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  description,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.green, size: 21),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 170,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: AppColors.green),
                const SizedBox(height: 11),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FleetPage extends StatelessWidget {
  const FleetPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'FLOTTE',
            title: 'Mes véhicules',
            subtitle: 'État de votre véhicule et ligne affectée.',
          ),
          const SizedBox(height: 20),
          const _Card(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppColors.lightGreen,
                child: Icon(
                  Icons.directions_bus_rounded,
                  color: AppColors.green,
                ),
              ),
              title: Text(
                'Tokpa-Tokpa 3247',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text('Ligne L1'),
              trailing: _StatusPill(
                label: 'EN SERVICE',
                color: AppColors.green,
              ),
            ),
          ),
          const SizedBox(height: 14),
          const _Card(
            child: Row(
              children: [
                Expanded(
                  child: _DetailPair(label: 'DÉPART', value: 'UAC'),
                ),
                Expanded(
                  child: _DetailPair(label: 'DESTINATION', value: 'Dantokpa'),
                ),
                Expanded(
                  child: _DetailPair(
                    label: 'PROCHAIN ARRÊT',
                    value: 'Étoile Rouge',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ActivityPage extends StatelessWidget {
  const ActivityPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _PageBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PageHeading(
            eyebrow: 'ACTIVITÉ',
            title: 'Activité de la tournée',
            subtitle: 'Suivez l’activité récente de votre espace.',
          ),
          const SizedBox(height: 20),
          const _Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppColors.lightGreen,
                    child: Icon(Icons.check_rounded, color: AppColors.green),
                  ),
                  title: Text(
                    'Tournée L1 prête',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('UAC → Dantokpa • 14:30'),
                  trailing: Text(
                    '400 F',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Divider(color: AppColors.line),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: Color(0xFFFFF5D7),
                    child: Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.darkGreen,
                    ),
                  ),
                  title: Text(
                    'Comptage des passagers indisponible',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Aucun nombre de passagers en temps réel ne peut être confirmé.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
