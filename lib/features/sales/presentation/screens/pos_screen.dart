import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Importaciones Absolutas
import 'package:inventary/core/utils/currency.dart';
import 'package:inventary/core/widgets/shimmer_loading.dart';
import 'package:inventary/core/widgets/empty_state.dart';
import 'package:inventary/core/widgets/custom_snackbar.dart';
import 'package:inventary/features/sales/presentation/providers/payment_provider.dart';
import 'package:inventary/features/sales/domain/entities/payment.dart';
import 'package:inventary/features/sales/domain/sale.dart';
import 'package:inventary/features/sales/presentation/providers/cart_provider.dart';
import 'package:inventary/features/sales/presentation/providers/sales_providers.dart';
import 'package:inventary/features/settings/presentation/providers/settings_provider.dart';

final printInvoiceProvider = StateProvider<bool>((ref) => false);

// ── Paleta de marca ──────────────────────────────────────────────────────
const Color _emerald = Color(0xFF00695C);
const Color _emeraldDark = Color(0xFF003D33);
const Color _emeraldLight = Color(0xFF26A69A);
const Color _gold = Color(0xFFFFC107);
const Color _goldDark = Color(0xFFE0A100);
const Color _bg = Color(0xFFF3F7F5);

/// Etiquetas de pago para Bolivia (solo visual).
String _payLabel(String method) {
  if (method == PaymentMethods.efectivoUsd) return 'Efectivo USD';
  if (method == PaymentMethods.efectivoVes) return 'Efectivo Bs';
  if (method == PaymentMethods.pagoMovil) return 'QR';
  if (method == PaymentMethods.puntoDeVenta) return 'Tarjeta';
  if (method == PaymentMethods.pendiente) return 'Pendiente';
  return PaymentMethods.label(method);
}

class PosScreen extends ConsumerWidget {
  const PosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<double>(
      valueListenable: ExchangeRate.notifier,
      builder: (context, rate, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final bool isWide = constraints.maxWidth >= 900;

            return Scaffold(
              backgroundColor: _bg,
              body: isWide
                  ? Row(
                      children: [
                        Expanded(
                          flex: 7,
                          child: _buildProductSection(context, ref, rate),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 3,
                          child: _buildCartPanel(context, ref, rate),
                        ),
                      ],
                    )
                  : _buildProductSection(context, ref, rate),
              floatingActionButton:
                  isWide ? null : _buildMobileCartFAB(context, ref),
            );
          },
        );
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  // SECCIÓN DE PRODUCTOS
  // ══════════════════════════════════════════════════════════════════════
  Widget _buildProductSection(
    BuildContext context,
    WidgetRef ref,
    double rate,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: _emerald.withOpacity(0.18),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: SearchBar(
              onChanged: (value) =>
                  ref.read(searchQueryProvider.notifier).state = value,
              hintText: 'Buscar productos...',
              leading: const Icon(Icons.search, color: _emerald),
              trailing: [
                if (ref.watch(searchQueryProvider).isNotEmpty)
                  IconButton(
                    onPressed: () =>
                        ref.read(searchQueryProvider.notifier).state = '',
                    icon: const Icon(Icons.clear, color: Colors.grey),
                  ),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.qr_code_scanner, color: _emerald),
                ),
              ],
              backgroundColor: WidgetStateProperty.all(Colors.white),
              elevation: WidgetStateProperty.all(0),
              padding: WidgetStateProperty.all(
                const EdgeInsets.symmetric(horizontal: 16),
              ),
              shape: WidgetStateProperty.all(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ),
        // Chip de tasa (editable)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _showEditRateDialog(context),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_gold, _goldDark],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: _gold.withOpacity(0.4),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.currency_exchange,
                        size: 15, color: _emeraldDark),
                    const SizedBox(width: 6),
                    Text(
                      'Dólar paralelo: 1 USD = ${formatBs(rate)}',
                      style: const TextStyle(
                        color: _emeraldDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit, size: 13, color: _emeraldDark),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ref.watch(filteredInventoryProvider).when(
                data: (products) {
                  if (products.isEmpty) {
                    return EmptyState(
                      icon: Icons.search_off,
                      title: 'No se encontraron productos',
                      message:
                          'Prueba buscando con otro nombre o código de barras.',
                      onAction: () =>
                          ref.read(searchQueryProvider.notifier).state = '',
                      actionLabel: 'Ver todos',
                    );
                  }
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      childAspectRatio: 0.72,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                    ),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final product = products[index];
                      return _ProductCard(
                        product: product,
                        rate: rate,
                        onAdd: () {
                          if ((product.stockQuantity as num) <= 0) {
                            CustomSnackBar.warning(
                              context,
                              'Sin stock disponible.',
                            );
                            return;
                          }
                          ref.read(cartProvider.notifier).addProduct(product);
                        },
                      );
                    },
                  );
                },
                loading: () => const ShimmerGrid(),
                error: (err, stack) => Center(child: Text('Error: $err')),
              ),
        ),
      ],
    );
  }

  void _showEditRateDialog(BuildContext context) {
    final controller = TextEditingController(
      text: ExchangeRate.value.toStringAsFixed(2).replaceAll('.', ','),
    );
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Dólar paralelo'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Bs por 1 USD',
            prefixText: 'Bs ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _emerald,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final v = double.tryParse(controller.text.replaceAll(',', '.'));
              if (v != null && v > 0) {
                ExchangeRate.set(v);
                Navigator.pop(dialogCtx);
              } else {
                CustomSnackBar.warning(dialogCtx, 'Ingresa una tasa válida.');
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  // PANEL DEL CARRITO
  // ══════════════════════════════════════════════════════════════════════
  Widget _buildCartPanel(BuildContext context, WidgetRef ref, double rate) {
    final cartItems = ref.watch(cartProvider);
    final generateInvoice = ref.watch(printInvoiceProvider);

    return Container(
      color: _bg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_emeraldDark, _emerald],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.shopping_bag_outlined, color: _gold),
                const SizedBox(width: 12),
                const Text(
                  'Mi carrito',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                if (cartItems.isNotEmpty)
                  IconButton(
                    onPressed: () => ref.read(cartProvider.notifier).clear(),
                    icon: const Icon(Icons.delete_sweep, color: _gold),
                    tooltip: 'Vaciar Carrito',
                  ),
              ],
            ),
          ),
          Expanded(
            child: cartItems.isEmpty
                ? const EmptyState(
                    icon: Icons.shopping_basket_outlined,
                    title: 'Carrito vacío',
                    message: 'Agrega productos para comenzar una venta.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: cartItems.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = cartItems[index];
                      final subUsd = (item.subtotalUSD as num).toDouble();
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: _emerald.withOpacity(0.10),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    item.productName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      formatBs(subUsd * rate),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: _emerald,
                                      ),
                                    ),
                                    Text(
                                      formatUsd(subUsd),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _RoundIconBtn(
                                  icon: Icons.remove,
                                  onTap: () => ref
                                      .read(cartProvider.notifier)
                                      .removeProduct(item.productId),
                                ),
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _emerald.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${item.quantity}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                _RoundIconBtn(
                                  icon: Icons.add,
                                  onTap: () =>
                                      _incrementQuantity(ref, item.productId),
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: () =>
                                      _showEditPriceDialog(context, ref, item),
                                  icon: const Icon(Icons.edit_note),
                                  color: Colors.blueGrey,
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                ),
                                IconButton(
                                  onPressed: () => ref
                                      .read(cartProvider.notifier)
                                      .removeProduct(
                                        item.productId,
                                        removeAll: true,
                                      ),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.redAccent,
                                  ),
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          _buildCheckoutSummary(context, ref, rate, generateInvoice),
        ],
      ),
    );
  }

  void _incrementQuantity(WidgetRef ref, String productId) {
    final inventory = ref.read(filteredInventoryProvider).asData?.value ?? [];
    final originalProduct = inventory.firstWhere((p) => p.id == productId);
    final cart = ref.read(cartProvider);
    final cartItem = cart.firstWhere((i) => i.productId == productId);

    if (cartItem.quantity < originalProduct.stockQuantity) {
      ref.read(cartProvider.notifier).addProduct(originalProduct);
    }
  }

  // ══════════════════════════════════════════════════════════════════════
  // RESUMEN Y COBRO
  // ══════════════════════════════════════════════════════════════════════
  Widget _buildCheckoutSummary(
    BuildContext context,
    WidgetRef ref,
    double rate,
    bool generateInvoice,
  ) {
    final totalUSD = ref.read(cartProvider.notifier).totalCartUSD;
    final totalBs = totalUSD * rate;
    final payments = ref.watch(paymentsProvider);
    final totalPaid = ref.watch(paymentsProvider.notifier).totalPaid;
    final isCartEmpty = totalUSD <= 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: _emerald.withOpacity(0.18),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Total con aura
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_emeraldDark, _emerald],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: _emerald.withOpacity(0.35),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TOTAL',
                    style: TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatBs(totalBs),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '${formatUsd(totalUSD)}  ·  Tasa ${rate.toStringAsFixed(2).replaceAll('.', ',')}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withOpacity(0.75),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (payments.isNotEmpty) ...[
              const Text(
                'Pagos registrados:',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ...payments.map(
                (p) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle,
                          size: 14, color: Colors.green[700]),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _payLabel(p.method),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text(
                        formatBs(p.amount * rate),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      IconButton(
                        onPressed: () => ref
                            .read(paymentsProvider.notifier)
                            .removePayment(p),
                        icon: const Icon(Icons.cancel,
                            size: 14, color: Colors.grey),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(),
            ],
            Row(
              children: [
                Checkbox(
                  value: generateInvoice,
                  onChanged: (v) =>
                      ref.read(printInvoiceProvider.notifier).state = v ?? true,
                  activeColor: _emerald,
                ),
                const Text(
                  'Generar recibo (PDF)',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
            if (payments.isNotEmpty) ...[
              TextButton.icon(
                onPressed: () =>
                    ref.read(paymentsProvider.notifier).clearPayments(),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reiniciar pagos'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: Colors.orange,
                ),
              ),
            ],
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.9,
              children: [
                _QuickPaymentButton(
                  label: 'EFECTIVO Bs',
                  icon: Icons.payments,
                  color: _emerald,
                  onPressed: isCartEmpty
                      ? null
                      : () => _processDirectPayment(
                            context, ref, PaymentMethods.efectivoVes),
                ),
                _QuickPaymentButton(
                  label: 'EFECTIVO USD',
                  icon: Icons.attach_money,
                  color: Colors.green.shade700,
                  onPressed: isCartEmpty
                      ? null
                      : () => _processDirectPayment(
                            context, ref, PaymentMethods.efectivoUsd),
                ),
                _QuickPaymentButton(
                  label: 'QR',
                  icon: Icons.qr_code_2,
                  color: Colors.indigo,
                  onPressed: isCartEmpty
                      ? null
                      : () => _processDirectPayment(
                            context, ref, PaymentMethods.pagoMovil),
                ),
                _QuickPaymentButton(
                  label: 'TARJETA',
                  icon: Icons.credit_card,
                  color: Colors.blue.shade700,
                  onPressed: isCartEmpty
                      ? null
                      : () => _processDirectPayment(
                            context, ref, PaymentMethods.puntoDeVenta),
                ),
                _QuickPaymentButton(
                  label: 'PENDIENTE',
                  icon: Icons.person_add_alt,
                  color: Colors.orange.shade800,
                  onPressed: isCartEmpty
                      ? null
                      : () => _showQuickDebtorDialog(context, ref),
                ),
                _QuickPaymentButton(
                  label: 'MIXTO',
                  icon: Icons.call_split,
                  color: Colors.blueGrey,
                  onPressed: isCartEmpty
                      ? null
                      : () => _showAddPaymentDialog(context, ref),
                ),
              ],
            ),
            if (payments.isNotEmpty && totalPaid == totalUSD) ...[
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _processCheckout(context, ref),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _emerald,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'CONFIRMAR VENTA',
                  style: TextStyle(
                      fontWeight: FontWeight.w900, letterSpacing: 1),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _processDirectPayment(
    BuildContext context,
    WidgetRef ref,
    String method,
  ) async {
    final totalUSD = ref.read(cartProvider.notifier).totalCartUSD;
    ref.read(paymentsProvider.notifier).clearPayments();
    ref
        .read(paymentsProvider.notifier)
        .addPayment(Payment(method: method, amount: totalUSD));
    await _processCheckout(context, ref);
  }

  void _showQuickDebtorDialog(BuildContext screenContext, WidgetRef ref) {
    String debtorName = '';
    showDialog(
      context: screenContext,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Nombre del cliente'),
        content: TextField(
          onChanged: (v) => debtorName = v,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Cliente',
            hintText: 'Ej. Juan Pérez',
            prefixIcon: Icon(Icons.person),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _emerald,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (debtorName.trim().isNotEmpty) {
                final totalUSD = ref.read(cartProvider.notifier).totalCartUSD;
                ref.read(debtorNameProvider.notifier).state = debtorName;
                ref.read(paymentsProvider.notifier).clearPayments();
                ref.read(paymentsProvider.notifier).addPayment(
                      Payment(
                        method: PaymentMethods.pendiente,
                        amount: totalUSD,
                      ),
                    );
                Navigator.pop(dialogCtx);
                _processCheckout(screenContext, ref);
              } else {
                CustomSnackBar.warning(
                  dialogCtx,
                  'El nombre es obligatorio para dejar pendiente.',
                );
              }
            },
            child: const Text('Registrar deuda'),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════
  // CARRITO FLOTANTE (MÓVIL)
  // ══════════════════════════════════════════════════════════════════════
  Widget _buildMobileCartFAB(BuildContext context, WidgetRef ref) {
    final cartItems = ref.watch(cartProvider);
    final totalItems = cartItems.fold(0, (sum, item) => sum + item.quantity);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_emerald, _emeraldDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: _gold, width: 1.6),
        boxShadow: [
          BoxShadow(
            color: _gold.withOpacity(0.45),
            blurRadius: 22,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: () => _showMobileCart(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  backgroundColor: _gold,
                  textColor: _emeraldDark,
                  label: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    transitionBuilder: (c, a) =>
                        ScaleTransition(scale: a, child: c),
                    child: Text(
                      '$totalItems',
                      key: ValueKey(totalItems),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                  child: const Icon(Icons.shopping_cart, color: Colors.white),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Carrito',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showMobileCart(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (builderCtx, scrollController) => ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            color: _bg,
            child: Consumer(
              builder: (context, modalRef, child) {
                return ValueListenableBuilder<double>(
                  valueListenable: ExchangeRate.notifier,
                  builder: (_, rate, __) =>
                      _buildCartPanel(builderCtx, modalRef, rate),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _processCheckout(BuildContext context, WidgetRef ref) async {
    final generateInvoice = ref.read(printInvoiceProvider);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await ref
          .read(checkoutProvider.notifier)
          .processCheckout(printInvoice: generateInvoice);
      if (context.mounted) {
        Navigator.pop(context);
        CustomSnackBar.success(context, 'Venta completada exitosamente.');
        if (!kIsWeb && Navigator.canPop(context)) Navigator.pop(context);
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context);
        CustomSnackBar.error(context, 'Error al procesar: $e');
      }
    }
  }

  void _showAddPaymentDialog(BuildContext screenContext, WidgetRef ref) {
    showDialog(
      context: screenContext,
      barrierDismissible: false,
      builder: (dialogCtx) => const _MixedPaymentDialog(),
    ).then((confirmed) {
      if (confirmed == true) {
        _processCheckout(screenContext, ref);
      }
    });
  }

  void _showEditPriceDialog(BuildContext context, WidgetRef ref, dynamic item) {
    final controller = TextEditingController(
      text: item.unitPriceUSD.toString(),
    );
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Editar precio: ${item.productName}'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Precio USD',
            prefixText: '\$ ',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _emerald,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final price = double.tryParse(
                controller.text.replaceAll(',', '.'),
              );
              if (price != null && price >= 0) {
                ref
                    .read(cartProvider.notifier)
                    .editProductPrice(item.productId, price);
              }
              Navigator.pop(dialogCtx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
// TARJETA DE PRODUCTO CON ANIMACIÓN
// ══════════════════════════════════════════════════════════════════════════
class _ProductCard extends StatefulWidget {
  final dynamic product;
  final double rate;
  final VoidCallback onAdd;

  const _ProductCard({
    required this.product,
    required this.rate,
    required this.onAdd,
  });

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _pressed = false;

  void _tap() {
    widget.onAdd();
    setState(() => _pressed = true);
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _pressed = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final int stock = (p.stockQuantity as num).toInt();
    final double usd = (p.salePriceUSD as num).toDouble();

    Color stockColor;
    String stockText;
    if (stock <= 0) {
      stockColor = Colors.red;
      stockText = 'Agotado';
    } else if (stock <= 5) {
      stockColor = Colors.orange.shade800;
      stockText = 'Quedan $stock';
    } else {
      stockColor = _emerald;
      stockText = 'Stock: $stock';
    }

    return AnimatedScale(
      scale: _pressed ? 0.94 : 1.0,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: _emerald.withOpacity(0.22),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Material(
            color: Colors.white,
            child: InkWell(
              onTap: _tap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [_emeraldDark, _emerald, _emeraldLight],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -18,
                            top: -18,
                            child: Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _gold.withOpacity(0.18),
                              ),
                            ),
                          ),
                          const Center(
                            child: Icon(
                              Icons.inventory_2_rounded,
                              size: 46,
                              color: Colors.white,
                            ),
                          ),
                          Positioned(
                            left: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                stockText,
                                style: TextStyle(
                                  color: stockColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  formatBs(usd * widget.rate),
                                  style: const TextStyle(
                                    color: _emerald,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                              Text(
                                formatUsd(usd),
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [_gold, _goldDark],
                            ),
                          ),
                          child: const Icon(Icons.add,
                              size: 20, color: _emeraldDark),
                        ),
                      ],
                    ),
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

class _RoundIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIconBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: _emerald, width: 1.5),
        ),
        child: Icon(icon, size: 18, color: _emerald),
      ),
    );
  }
}

class _QuickPaymentButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  const _QuickPaymentButton({
    required this.label,
    required this.icon,
    required this.color,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: color.withOpacity(disabled ? 0.04 : 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: color.withOpacity(disabled ? 0.2 : 0.6),
            width: 1.4,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
// MODAL DE PAGOS MIXTOS
// ══════════════════════════════════════════════════════════════════════════
class _MixedPaymentDialog extends ConsumerStatefulWidget {
  const _MixedPaymentDialog();

  @override
  ConsumerState<_MixedPaymentDialog> createState() =>
      _MixedPaymentDialogState();
}

class _MixedPaymentDialogState extends ConsumerState<_MixedPaymentDialog> {
  final Map<String, TextEditingController> _controllers = {};
  String? _debtorName;

  @override
  void initState() {
    super.initState();
    final methods = [
      PaymentMethods.efectivoVes,
      PaymentMethods.efectivoUsd,
      PaymentMethods.pagoMovil,
      PaymentMethods.puntoDeVenta,
      PaymentMethods.pendiente,
    ];
    for (var m in methods) {
      _controllers[m] = TextEditingController();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final existing = ref.read(paymentsProvider);
      final rate = ExchangeRate.value;
      for (var p in existing) {
        if (_controllers.containsKey(p.method)) {
          bool isBs = _isBolivianosMethod(p.method);
          final val = isBs ? p.amount * rate : p.amount;
          _controllers[p.method]!.text = val.toStringAsFixed(2);
        }
      }
      if (existing.any((p) => p.method == PaymentMethods.pendiente)) {
        _debtorName = ref.read(debtorNameProvider);
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    for (var c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _isBolivianosMethod(String method) {
    return [
      PaymentMethods.efectivoVes,
      PaymentMethods.pagoMovil,
      PaymentMethods.puntoDeVenta,
    ].contains(method);
  }

  double _calculateInputUSD(double exchangeRate) {
    double total = 0.0;
    _controllers.forEach((method, controller) {
      final val = double.tryParse(controller.text.replaceAll(',', '.')) ?? 0;
      if (val > 0) {
        total += _isBolivianosMethod(method) ? val / exchangeRate : val;
      }
    });
    return total;
  }

  IconData _icon(String method) {
    if (method == PaymentMethods.efectivoUsd) return Icons.attach_money;
    if (method == PaymentMethods.efectivoVes) return Icons.payments;
    if (method == PaymentMethods.pagoMovil) return Icons.qr_code_2;
    if (method == PaymentMethods.puntoDeVenta) return Icons.credit_card;
    return Icons.person_outline;
  }

  @override
  Widget build(BuildContext context) {
    final totalUSD = ref.read(cartProvider.notifier).totalCartUSD;
    final exchangeRate = ExchangeRate.value;

    final inputUSD = _calculateInputUSD(exchangeRate);
    final remainingUSD = totalUSD - inputUSD;
    final isCovered = remainingUSD <= 0.01;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Text(
        'Pago mixto',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isCovered
                      ? Colors.green.withOpacity(0.07)
                      : Colors.orange.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCovered
                        ? Colors.green.withOpacity(0.35)
                        : Colors.orange.withOpacity(0.35),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      isCovered ? 'Cobro completo' : 'Falta por pagar',
                      style: TextStyle(
                        color: isCovered ? Colors.green : Colors.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatBs(
                          (remainingUSD > 0 ? remainingUSD : 0) * exchangeRate),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: isCovered ? Colors.green : Colors.orange,
                      ),
                    ),
                    if (remainingUSD > 0)
                      Text(
                        formatUsd(remainingUSD),
                        style:
                            const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ..._controllers.entries.map((entry) {
                final method = entry.key;
                final isBs = _isBolivianosMethod(method);
                final controller = entry.value;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText:
                          '${_payLabel(method)} ${isBs ? '(Bs)' : '(\$)'}',
                      prefixIcon: Icon(_icon(method), color: _emerald),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      suffixIcon: remainingUSD > 0
                          ? IconButton(
                              icon: const Icon(Icons.flash_on, color: _gold),
                              tooltip: 'Autocompletar el resto',
                              onPressed: () {
                                final currentVal = double.tryParse(
                                        controller.text.replaceAll(',', '.')) ??
                                    0.0;
                                final missing = remainingUSD;
                                if (missing > 0.001) {
                                  final addition = isBs
                                      ? (missing * exchangeRate)
                                      : missing;
                                  controller.text = (currentVal + addition)
                                      .toStringAsFixed(2);
                                  setState(() {});
                                }
                              },
                            )
                          : null,
                    ),
                  ),
                );
              }),
              if ((double.tryParse(
                        _controllers[PaymentMethods.pendiente]!
                            .text
                            .replaceAll(',', '.'),
                      ) ??
                      0) >
                  0) ...[
                const Divider(),
                TextField(
                  onChanged: (v) => setState(() => _debtorName = v),
                  decoration: InputDecoration(
                    labelText: 'Nombre del cliente',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.person_outline),
                    errorText:
                        (_debtorName == null || _debtorName!.trim().isEmpty)
                            ? 'Requerido para dejar pendiente'
                            : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: !isCovered
              ? null
              : () {
                  final pendAmount = double.tryParse(
                        _controllers[PaymentMethods.pendiente]!
                            .text
                            .replaceAll(',', '.'),
                      ) ??
                      0;
                  if (pendAmount > 0 &&
                      (_debtorName == null || _debtorName!.trim().isEmpty)) {
                    CustomSnackBar.warning(
                      context,
                      'Ingresa el nombre del cliente porque hay un monto pendiente.',
                    );
                    return;
                  }

                  ref.read(paymentsProvider.notifier).clearPayments();
                  _controllers.forEach((method, controller) {
                    final val = double.tryParse(
                            controller.text.replaceAll(',', '.')) ??
                        0;
                    if (val > 0) {
                      final usdVal = _isBolivianosMethod(method)
                          ? val / exchangeRate
                          : val;
                      ref
                          .read(paymentsProvider.notifier)
                          .addPayment(Payment(method: method, amount: usdVal));
                    }
                  });

                  if (pendAmount > 0) {
                    ref.read(debtorNameProvider.notifier).state = _debtorName!;
                  }

                  Navigator.pop(context, true);
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: _emerald,
            foregroundColor: Colors.white,
          ),
          child: const Text('Confirmar venta'),
        ),
      ],
    );
  }
}