import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_smart_image.dart';
import '../../../explore/domain/discovery_models.dart';
import '../../domain/provider_dashboard_models.dart';

/// Modal bottom sheet to create or edit a provider's service item with image
/// upload (`image_picker` → base64) and promotional discount/bundle offer builder.
class ServiceEditorSheet extends StatefulWidget {
  const ServiceEditorSheet({
    super.key,
    required this.providerId,
    this.existing,
  });

  final String providerId;
  final ServiceItemModel? existing;

  static Future<ServiceMutationPayload?> show(
    BuildContext context, {
    required String providerId,
    ServiceItemModel? existing,
  }) {
    return showModalBottomSheet<ServiceMutationPayload>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ServiceEditorSheet(
        providerId: providerId,
        existing: existing,
      ),
    );
  }

  @override
  State<ServiceEditorSheet> createState() => _ServiceEditorSheetState();
}

class _ServiceEditorSheetState extends State<ServiceEditorSheet> {
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  final _discountCtrl = TextEditingController();
  final _bundleCountCtrl = TextEditingController();
  final _bundleFreeCtrl = TextEditingController();

  final _picker = ImagePicker();
  String? _imageData;

  bool _hasOffer = false;
  String _offerType = 'discount'; // 'discount' | 'bundle'
  DateTime? _offerEndDate;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      _nameCtrl.text = ex.name;
      _priceCtrl.text = ex.price == ex.price.roundToDouble()
          ? ex.price.toInt().toString()
          : ex.price.toString();
      _descCtrl.text = ex.description ?? '';
      _imageData = ex.image;
      if (ex.offer != null) {
        _hasOffer = true;
        _offerType = ex.offer!.type == 'bundle' ? 'bundle' : 'discount';
        if (ex.offer!.discountPercent != null) {
          _discountCtrl.text = ex.offer!.discountPercent!.round().toString();
        }
        if (ex.offer!.bundleCount != null) {
          _bundleCountCtrl.text = ex.offer!.bundleCount.toString();
        }
        if (ex.offer!.bundleFreeCount != null) {
          _bundleFreeCtrl.text = ex.offer!.bundleFreeCount.toString();
        }
        _offerEndDate = ex.offer!.endDate;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _descCtrl.dispose();
    _discountCtrl.dispose();
    _bundleCountCtrl.dispose();
    _bundleFreeCtrl.dispose();
    super.dispose();
  }

  bool get _canSave {
    final price = double.tryParse(_priceCtrl.text.trim()) ?? -1;
    if (_nameCtrl.text.trim().isEmpty || price < 0) return false;
    if (!_hasOffer) return true;
    if (_offerType == 'discount') {
      final pct = double.tryParse(_discountCtrl.text.trim()) ?? 0;
      return pct > 0 && pct <= 100;
    }
    final count = int.tryParse(_bundleCountCtrl.text.trim()) ?? 0;
    final free = int.tryParse(_bundleFreeCtrl.text.trim()) ?? 0;
    return count > 0 && free > 0;
  }

  Future<void> _pickImage() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1024,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final encoded = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      setState(() => _imageData = encoded);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر اختيار الصورة. يرجى التحقق من الأذونات.'),
          ),
        );
      }
    }
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _offerEndDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _offerEndDate = picked);
    }
  }

  void _save() {
    if (!_canSave) return;
    final price = double.parse(_priceCtrl.text.trim());
    ServiceOfferModel? offer;
    if (_hasOffer) {
      if (_offerType == 'discount') {
        offer = ServiceOfferModel(
          type: 'discount',
          discountPercent: double.parse(_discountCtrl.text.trim()),
          endDate: _offerEndDate,
        );
      } else {
        offer = ServiceOfferModel(
          type: 'bundle',
          bundleCount: int.parse(_bundleCountCtrl.text.trim()),
          bundleFreeCount: int.parse(_bundleFreeCtrl.text.trim()),
          endDate: _offerEndDate,
        );
      }
    }

    Navigator.of(context).pop(
      ServiceMutationPayload(
        providerId: widget.providerId,
        name: _nameCtrl.text.trim(),
        description:
            _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        price: price,
        image: _imageData,
        offer: offer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.lg + bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  isEdit ? 'تعديل الخدمة / المنتج' : 'إضافة خدمة / منتج جديد',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            // Image Picker Row
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: _imageData != null && _imageData!.isNotEmpty
                      ? AppSmartImage(
                          imageUrl: _imageData,
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 72,
                          height: 72,
                          color: qTheme.elevatedSurface,
                          child: Icon(
                            LucideIcons.image,
                            color: qTheme.textMuted,
                          ),
                        ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: _pickImage,
                        icon: const Icon(LucideIcons.camera, size: 16),
                        label: const Text('اختيار صورة'),
                      ),
                      if (_imageData != null)
                        TextButton(
                          onPressed: () => setState(() => _imageData = null),
                          child: const Text(
                            'إزالة الصورة',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            TextField(
              controller: _nameCtrl,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'اسم الخدمة / المنتج',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'السعر',
                suffixText: 'ج.م',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'الوصف (اختياري)',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Offer Switch
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('إضافة عرض ترويجي'),
              subtitle: const Text('خصم بنسبة مئوية أو باقة هدية'),
              value: _hasOffer,
              onChanged: (v) => setState(() => _hasOffer = v),
            ),

            if (_hasOffer) ...[
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'discount',
                    label: Text('خصم (%)'),
                  ),
                  ButtonSegment(
                    value: 'bundle',
                    label: Text('باقة هدية'),
                  ),
                ],
                selected: {_offerType},
                onSelectionChanged: (s) => setState(() => _offerType = s.first),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_offerType == 'discount')
                TextField(
                  controller: _discountCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'نسبة الخصم',
                    suffixText: '%',
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _bundleCountCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'اشترِ'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        controller: _bundleFreeCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: '+ هدية'),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                onPressed: _pickEndDate,
                icon: const Icon(LucideIcons.calendar, size: 16),
                label: Text(
                  _offerEndDate != null
                      ? 'ينتهي في: ${DateFormat('yyyy-MM-dd').format(_offerEndDate!)}'
                      : 'تحديد تاريخ انتهاء العرض (اختياري)',
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.md),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _canSave ? _save : null,
              child: Text(isEdit ? 'حفظ التغييرات' : 'إضافة الخدمة'),
            ),
          ],
        ),
      ),
    );
  }
}
