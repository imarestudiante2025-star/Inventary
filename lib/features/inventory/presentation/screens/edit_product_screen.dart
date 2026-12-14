import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventary/core/utils/currency.dart';
import '../../../../core/providers/core_providers.dart';
import '../../domain/product.dart';
import '../providers/inventory_provider.dart';

// ── Paleta de marca ──────────────────────────────────────────────────────
const Color _emerald = Color(0xFF0B7A5E);
const Color _emeraldDark = Color(0xFF05382F);
const Color _gold = Color(0xFFFFB400);
const Color _goldDark = Color(0xFFE0A100);
const Color _bg = Color(0xFFF4F8F6);

class EditProductScreen extends ConsumerStatefulWidget {
  final Product product;
  const EditProductScreen({super.key, required this.product});

  @override
  ConsumerState<EditProductScreen> createState() => _EditProductScreenState();
}

class _EditProductScreenState extends ConsumerState<EditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _idController;
  late TextEditingController _nameController;
  late TextEditingController _descController;
  late TextEditingController _costController;
  late TextEditingController _priceController;
  late TextEditingController _stockController;
  late TextEditingController _barcodeController;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _idController = TextEditingController(text: widget.product.id);
    _nameController = TextEditingController(text: widget.product.name);
    _descController = TextEditingController(text: widget.product.description);
    _costController =
        TextEditingController(text: widget.product.costPriceUSD.toString());
    _priceController =
        TextEditingController(text: widget.product.salePriceUSD.toString());
    _stockController =
        TextEditingController(text: widget.product.stockQuantity.toString());
    _barcodeController = TextEditingController(text: widget.product.barCode);
  }

  double _num(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _updateProduct() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);

      try {
        final updatedProduct = Product(
          id: _idController.text,
          name: _nameController.text.trim(),
          description: _descController.text.trim(),
          costPriceUSD: _num(_costController.text),
          salePriceUSD: _num(_priceController.text),
          stockQuantity: int.parse(_stockController.text.trim()),
          barCode: _barcodeController.text.trim(),
        );

        await ref.read(productRepositoryProvider).updateProduct(updatedProduct);
        ref.invalidate(inventoryProvider);

        if (mounted) {
          _snack('Producto guardado exitosamente', _emerald);
          Navigator.pop(context);
        }
      } catch (e) {
        // Sin internet: el repositorio ya lo guardó en la caché local.
        ref.invalidate(inventoryProvider);

        if (mounted) {
          _snack(
            'Guardado localmente. Se sincronizará al conectar a internet.',
            Colors.orange.shade800,
          );
          Navigator.pop(context);
        }
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: color,
        content: Text(
          msg,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _descController.dispose();
    _costController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  // ── Piezas visuales ────────────────────────────────────────────────────
  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _emerald.withValues(alpha: .14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  InputDecoration _dec(String label, IconData icon, {String? prefix}) {
    return InputDecoration(
      labelText: label,
      prefixText: prefix,
      prefixIcon: Icon(icon, color: _emerald),
      filled: true,
      fillColor: _bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _emerald, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.6),
      ),
    );
  }

  Widget _bsHint(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, top: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: _emerald,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _profitCard(double rate) {
    final cost = _num(_costController.text);
    final price = _num(_priceController.text);
    if (price <= 0) return const SizedBox.shrink();

    final profitUsd = price - cost;
    final profitBs = profitUsd * rate;
    final margin = (profitUsd / price) * 100;
    final isLoss = profitUsd < 0;
    final color = isLoss ? Colors.red.shade700 : _emerald;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: .4), width: 1.4),
      ),
      child: Row(
        children: [
          Icon(
            isLoss ? Icons.trending_down_rounded : Icons.trending_up_rounded,
            color: color,
            size: 30,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isLoss ? 'PÉRDIDA por unidad' : 'Ganancia por unidad',
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                  ),
                ),
                Text(
                  '${formatBs(profitBs)}  ·  ${margin.toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: color,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (isLoss)
                  Text(
                    'Estás vendiendo por debajo del costo.',
                    style: TextStyle(color: color, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        toolbarHeight: 64,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_emeraldDark, _emerald],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: 3,
              child: Row(
                children: [
                  Expanded(child: ColoredBox(color: Color(0xFFD52B1E))),
                  Expanded(child: ColoredBox(color: Color(0xFFF9E300))),
                  Expanded(child: ColoredBox(color: Color(0xFF007934))),
                ],
              ),
            ),
          ),
        ),
        title: const Text(
          'Editar producto',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _emerald))
          : ValueListenableBuilder<double>(
              valueListenable: ExchangeRate.notifier,
              builder: (context, rate, _) {
                final cost = _num(_costController.text);
                final price = _num(_priceController.text);

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Cabecera con ícono e ID
                        Column(
                          children: [
                            Container(
                              width: 84,
                              height: 84,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [_emeraldDark, _emerald],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                border: Border.all(color: _gold, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: _gold.withValues(alpha: .4),
                                    blurRadius: 20,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                color: Colors.white,
                                size: 40,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                    colors: [_gold, _goldDark]),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'ID: ${_idController.text}',
                                style: const TextStyle(
                                  color: _emeraldDark,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                  letterSpacing: .5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // Datos básicos
                        _card(
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _nameController,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: _dec(
                                    'Nombre del producto', Icons.sell_rounded),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? 'El nombre es obligatorio'
                                        : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _descController,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: _dec('Descripción (opcional)',
                                    Icons.notes_rounded),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Precios con vista previa en Bs
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TextFormField(
                                          controller: _costController,
                                          decoration: _dec('Costo USD',
                                              Icons.shopping_cart_outlined,
                                              prefix: '\$ '),
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          inputFormatters: [
                                            FilteringTextInputFormatter.allow(
                                                RegExp(r'[0-9.,]')),
                                          ],
                                          onChanged: (_) => setState(() {}),
                                          validator: (v) {
                                            if (v == null || v.trim().isEmpty) {
                                              return 'Requerido';
                                            }
                                            final n = double.tryParse(
                                                v.replaceAll(',', '.'));
                                            if (n == null || n < 0) {
                                              return 'Inválido';
                                            }
                                            return null;
                                          },
                                        ),
                                        _bsHint('= ${formatBs(cost * rate)}'),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TextFormField(
                                          controller: _priceController,
                                          decoration: _dec('P. Venta USD',
                                              Icons.attach_money_rounded,
                                              prefix: '\$ '),
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          inputFormatters: [
                                            FilteringTextInputFormatter.allow(
                                                RegExp(r'[0-9.,]')),
                                          ],
                                          onChanged: (_) => setState(() {}),
                                          validator: (v) {
                                            if (v == null || v.trim().isEmpty) {
                                              return 'Requerido';
                                            }
                                            final n = double.tryParse(
                                                v.replaceAll(',', '.'));
                                            if (n == null || n <= 0) {
                                              return 'Debe ser > 0';
                                            }
                                            return null;
                                          },
                                        ),
                                        _bsHint('= ${formatBs(price * rate)}'),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Text(
                                  'Dólar paralelo: 1 USD = ${formatBs(rate)}',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _profitCard(rate),
                        const SizedBox(height: 16),

                        // Stock y código
                        _card(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _stockController,
                                  decoration: _dec('Stock actual',
                                      Icons.inventory_2_rounded),
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) {
                                      return 'Requerido';
                                    }
                                    final n = int.tryParse(v);
                                    if (n == null || n < 0) return 'Inválido';
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                  controller: _barcodeController,
                                  decoration: _dec('Código de barras',
                                      Icons.qr_code_2_rounded),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 26),

                        // Botón guardar
                        Container(
                          height: 56,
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
                              onTap: _updateProduct,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.save_rounded, color: _gold),
                                  SizedBox(width: 10),
                                  Text(
                                    'GUARDAR CAMBIOS',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.2,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Botón eliminar
                        SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.delete_outline_rounded,
                                color: Colors.red),
                            label: const Text(
                              'Eliminar producto',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Colors.red,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                              backgroundColor:
                                  Colors.red.withValues(alpha: .05),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            onPressed: () => _confirmDelete(context, ref),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 12),
            Text('Eliminar producto'),
          ],
        ),
        content: const Text(
          '¿Estás seguro de que deseas eliminar este producto? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);
      try {
        await ref
            .read(productRepositoryProvider)
            .deleteProduct(widget.product.id);
        ref.invalidate(inventoryProvider);

        if (mounted) {
          _snack('Producto eliminado', Colors.red);
          Navigator.pop(context);
        }
      } catch (e) {
        // Modo offline para la eliminación
        ref.invalidate(inventoryProvider);
        if (mounted) {
          _snack('Eliminado localmente. Se sincronizará luego.',
              Colors.orange.shade800);
          Navigator.pop(context);
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }
}