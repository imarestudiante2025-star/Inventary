import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:inventary/features/sales/domain/sale.dart';

// ═══════════════════════════════════════════════════════════
//  DATOS DE TU NEGOCIO  (cámbialos aquí, salen en todos los PDF)
// ═══════════════════════════════════════════════════════════
const kBusinessName = 'MI TIENDA';
const kBusinessNit = ''; // Ej: 'NIT: 1234567019' (vacío = no se muestra)
const kBusinessAddress = ''; // Ej: 'Av. Principal #123, Yacuiba'
const kBusinessPhone = ''; // Ej: 'Tel: +591 7XXXXXXX'

// ─── PALETA DE COLORES ───
const _kDarkGreen = PdfColor.fromInt(0xFF004D40);
const _kLightGrey = PdfColor.fromInt(0xFFF5F5F5);
const _kOrange = PdfColor.fromInt(0xFFE65100);
const _kLightOrange = PdfColor.fromInt(0xFFFFF3E0);
const _kTextDark = PdfColor.fromInt(0xFF212121);
const _kTextGrey = PdfColor.fromInt(0xFF757575);
const _kDivider = PdfColor.fromInt(0xFFE0E0E0);
const _kWhite = PdfColors.white;

// ─── FORMATO DE NÚMEROS ───
final _bsFmt = NumberFormat('#,##0.00', 'es_BO');
final _usdFmt = NumberFormat('#,##0.00', 'en_US');

/// 1234.5 -> "Bs 1.234,50"
String _bs(double v) => 'Bs ${_bsFmt.format(v)}';

/// 12.5 -> "$ 12.50"
String _usd(double v) => '\$ ${_usdFmt.format(v)}';

String _qty(num q) => q == q.roundToDouble() ? '${q.toInt()}' : '$q';

String _ticketNumber(String id) =>
    id.length > 8 ? id.substring(0, 8).toUpperCase() : id;

// ═══════════════════════════════════════════════════════════
//  RESUMEN DE PAGOS E INVENTARIO (lógica compartida)
// ═══════════════════════════════════════════════════════════
class _SoldItem {
  final String name;
  num qty;
  double total;
  _SoldItem(this.name, this.qty, this.total);
}

class _Summary {
  double cashBsUsd = 0, cashBsBs = 0; // Efectivo en Bolivianos
  double cashUsd = 0; // Efectivo en Dólares
  double qrUsd = 0, qrBs = 0; // QR / Transferencia
  double cardUsd = 0, cardBs = 0; // Tarjeta
  final Map<String, _SoldItem> items = {};

  _Summary();

  factory _Summary.from(List<Sale> sales) {
    final s = _Summary();
    for (final sale in sales) {
      for (final payment in sale.payments) {
        final method = payment.method.toLowerCase();
        final usd = payment.amount;
        final bs = usd * sale.exchangeRate;

        if (method.contains('pendiente')) {
          continue; // deuda, no es ingreso
        } else if (method.contains('usd') || method.contains('\$')) {
          s.cashUsd += usd;
        } else if (method.contains('qr') ||
            method.contains('transf') ||
            method.contains('simple')) {
          s.qrUsd += usd;
          s.qrBs += bs;
        } else if (method.contains('tarjeta') || method.contains('punto')) {
          s.cardUsd += usd;
          s.cardBs += bs;
        } else {
          s.cashBsUsd += usd;
          s.cashBsBs += bs;
        }
      }

      for (final d in sale.details) {
        final existing = s.items[d.productId];
        if (existing != null) {
          existing.qty += d.quantity;
          existing.total += d.subtotalUSD;
        } else {
          s.items[d.productId] = _SoldItem(
            d.productName,
            d.quantity,
            d.subtotalUSD,
          );
        }
      }
    }
    return s;
  }
}

// ═══════════════════════════════════════════════════════════
//  GENERADOR
// ═══════════════════════════════════════════════════════════
class PdfInvoiceGenerator {
  static pw.Widget _divider() =>
      pw.Divider(height: 1, thickness: 1, color: _kDivider);

  static Future<pw.Document> _newDocument() async {
    final font = await PdfGoogleFonts.robotoRegular();
    final fontBold = await PdfGoogleFonts.robotoBold();
    return pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: fontBold),
    );
  }

  // ─── ENCABEZADO (ticket 80mm) ───
  static pw.Widget _buildHeader(
    String documentType, {
    String? subtitle,
    PdfColor color = _kDarkGreen,
  }) {
    final extraLines = [kBusinessNit, kBusinessAddress, kBusinessPhone]
        .where((l) => l.trim().isNotEmpty)
        .toList();

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(
          child: pw.Text(
            kBusinessName.toUpperCase(),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.5,
            ),
          ),
        ),
        ...extraLines.map(
          (l) => pw.Center(
            child: pw.Text(
              l,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(color: _kTextGrey, fontSize: 8),
            ),
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Container(
          color: color,
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          child: pw.Center(
            child: pw.Text(
              documentType.toUpperCase(),
              style: pw.TextStyle(
                color: _kWhite,
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
        if (subtitle != null) ...[
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(
              subtitle,
              style: pw.TextStyle(color: _kTextGrey, fontSize: 8),
            ),
          ),
        ],
        pw.SizedBox(height: 12),
      ],
    );
  }

  static pw.Widget _buildSectionTitle(
    String title, {
    PdfColor color = _kDarkGreen,
    PdfColor bg = _kLightGrey,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: double.infinity,
          decoration: pw.BoxDecoration(
            color: bg,
            border: pw.Border(left: pw.BorderSide(color: color, width: 3)),
          ),
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          child: pw.Text(
            title,
            style: pw.TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ),
        pw.SizedBox(height: 6),
      ],
    );
  }

  static pw.Widget _buildInfoRow(
    String label,
    String value, {
    bool isBold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(color: _kTextGrey, fontSize: 9)),
          pw.Text(
            value,
            style: pw.TextStyle(
              color: _kTextDark,
              fontSize: 9,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  /// Línea de ingreso por método de pago (USD arriba, Bs abajo)
  static pw.Widget _paymentRow(String label, double usd, double? bs) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: pw.TextStyle(color: _kTextGrey, fontSize: 9)),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _usd(usd),
                style: pw.TextStyle(
                  color: _kDarkGreen,
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (bs != null)
                pw.Text(
                  _bs(bs),
                  style: pw.TextStyle(
                    color: _kDarkGreen,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Todas las líneas de ingresos (ticket)
  static List<pw.Widget> _paymentRows(_Summary s) => [
        if (s.cashBsUsd > 0)
          _paymentRow('• Efectivo (Bs):', s.cashBsUsd, s.cashBsBs),
        if (s.cashUsd > 0) _paymentRow('• Efectivo (\$):', s.cashUsd, null),
        if (s.qrUsd > 0) _paymentRow('• QR / Transferencia:', s.qrUsd, s.qrBs),
        if (s.cardUsd > 0) _paymentRow('• Tarjeta:', s.cardUsd, s.cardBs),
      ];

  /// Línea de artículo (ticket)
  static pw.Widget _itemRow(
    num qty,
    String name,
    double total, {
    PdfColor qtyColor = _kDarkGreen,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 22,
            child: pw.Text(
              '${_qty(qty)}x',
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: qtyColor,
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              name,
              style: pw.TextStyle(fontSize: 8, color: _kTextDark),
            ),
          ),
          pw.Text(
            _usd(total),
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: _kTextDark,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildTotalsBox(
    double totalUSD,
    double totalBs, {
    PdfColor color = _kDarkGreen,
    String title = 'TOTALES',
    String labelUSD = 'TOTAL USD:',
    String labelBs = 'TOTAL Bs:',
    bool showBs = true,
  }) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: color, width: 1.5),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        color: _kWhite,
      ),
      padding: const pw.EdgeInsets.all(10),
      child: pw.Column(
        children: [
          pw.Center(
            child: pw.Text(
              title,
              style: pw.TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Divider(color: _kDivider, thickness: 1),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                labelUSD,
                style: pw.TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                _usd(totalUSD),
                style: pw.TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          if (showBs) ...[
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  labelBs,
                  style: pw.TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  _bs(totalBs),
                  style: pw.TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(String message) {
    return pw.Column(
      children: [
        pw.SizedBox(height: 16),
        _divider(),
        pw.SizedBox(height: 8),
        pw.Center(
          child: pw.Text(
            message,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(color: _kTextGrey, fontSize: 8),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(
          child: pw.Text(
            '$kBusinessName · Inventory & POS',
            style: pw.TextStyle(color: _kTextGrey, fontSize: 7),
          ),
        ),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════
  //  CIERRE DE CAJA (REPORTE Z)
  // ═════════════════════════════════════════════════════════
  static Future<Uint8List> generateZReport(
    List<Sale> sales,
    double totalUSD,
    double totalVES,
  ) async {
    final pdf = await _newDocument();
    final s = _Summary.from(sales);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildHeader(
                'Cierre de Caja',
                subtitle: 'Reporte Z de Operaciones',
              ),
              _buildInfoRow(
                'Fecha y Hora:',
                DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()),
                isBold: true,
              ),
              _buildInfoRow('Transacciones:', '${sales.length}', isBold: true),
              pw.SizedBox(height: 8),

              _buildSectionTitle('RESUMEN DE INGRESOS'),
              ..._paymentRows(s),
              pw.SizedBox(height: 8),

              _buildSectionTitle('INVENTARIO MOVILIZADO'),
              if (s.items.isEmpty)
                pw.Text(
                  'No hay artículos registrados.',
                  style: pw.TextStyle(fontSize: 8, color: _kTextGrey),
                )
              else
                ...s.items.values.map(
                  (i) => _itemRow(i.qty, i.name, i.total),
                ),

              pw.SizedBox(height: 12),
              _buildTotalsBox(totalUSD, totalVES),
              _buildFooter('Cierre de caja completado exitosamente.'),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  // ═════════════════════════════════════════════════════════
  //  RECIBO DE VENTA
  // ═════════════════════════════════════════════════════════
  static Future<Uint8List> generateInvoice(Sale sale) async {
    final pdf = await _newDocument();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHeader('Recibo de Venta'),
              _buildInfoRow(
                'Nro Ticket:',
                _ticketNumber(sale.id),
                isBold: true,
              ),
              _buildInfoRow(
                'Fecha:',
                DateFormat('dd/MM/yyyy HH:mm').format(sale.date),
              ),
              _buildInfoRow(
                'Dólar paralelo:',
                '${_bsFmt.format(sale.exchangeRate)} Bs/USD',
              ),
              if ((sale.debtorName ?? '').isNotEmpty)
                _buildInfoRow('Cliente:', sale.debtorName!, isBold: true),
              pw.SizedBox(height: 8),

              _buildSectionTitle('ARTÍCULOS'),
              ...sale.details.map(
                (item) =>
                    _itemRow(item.quantity, item.productName, item.subtotalUSD),
              ),
              pw.SizedBox(height: 8),

              _buildSectionTitle('MÉTODO DE PAGO'),
              ...sale.payments.map(
                (p) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        '• ${p.method}',
                        style: pw.TextStyle(fontSize: 9, color: _kTextGrey),
                      ),
                      pw.Text(
                        _usd(p.amount),
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: _kDarkGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 12),

              _buildTotalsBox(sale.totalUSD, sale.totalVES),
              _buildFooter('¡Gracias por su compra! Vuelva pronto.'),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  // ═════════════════════════════════════════════════════════
  //  CUENTA POR COBRAR
  // ═════════════════════════════════════════════════════════
  static Future<Uint8List> generateSimpleInvoice(Sale sale) async {
    final pdf = await _newDocument();

    double pendienteUSD = 0.0;
    for (final p in sale.payments) {
      if (p.method.toLowerCase().contains('pendiente')) {
        pendienteUSD += p.amount;
      }
    }
    if (pendienteUSD == 0.0) pendienteUSD = sale.totalUSD;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildHeader(
                'Cuenta por Cobrar',
                subtitle: 'DOCUMENTO DE DEUDA PENDIENTE',
                color: _kOrange,
              ),
              _buildInfoRow(
                'Nro Ticket:',
                _ticketNumber(sale.id),
                isBold: true,
              ),
              _buildInfoRow(
                'Fecha:',
                DateFormat('dd/MM/yyyy HH:mm').format(sale.date),
              ),
              _buildInfoRow(
                'Deudor:',
                sale.debtorName ?? 'Cliente No Registrado',
                isBold: true,
              ),
              pw.SizedBox(height: 8),

              _buildSectionTitle(
                'ARTÍCULOS ENTREGADOS',
                color: _kOrange,
                bg: _kLightOrange,
              ),
              ...sale.details.map(
                (item) => _itemRow(
                  item.quantity,
                  item.productName,
                  item.subtotalUSD,
                  qtyColor: _kOrange,
                ),
              ),
              pw.SizedBox(height: 12),

              // Se muestra también el equivalente en Bs al dólar paralelo
              _buildTotalsBox(
                pendienteUSD,
                pendienteUSD * sale.exchangeRate,
                color: _kOrange,
                title: 'SALDO DEUDOR',
                labelUSD: 'FALTA USD:',
                labelBs: 'FALTA Bs:',
              ),
              pw.SizedBox(height: 10),

              pw.Container(
                padding: const pw.EdgeInsets.all(6),
                decoration: pw.BoxDecoration(
                  color: _kLightOrange,
                  border: pw.Border.all(color: _kOrange, width: 1),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Center(
                  child: pw.Text(
                    'CONSERVE ESTE TICKET PARA SU PAGO FUTURO.',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 7,
                      color: _kOrange,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),

              _buildFooter('Documento de control interno de deudas.'),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  // ═════════════════════════════════════════════════════════
  //  REPORTE GLOBAL DE VENTAS (A4)
  // ═════════════════════════════════════════════════════════
  static pw.Widget _th(String text, {pw.TextAlign align = pw.TextAlign.left}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.all(6),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 9,
            color: _kWhite,
          ),
        ),
      );

  static pw.Widget _td(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
    PdfColor color = _kTextDark,
    double size = 8,
  }) =>
      pw.Padding(
        padding: const pw.EdgeInsets.all(6),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: size,
            color: color,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );

  static Future<Uint8List> generateSalesReport(
    List<Sale> sales,
    String periodName,
  ) async {
    final pdf = await _newDocument();
    final s = _Summary.from(sales);

    double totalUSD = 0.0, totalBs = 0.0;
    for (final sale in sales) {
      totalUSD += sale.totalUSD;
      totalBs += sale.totalVES;
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      kBusinessName.toUpperCase(),
                      style: pw.TextStyle(
                        color: _kDarkGreen,
                        fontSize: 24,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 2,
                      ),
                    ),
                    pw.Text(
                      'REPORTE GLOBAL DE VENTAS',
                      style: pw.TextStyle(color: _kTextGrey, fontSize: 12),
                    ),
                  ],
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _kDarkGreen,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Text(
                    'PERÍODO: ${periodName.toUpperCase()}',
                    style: pw.TextStyle(
                      color: _kWhite,
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Divider(color: _kDivider, thickness: 1),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (context) => pw.Column(
          children: [
            pw.Divider(color: _kDivider, thickness: 1),
            pw.SizedBox(height: 4),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  '$kBusinessName · Inventory & POS',
                  style: pw.TextStyle(color: _kTextGrey, fontSize: 8),
                ),
                pw.Text(
                  'Página ${context.pageNumber} de ${context.pagesCount}',
                  style: pw.TextStyle(color: _kTextGrey, fontSize: 8),
                ),
              ],
            ),
          ],
        ),
        build: (context) {
          return [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildSectionTitle('RESUMEN DE INGRESOS POR MÉTODO'),
                      if (s.cashBsUsd > 0)
                        _buildInfoRow(
                          '• Efectivo (Bs):',
                          '${_usd(s.cashBsUsd)}  /  ${_bs(s.cashBsBs)}',
                        ),
                      if (s.cashUsd > 0)
                        _buildInfoRow('• Efectivo (\$):', _usd(s.cashUsd)),
                      if (s.qrUsd > 0)
                        _buildInfoRow(
                          '• QR / Transferencia:',
                          '${_usd(s.qrUsd)}  /  ${_bs(s.qrBs)}',
                        ),
                      if (s.cardUsd > 0)
                        _buildInfoRow(
                          '• Tarjeta:',
                          '${_usd(s.cardUsd)}  /  ${_bs(s.cardBs)}',
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 20),
                pw.Expanded(
                  flex: 2,
                  child: _buildTotalsBox(totalUSD, totalBs),
                ),
              ],
            ),
            pw.SizedBox(height: 20),

            _buildSectionTitle('TRANSACCIONES PROCESADAS (${sales.length})'),
            pw.Table(
              border: pw.TableBorder.all(color: _kDivider, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.6),
                1: const pw.FlexColumnWidth(1.3),
                2: const pw.FlexColumnWidth(1.8),
                3: const pw.FlexColumnWidth(2),
                4: const pw.FlexColumnWidth(1.3),
                5: const pw.FlexColumnWidth(1.7),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _kDarkGreen),
                  children: [
                    _th('Fecha'),
                    _th('Ticket'),
                    _th('Cliente'),
                    _th('Método(s)'),
                    _th('Total USD', align: pw.TextAlign.right),
                    _th('Total Bs', align: pw.TextAlign.right),
                  ],
                ),
                ...sales.asMap().entries.map((e) {
                  final sale = e.value;
                  final methods =
                      sale.payments.map((p) => p.method).toSet().join(', ');
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: e.key.isOdd ? _kLightGrey : _kWhite,
                    ),
                    children: [
                      _td(DateFormat('dd/MM/yy HH:mm').format(sale.date)),
                      _td(
                        sale.id.length > 8 ? sale.id.substring(0, 8) : sale.id,
                      ),
                      _td(sale.debtorName ?? 'Contado'),
                      _td(methods),
                      _td(
                        _usd(sale.totalUSD),
                        align: pw.TextAlign.right,
                        bold: true,
                        color: _kDarkGreen,
                        size: 9,
                      ),
                      _td(
                        _bs(sale.totalVES),
                        align: pw.TextAlign.right,
                        bold: true,
                        color: _kDarkGreen,
                        size: 9,
                      ),
                    ],
                  );
                }),
              ],
            ),
            pw.SizedBox(height: 20),

            _buildSectionTitle('INVENTARIO MOVILIZADO (ARTÍCULOS VENDIDOS)'),
            pw.Table(
              border: pw.TableBorder.all(color: _kDivider, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(4),
                2: const pw.FlexColumnWidth(1.5),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _kDarkGreen),
                  children: [
                    _th('Cant.', align: pw.TextAlign.center),
                    _th('Producto'),
                    _th('Total Generado', align: pw.TextAlign.right),
                  ],
                ),
                ...s.items.values.toList().asMap().entries.map((e) {
                  final item = e.value;
                  return pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: e.key.isOdd ? _kLightGrey : _kWhite,
                    ),
                    children: [
                      _td(_qty(item.qty),
                          align: pw.TextAlign.center, bold: true),
                      _td(item.name),
                      _td(
                        _usd(item.total),
                        align: pw.TextAlign.right,
                        bold: true,
                        color: _kDarkGreen,
                      ),
                    ],
                  );
                }),
              ],
            ),
          ];
        },
      ),
    );
    return pdf.save();
  }
}