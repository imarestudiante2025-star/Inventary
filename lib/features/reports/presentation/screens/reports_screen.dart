import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventary/core/utils/currency.dart';
import 'package:inventary/core/widgets/shimmer_loading.dart';
import 'package:inventary/core/widgets/empty_state.dart';
import '../providers/reports_provider.dart';
import 'movements_screen.dart';

// ── Paleta de marca ──────────────────────────────────────────────────────
const Color _emerald = Color(0xFF0B7A5E);
const Color _emeraldDark = Color(0xFF05382F);
const Color _gold = Color(0xFFFFB400);
const Color _goldDark = Color(0xFFE0A100);

/// Clasifica el nombre interno del método de pago a su etiqueta boliviana.
class _Pay {
  final String label;
  final IconData icon;
  final Color color;
  const _Pay(this.label, this.icon, this.color);
}

_Pay _classify(String raw) {
  final k = raw.toLowerCase();
  if (k.contains('pend') || k.contains('fiado') || k.contains('deuda')) {
    return _Pay('Pendiente', Icons.schedule_rounded, Colors.orange.shade800);
  }
  if (k.contains('tarjeta') || k.contains('punto') || k.contains('card')) {
    return _Pay('Tarjeta', Icons.credit_card_rounded, Colors.blue.shade700);
  }
  if (k.contains('qr') ||
      k.contains('movil') ||
      k.contains('móvil') ||
      k.contains('transf') ||
      k.contains('simple')) {
    return _Pay('QR', Icons.qr_code_2_rounded, Colors.indigo);
  }
  if (k.contains('usd') ||
      k.contains('dolar') ||
      k.contains('dólar') ||
      k.contains('\$')) {
    return _Pay(
        'Efectivo USD', Icons.attach_money_rounded, Colors.green.shade700);
  }
  if (k.contains('bs') ||
      k.contains('ves') ||
      k.contains('bolivar') ||
      k.contains('efectivo')) {
    return const _Pay('Efectivo Bs', Icons.payments_rounded, _emerald);
  }
  return _Pay(raw, Icons.payment_rounded, Colors.blueGrey);
}

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportsState = ref.watch(reportsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F8F6),
      body: ValueListenableBuilder<double>(
        valueListenable: ExchangeRate.notifier,
        builder: (context, rate, _) {
          return reportsState.when(
            data: (metrics) {
              if (metrics.sales.isEmpty) {
                return EmptyState(
                  icon: Icons.analytics_outlined,
                  title: 'Sin ventas hoy',
                  message:
                      'Aún no se han registrado transacciones en el sistema hoy.',
                  onAction: () => ref.read(reportsProvider.notifier).refresh(),
                  actionLabel: 'Actualizar',
                );
              }

              final double totalUsd = (metrics.totalUSD as num).toDouble();
              final double totalBs = totalUsd * rate;

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Total principal en Bs ──
                    _HeroTotal(
                        totalBs: totalBs, totalUsd: totalUsd, rate: rate),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cards = [
                          _MetricCard(
                            title: 'Ventas realizadas',
                            value: metrics.sales.length.toString(),
                            icon: Icons.receipt_long_rounded,
                            color: Colors.blue.shade700,
                          ),
                          _MetricCard(
                            title: 'Ingresos en USD',
                            value: formatUsd(totalUsd),
                            icon: Icons.attach_money_rounded,
                            color: Colors.green.shade700,
                          ),
                        ];
                        if (constraints.maxWidth > 600) {
                          return Row(
                            children: [
                              Expanded(child: cards[0]),
                              const SizedBox(width: 16),
                              Expanded(child: cards[1]),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            cards[0],
                            const SizedBox(height: 14),
                            cards[1],
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 28),

                    // ── Desglose de pagos ──
                    _sectionHeader('Desglose de pagos', 'Por método de cobro'),
                    const SizedBox(height: 14),
                    ...metrics.paymentsUSD.entries.map((entry) {
                      final p = _classify(entry.key.toString());
                      final usd = (entry.value as num).toDouble();
                      return _PaymentTile(
                        pay: p,
                        bs: usd * rate,
                        usd: usd,
                      );
                    }),
                    const SizedBox(height: 28),

                    // ── Detalle de artículos ──
                    _sectionHeader(
                        'Artículos vendidos', 'Productos despachados hoy'),
                    const SizedBox(height: 14),
                    if (metrics.sales.every((s) => s.details.isEmpty))
                      const Text(
                        'No se encontraron detalles de artículos para hoy.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ...metrics.sales.asMap().entries.expand((e) {
                      final sale = e.value;
                      final int number = e.key + 1;
                      if (sale.details.isEmpty) return <Widget>[];
                      final double saleUsd =
                          (sale.totalUSD as num).toDouble();
                      final int count = sale.details.length;
                      return [
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: _cardDecoration(),
                          child: Theme(
                            data: Theme.of(context)
                                .copyWith(dividerColor: Colors.transparent),
                            child: ExpansionTile(
                              leading: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _emerald.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.receipt_long_rounded,
                                    color: _emerald),
                              ),
                              title: Text(
                                'Venta #$number',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                '$count ${count == 1 ? 'artículo' : 'artículos'}  ·  ${formatBs(saleUsd * rate)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              children: sale.details.map<Widget>((detail) {
                                final double line =
                                    (detail.unitPriceUSD as num).toDouble() *
                                        (detail.quantity as num).toDouble();
                                return ListTile(
                                  dense: true,
                                  title: Text(detail.productName,
                                      style: const TextStyle(fontSize: 14)),
                                  subtitle: Text(
                                    '${formatBs(line * rate)}  ·  ${formatUsd(line)}',
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _gold.withValues(alpha: .2),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'x${detail.quantity}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: _emeraldDark,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ];
                    }),
                    const SizedBox(height: 28),

                    // ── Cierre de caja ──
                    if (metrics.isClosed)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Colors.green.withValues(alpha: .4)),
                        ),
                        child: const Column(
                          children: [
                            Icon(Icons.check_circle_rounded,
                                color: Colors.green, size: 48),
                            SizedBox(height: 12),
                            Text(
                              'Caja cerrada',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.green,
                              ),
                            ),
                            Text(
                              'El Reporte Z ha sido generado y sincronizado.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.green),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        height: 58,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_emerald, _emeraldDark],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _gold, width: 1.8),
                          boxShadow: [
                            BoxShadow(
                              color: _gold.withValues(alpha: .4),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _confirmCloseRegister(context, ref),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.lock_outline_rounded, color: _gold),
                                SizedBox(width: 10),
                                Text(
                                  'REALIZAR CIERRE DE CAJA',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const MovementsScreen()),
                      ),
                      icon: const Icon(Icons.history_rounded, color: _emerald),
                      label: const Text(
                        'VER REGISTRO DE MOVIMIENTOS',
                        style: TextStyle(
                            color: _emerald, fontWeight: FontWeight.w800),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: const BorderSide(color: _emerald, width: 1.4),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                      ),
                    ),
                  ],
                ),
              );
            },
            loading: () => const ShimmerList(itemCount: 5),
            error: (err, stack) => EmptyState(
              icon: Icons.error_outline,
              title: 'Error',
              message: err.toString(),
            ),
          );
        },
      ),
    );
  }

  Widget _sectionHeader(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 5,
              height: 22,
              decoration: BoxDecoration(
                color: _gold,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: _emeraldDark,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 15),
          child: Text(subtitle,
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
        ),
      ],
    );
  }

  void _confirmCloseRegister(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Cierre de caja'),
        content: const Text(
          '¿Estás seguro de cerrar la caja? Se generará el Reporte Z en PDF y se reiniciarán las métricas diarias.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _emerald,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(context);
              ref.read(reportsProvider.notifier).generateAndCloseRegister();
            },
            child: const Text('Confirmar cierre'),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: _emerald.withValues(alpha: .13),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    );

// ══════════════════════════════════════════════════════════════════════════
class _HeroTotal extends StatelessWidget {
  final double totalBs;
  final double totalUsd;
  final double rate;
  const _HeroTotal({
    required this.totalBs,
    required this.totalUsd,
    required this.rate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_emeraldDark, _emerald],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _gold.withValues(alpha: .7), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _emerald.withValues(alpha: .35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'INGRESOS DEL DÍA',
            style: TextStyle(
              color: _gold,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatBs(totalBs),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                formatUsd(totalUsd),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .8),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [_gold, _goldDark]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Dólar paralelo ${rate.toStringAsFixed(2).replaceAll('.', ',')}',
                  style: const TextStyle(
                    color: _emeraldDark,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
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

class _PaymentTile extends StatelessWidget {
  final _Pay pay;
  final double bs;
  final double usd;
  const _PaymentTile({required this.pay, required this.bs, required this.usd});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pay.color,
              boxShadow: [
                BoxShadow(
                  color: pay.color.withValues(alpha: .35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(pay.icon, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              pay.label,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatBs(bs),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: pay.color,
                ),
              ),
              Text(
                formatUsd(usd),
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 28, color: color),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: color,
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