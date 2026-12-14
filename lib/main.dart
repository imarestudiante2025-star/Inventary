import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventary/core/providers/core_providers.dart';
import 'package:inventary/core/providers/sync_provider.dart';
import 'package:inventary/core/services/google_api_service.dart';
import 'package:inventary/core/utils/currency.dart';
import 'package:inventary/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:inventary/features/sales/presentation/screens/pos_screen.dart';
import 'package:inventary/features/settings/presentation/screens/settings_screen.dart';
import 'package:inventary/features/reports/presentation/screens/reports_screen.dart';
import 'package:inventary/features/reports/presentation/screens/movements_screen.dart';
import 'package:inventary/features/sales/presentation/screens/sales_history_screen.dart';
import 'package:inventary/features/sales/presentation/screens/pending_payments_screen.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:inventary/core/widgets/custom_snackbar.dart';

// ═══════════════════════════════════════════════════════════
//  MARCA  (cambia estos textos y colores a tu gusto)
// ═══════════════════════════════════════════════════════════
const kAppName = 'MI TIENDA';
const kTagline = 'Cada boliviano, bajo control.';

const kBrand = Color(0xFF0B7A5E); // esmeralda
const kBrandDark = Color(0xFF05382F); // esmeralda profundo
const kGold = Color(0xFFFFB400); // dorado (acento)
const kSurface = Color(0xFFF4F8F6);

// Tricolor de Bolivia (detalle de identidad)
const _kBoRed = Color(0xFFD52B1E);
const _kBoYellow = Color(0xFFF9E300);
const _kBoGreen = Color(0xFF007934);

const _kBrandGradient = LinearGradient(
  colors: [kBrandDark, kBrand],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

// ═══════════════════════════════════════════════════════════
//  ARRANQUE
// ═══════════════════════════════════════════════════════════
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Solo en desarrollo: acepta certificados no válidos.
  // En la versión final NO debe estar activo (es un riesgo de seguridad).
  if (kDebugMode) HttpOverrides.global = MyHttpOverrides();

  try {
    await Hive.initFlutter();
    // Pre-apertura de cajas para evitar bloqueos de I/O en runtime
    await Future.wait([
      Hive.openBox('inventory_box'),
      Hive.openBox('sales_cache'),
      Hive.openBox('movements_cache'),
      Hive.openBox('sales_queue'),
      Hive.openBox('movements_queue'),
      Hive.openBox('inventory_queue'),
    ]);
    debugPrint('[Hive] Inicialización completa.');
  } catch (e) {
    debugPrint('[Hive] Error crítico: $e');
  }

  // Tasa del dólar paralelo (12,32 por defecto, editable y guardada)
  await ExchangeRate.load();

  final googleApi = GoogleApiService();
  final container = ProviderContainer(
    overrides: [googleApiServiceProvider.overrideWithValue(googleApi)],
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: AppBootstrapper(googleApi: googleApi),
    ),
  );
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kBrand,
    primary: kBrand,
    secondary: kGold,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kSurface,
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: kBrand.withValues(alpha: .08)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kGold,
      foregroundColor: kBrandDark,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kBrand.withValues(alpha: .14),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
  );
}

class AppBootstrapper extends ConsumerStatefulWidget {
  final GoogleApiService googleApi;
  const AppBootstrapper({super.key, required this.googleApi});

  @override
  ConsumerState<AppBootstrapper> createState() => _AppBootstrapperState();
}

class _AppBootstrapperState extends ConsumerState<AppBootstrapper> {
  bool _isInitialized = false;
  bool _offline = false;
  String? _initError;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    final sw = Stopwatch()..start();
    try {
      // 15 segundos para conexiones lentas
      await widget.googleApi.init().timeout(const Duration(seconds: 15));
      debugPrint('[Bootstrapper] Google API listo.');
    } catch (e) {
      _offline = true;
      _initError = '$e';
      debugPrint('[Bootstrapper] Modo Offline por timeout/error: $e');
    } finally {
      // Iniciar sincronización en segundo plano
      ref.read(syncServiceProvider).start();

      // La pantalla de marca se ve al menos 1.8 s
      final left = const Duration(milliseconds: 1800) - sw.elapsed;
      if (left > Duration.zero) await Future.delayed(left);

      if (mounted) setState(() => _isInitialized = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _SplashScreen(),
      );
    }
    return PosApp(offline: _offline, error: _initError);
  }
}

// ═══════════════════════════════════════════════════════════
//  SPLASH DE MARCA
// ═══════════════════════════════════════════════════════════
class _SplashScreen extends StatefulWidget {
  const _SplashScreen();

  @override
  State<_SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<_SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _messages = [
    'Contando tu inventario…',
    'Afinando el dólar paralelo…',
    'Abriendo la caja…',
    'Todo listo para vender…',
  ];

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  Timer? _timer;
  int _msg = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (mounted) setState(() => _msg = (_msg + 1) % _messages.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: _kBrandGradient),
        child: Stack(
          children: [
            // Círculos decorativos de fondo
            Positioned(
              top: -90,
              right: -70,
              child: _GlowCircle(size: 260, color: kGold.withValues(alpha: .10)),
            ),
            Positioned(
              bottom: 120,
              left: -100,
              child: _GlowCircle(
                  size: 280, color: Colors.white.withValues(alpha: .05)),
            ),
            SafeArea(
              child: Column(
                children: [
                  const Spacer(flex: 3),
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, __) {
                      final t = Curves.easeInOut.transform(_pulse.value);
                      return Transform.scale(
                        scale: 1 + .06 * t,
                        child: Container(
                          width: 116,
                          height: 116,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(34),
                            border: Border.all(color: kGold, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: kGold.withValues(alpha: .35 + .25 * t),
                                blurRadius: 24 + 28 * t,
                                spreadRadius: 2 + 6 * t,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            size: 62,
                            color: kBrand,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 34),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOut,
                    builder: (_, v, child) => Opacity(
                      opacity: v,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - v)),
                        child: child,
                      ),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          kAppName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 6,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: kGold.withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(20),
                            border:
                                Border.all(color: kGold.withValues(alpha: .6)),
                          ),
                          child: const Text(
                            'Bs  ·  $kTagline',
                            style: TextStyle(
                              color: kGold,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(flex: 3),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: Text(
                      _messages[_msg],
                      key: ValueKey(_msg),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 140,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: const LinearProgressIndicator(
                        minHeight: 4,
                        color: kGold,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),
                  const _TricolorBar(height: 5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlowCircle extends StatelessWidget {
  final double size;
  final Color color;
  const _GlowCircle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _TricolorBar extends StatelessWidget {
  final double height;
  const _TricolorBar({required this.height});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: const Row(
        children: [
          Expanded(child: ColoredBox(color: _kBoRed, child: SizedBox.expand())),
          Expanded(
              child: ColoredBox(color: _kBoYellow, child: SizedBox.expand())),
          Expanded(
              child: ColoredBox(color: _kBoGreen, child: SizedBox.expand())),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  APP
// ═══════════════════════════════════════════════════════════
class PosApp extends StatelessWidget {
  final bool offline;
  final String? error;
  const PosApp({super.key, this.offline = false, this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      theme: buildAppTheme(),
      debugShowCheckedModeBanner: false,
      home: MainScreen(offline: offline, error: error),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String title;
  const _NavItem(this.icon, this.label, this.title);
}

class MainScreen extends StatefulWidget {
  final bool offline;
  final String? error;
  const MainScreen({super.key, this.offline = false, this.error});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedIndex = 1;

  final List<Widget> _pages = const [
    InventoryScreen(),
    PosScreen(),
    ReportsScreen(),
    SalesHistoryScreen(),
    PendingPaymentsScreen(),
    MovementsScreen(),
    SettingsScreen(),
  ];

  // Mismo orden que _pages
  static const _items = [
    _NavItem(Icons.inventory_2_rounded, 'Inventario', 'Inventario'),
    _NavItem(Icons.point_of_sale_rounded, 'Venta (POS)', 'Punto de venta'),
    _NavItem(Icons.analytics_rounded, 'Cierre de caja', 'Cierre de caja'),
    _NavItem(Icons.receipt_long_rounded, 'Historial de ventas', 'Historial'),
    _NavItem(Icons.account_balance_wallet_rounded, 'Cuentas por cobrar',
        'Por cobrar'),
    _NavItem(Icons.swap_vert_rounded, 'Movimientos', 'Movimientos'),
    _NavItem(Icons.settings_rounded, 'Ajustes', 'Ajustes'),
  ];

  void _go(int i) => setState(() => _selectedIndex = i);

  @override
  Widget build(BuildContext context) {
    // Las 3 primeras pantallas están en la barra inferior; el resto en "Más"
    final navIndex = _selectedIndex <= 2 ? _selectedIndex : 3;

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        toolbarHeight: 64,
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: _kBrandGradient),
          child: const Align(
            alignment: Alignment.bottomCenter,
            child: _TricolorBar(height: 3),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              kAppName,
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 3,
                fontWeight: FontWeight.w800,
                color: kGold,
              ),
            ),
            Text(
              _items[_selectedIndex].title,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        actions: [
          const _SyncPill(),
          IconButton(
            icon: const Icon(Icons.menu_rounded, size: 28),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (widget.offline) _OfflineBanner(error: widget.error),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              switchInCurve: Curves.easeOut,
              child: KeyedSubtree(
                key: ValueKey(_selectedIndex),
                child: _pages[_selectedIndex],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: kBrand.withValues(alpha: .15),
              blurRadius: 18,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: navIndex,
          onDestinationSelected: (i) {
            if (i == 3) {
              _scaffoldKey.currentState?.openEndDrawer();
            } else {
              _go(i);
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded, color: kBrand),
              label: 'Inventario',
            ),
            NavigationDestination(
              icon: Icon(Icons.point_of_sale_outlined),
              selectedIcon: Icon(Icons.point_of_sale_rounded, color: kBrand),
              label: 'Vender',
            ),
            NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              selectedIcon: Icon(Icons.analytics_rounded, color: kBrand),
              label: 'Caja',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_rounded),
              selectedIcon: Icon(Icons.grid_view_rounded, color: kBrand),
              label: 'Más',
            ),
          ],
        ),
      ),
      endDrawer: _buildDrawer(),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      backgroundColor: kSurface,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: _kBrandGradient),
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: kGold, width: 2),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            size: 30,
                            color: kBrand,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          kAppName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          kTagline,
                          style: TextStyle(
                            color: kGold,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const _TricolorBar(height: 4),
                ],
              ),
            ),
          ),
          // Tarjeta de tasa (se actualiza sola)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: ValueListenableBuilder<double>(
              valueListenable: ExchangeRate.notifier,
              builder: (_, rate, __) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFC107), Color(0xFFE0A100)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: kGold.withValues(alpha: .4),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.currency_exchange_rounded,
                        color: kBrandDark),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Dólar paralelo',
                            style: TextStyle(
                              color: kBrandDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                            ),
                          ),
                          Text(
                            '1 USD = ${formatBs(rate)}',
                            style: const TextStyle(
                              color: kBrandDark,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
              itemCount: _items.length,
              itemBuilder: (context, i) {
                final item = _items[i];
                final selected = _selectedIndex == i;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    selected: selected,
                    selectedTileColor: kBrand.withValues(alpha: .12),
                    selectedColor: kBrand,
                    leading: Icon(item.icon),
                    title: Text(
                      item.label,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                    trailing: selected
                        ? Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: kGold,
                              shape: BoxShape.circle,
                            ),
                          )
                        : null,
                    onTap: () {
                      _go(i);
                      Navigator.pop(context);
                    },
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Text(
              'Hecho en Bolivia 🇧🇴',
              style: TextStyle(
                fontSize: 12,
                color: Colors.black.withValues(alpha: .45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  INDICADOR DE SINCRONIZACIÓN
// ═══════════════════════════════════════════════════════════
class _SyncPill extends ConsumerWidget {
  const _SyncPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // MANTIENE EL AUTO-SYNC DESPIERTO SIEMPRE
    ref.watch(syncServiceProvider).start();

    final syncCount = ref.watch(pendingSyncCountProvider);

    Widget pill({
      required IconData icon,
      required String text,
      required Color color,
      VoidCallback? onTap,
    }) {
      return Material(
        color: Colors.white.withValues(alpha: .16),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: .55), width: 1),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 5),
                Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return syncCount.when(
      data: (count) => count > 0
          ? pill(
              icon: Icons.cloud_off_rounded,
              text: '$count pendiente${count == 1 ? '' : 's'}',
              color: kGold,
              onTap: () async {
                try {
                  CustomSnackBar.success(
                    context,
                    'Intentando sincronizar con Google...',
                  );
                  await ref.read(syncServiceProvider).forceSync();
                } catch (e) {
                  if (context.mounted) {
                    CustomSnackBar.error(context, 'ERROR: $e');
                  }
                }
              },
            )
          : pill(
              icon: Icons.cloud_done_rounded,
              text: 'Al día',
              color: const Color(0xFF7CF5B5),
            ),
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 14),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      ),
      error: (_, __) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Icon(Icons.error_outline_rounded, color: Colors.white),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  final String? error;
  const _OfflineBanner({this.error});

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF8A5A00);
    return Container(
      width: double.infinity,
      color: const Color(0xFFFFF3D6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.wifi_off_rounded, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sin conexión con Google: tus ventas se guardan y se sincronizan después.',
                  style: TextStyle(fontSize: 12, color: color),
                ),
                if (error != null && error!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Motivo: $error',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}