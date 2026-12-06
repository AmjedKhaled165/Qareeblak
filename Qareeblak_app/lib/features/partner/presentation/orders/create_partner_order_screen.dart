import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/auth/user_role.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';
import 'widgets/provider_search_dropdown.dart';

class _DraftProductRow {
  _DraftProductRow();

  final nameCtrl = TextEditingController();
  final focusNode = FocusNode();
  final priceCtrl = TextEditingController(text: '0');
  final qtyCtrl = TextEditingController(text: '1');
  final notesCtrl = TextEditingController();
  String? providerId;
  String? providerName;

  void dispose() {
    nameCtrl.dispose();
    focusNode.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
    notesCtrl.dispose();
  }
}

/// Create Partner Delivery Order Screen (`/partner/orders/create`) matching
/// `src/app/partner/orders/create/page.tsx`: supports split-mode provider
/// search, `halan/products` autocomplete, and auto/manual courier assignment.
class CreatePartnerOrderScreen extends ConsumerStatefulWidget {
  const CreatePartnerOrderScreen({
    super.key,
    this.initialDriverId,
    this.initialDriverName,
  });

  final String? initialDriverId;
  final String? initialDriverName;

  @override
  ConsumerState<CreatePartnerOrderScreen> createState() =>
      _CreatePartnerOrderScreenState();
}

class _CreatePartnerOrderScreenState
    extends ConsumerState<CreatePartnerOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _pickupCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController();
  final _feeCtrl = TextEditingController(text: '20');
  final _notesCtrl = TextEditingController();

  final List<_DraftProductRow> _rows = [_DraftProductRow()];
  List<HalanProductModel> _catalogProducts = const [];
  List<HalanUserModel> _couriers = const [];

  bool _autoAssign = true;
  String? _selectedCourierId;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final prefilled = widget.initialDriverId?.trim();
    if (prefilled != null && prefilled.isNotEmpty) {
      _autoAssign = false;
      _selectedCourierId = prefilled;
    }
    _loadSupportData();
  }

  Future<void> _loadSupportData() async {
    final repo = ref.read(partnerRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getProducts(),
        repo.getUsers(role: 'courier'),
      ]);
      if (!mounted) return;
      setState(() {
        _catalogProducts = results[0] as List<HalanProductModel>;
        _couriers = results[1] as List<HalanUserModel>;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _pickupCtrl.dispose();
    _deliveryCtrl.dispose();
    _feeCtrl.dispose();
    _notesCtrl.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Set<String> get _distinctProviderIds => _rows
      .map((r) => r.providerId?.trim() ?? '')
      .where((id) => id.isNotEmpty)
      .toSet();

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final productsPayload = <Map<String, dynamic>>[];
    for (final row in _rows) {
      final name = row.nameCtrl.text.trim();
      if (name.isEmpty) continue;
      final price = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
      final qty = int.tryParse(row.qtyCtrl.text.trim()) ?? 1;
      productsPayload.add({
        'name': name,
        'price': price,
        'quantity': qty <= 0 ? 1 : qty,
        if (row.notesCtrl.text.trim().isNotEmpty)
          'notes': row.notesCtrl.text.trim(),
        if (row.providerId != null && row.providerId!.isNotEmpty)
          'providerId': row.providerId,
        if (row.providerName != null && row.providerName!.isNotEmpty)
          'providerName': row.providerName,
      });
    }

    if (productsPayload.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إضافة صنف واحد على الأقل')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final session = ref.read(authSessionProvider);
      final isCourier = session.role == UserRole.partnerCourier;
      final selfCourierId = session.userId;

      final payload = <String, dynamic>{
        'customerName': _customerNameCtrl.text.trim(),
        'customerPhone': _customerPhoneCtrl.text.trim(),
        'pickupAddress': _pickupCtrl.text.trim(),
        'deliveryAddress': _deliveryCtrl.text.trim(),
        'deliveryFee': double.tryParse(_feeCtrl.text.trim()) ?? 0,
        'notes': _notesCtrl.text.trim(),
        'autoAssign': isCourier ? false : _autoAssign,
        if (isCourier && selfCourierId != null && selfCourierId.isNotEmpty)
          'courierId': selfCourierId
        else if (!_autoAssign &&
            _selectedCourierId != null &&
            _selectedCourierId!.isNotEmpty)
          'courierId': _selectedCourierId,
        'products': productsPayload,
      };

      final result =
          await ref.read(partnerRepositoryProvider).createOrder(payload);
      if (!mounted) return;

      final msg = result.splitMode
          ? 'تم إنشاء الطلب وتقسيمه (${result.bookingIds.length} حجوزات للمتاجر)'
          : 'تم إنشاء الطلب بنجاح';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل إنشاء الطلب', e))),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final splitCount = _distinctProviderIds.length;
    final isCourier = ref.watch(
      authSessionProvider.select((s) => s.role == UserRole.partnerCourier),
    );
    final prefilledId = widget.initialDriverId?.trim();
    final hasPrefilledInList =
        prefilledId != null && _couriers.any((c) => c.id == prefilledId);

    return Scaffold(
      appBar: AppBar(title: const Text('إنشاء طلب توصيل جديد')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            // Customer & Addresses Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'بيانات العميل والعنوان',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _customerNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم العميل *',
                        prefixIcon: Icon(LucideIcons.user, size: 18),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'الاسم مطلوب' : null,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _customerPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'رقم الهاتف *',
                        prefixIcon: Icon(LucideIcons.phone, size: 18),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'رقم الهاتف مطلوب'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _pickupCtrl,
                      decoration: const InputDecoration(
                        labelText: 'عنوان الاستلام (اختياري)',
                        prefixIcon: Icon(LucideIcons.store, size: 18),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _deliveryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'عنوان التوصيل *',
                        prefixIcon: Icon(LucideIcons.mapPin, size: 18),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'عنوان التوصيل مطلوب'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _feeCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'رسوم التوصيل (ج.م)',
                              prefixIcon: Icon(LucideIcons.wallet, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات عامة للطلب',
                        prefixIcon: Icon(LucideIcons.fileText, size: 18),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // Products Section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          'الأصناف والمتاجر (${_rows.length})',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {
                            setState(() => _rows.add(_DraftProductRow()));
                          },
                          icon: const Icon(LucideIcons.plus, size: 16),
                          label: const Text('إضافة صنف'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),

                    if (_catalogProducts.isNotEmpty) ...[
                      Text(
                        'اقتراحات المنتجات المسجلة:',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: _catalogProducts.take(8).map((prod) {
                          return ActionChip(
                            label: Text(prod.name),
                            onPressed: () {
                              setState(() {
                                _rows.last.nameCtrl.text = prod.name;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],

                    ..._rows.asMap().entries.map((entry) {
                      final index = entry.key;
                      final row = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: qTheme.elevatedSurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: qTheme.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'صنف ${index + 1}',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Spacer(),
                                if (_rows.length > 1)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      LucideIcons.trash2,
                                      size: 16,
                                      color: AppColors.error,
                                    ),
                                    onPressed: () {
                                      final removed = _rows[index];
                                      setState(() {
                                        _rows.removeAt(index);
                                      });
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                        removed.dispose();
                                      });
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            RawAutocomplete<String>(
                              textEditingController: row.nameCtrl,
                              focusNode: row.focusNode,
                              optionsBuilder: (val) {
                                final q = val.text.trim().toLowerCase();
                                if (q.isEmpty) {
                                  return _catalogProducts
                                      .take(5)
                                      .map((p) => p.name);
                                }
                                return _catalogProducts
                                    .where(
                                      (p) => p.name.toLowerCase().contains(q),
                                    )
                                    .map((p) => p.name);
                              },
                              onSelected: (selection) {
                                row.nameCtrl.text = selection;
                              },
                              fieldViewBuilder: (
                                ctx,
                                textCtrl,
                                focusNode,
                                onFieldSubmitted,
                              ) {
                                return TextFormField(
                                  controller: textCtrl,
                                  focusNode: focusNode,
                                  decoration: const InputDecoration(
                                    labelText: 'اسم المنتج *',
                                    isDense: true,
                                  ),
                                );
                              },
                              optionsViewBuilder: (ctx, onSelected, options) {
                                return Align(
                                  alignment: AlignmentDirectional.topStart,
                                  child: Material(
                                    elevation: 4,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxHeight: 180,
                                        maxWidth: 320,
                                      ),
                                      child: ListView(
                                        padding: EdgeInsets.zero,
                                        shrinkWrap: true,
                                        children: options
                                            .map(
                                              (opt) => ListTile(
                                                dense: true,
                                                title: Text(opt),
                                                onTap: () => onSelected(opt),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: row.qtyCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'الكمية',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: TextFormField(
                                    controller: row.priceCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'السعر (ج.م)',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            TextFormField(
                              controller: row.notesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'ملاحظات الصنف (اختياري)',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            ProviderSearchDropdown(
                              initialProviderId: row.providerId,
                              initialProviderName: row.providerName,
                              onSelected: (provider) {
                                setState(() {
                                  row.providerId = provider?.id;
                                  row.providerName = provider?.name;
                                });
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // Courier Assignment Card (hidden when a courier creates an external order in self-assign mode)
            if (!isCourier)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'تعيين تلقائي لأقرب مندوب متاح',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: const Text(
                          'عند الإيقاف يمكنك اختيار مندوب محدد أو تركه متاحاً للنشر',
                        ),
                        value: _autoAssign,
                        onChanged: (v) => setState(() => _autoAssign = v),
                      ),
                      if (!_autoAssign) ...[
                        const SizedBox(height: AppSpacing.xs),
                        DropdownButtonFormField<String?>(
                          initialValue: _selectedCourierId,
                          decoration: const InputDecoration(
                            labelText: 'اختر المندوب (اختياري)',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('بدون تعيين الآن'),
                            ),
                            if (prefilledId != null &&
                                prefilledId.isNotEmpty &&
                                !hasPrefilledInList)
                              DropdownMenuItem<String?>(
                                value: prefilledId,
                                child: Text(
                                  widget.initialDriverName?.isNotEmpty == true
                                      ? widget.initialDriverName!
                                      : 'المندوب #$prefilledId',
                                ),
                              ),
                            ..._couriers.map(
                              (c) => DropdownMenuItem<String?>(
                                value: c.id,
                                child: Text('${c.name} (${c.courierStatus})'),
                              ),
                            ),
                          ],
                          onChanged: (val) =>
                              setState(() => _selectedCourierId = val),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

            const SizedBox(height: AppSpacing.lg),

            if (splitCount >= 2)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.violet.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: AppColors.violet.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.gitBranch,
                      color: AppColors.violet,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'وضع التقسيم التلقائي: سيتم إرسال الأصناف إلى ($splitCount) متاجر مختلفة وتجميعها في طلب واحد.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.violet,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(LucideIcons.check),
              label: Text(
                _isSubmitting
                    ? 'جاري حفظ الطلب...'
                    : (isCourier ? 'بدء التوصيل فوراً' : 'تأكيد وإنشاء الطلب'),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
