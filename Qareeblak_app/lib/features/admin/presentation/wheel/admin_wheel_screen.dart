import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/error_mapper.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

Color _parsePrizeHex(String hex) {
  final clean = hex.replaceFirst('#', '').trim();
  if (clean.length == 6) {
    final val = int.tryParse('FF$clean', radix: 16);
    if (val != null) return Color(val);
  }
  return AppColors.primaryLight;
}

/// Super Admin Wheel of Fortune CRUD Manager (`/admin/wheel`)
/// matching `src/app/admin/wheel/page.tsx`.
class AdminWheelScreen extends ConsumerStatefulWidget {
  const AdminWheelScreen({super.key});

  @override
  ConsumerState<AdminWheelScreen> createState() => _AdminWheelScreenState();
}

class _AdminWheelScreenState extends ConsumerState<AdminWheelScreen> {
  bool _isLoading = true;
  List<AdminWheelPrizeModel> _prizes = const [];

  @override
  void initState() {
    super.initState();
    _loadPrizes();
  }

  Future<void> _loadPrizes() async {
    setState(() => _isLoading = true);
    try {
      final list = await ref.read(adminRepositoryProvider).getWheelPrizes();
      if (!mounted) return;
      setState(() {
        _prizes = list;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openEditor([AdminWheelPrizeModel? existing]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _WheelPrizeEditorSheet(existing: existing),
    );
    if (saved == true && mounted) {
      await _loadPrizes();
    }
  }

  Future<void> _deletePrize(AdminWheelPrizeModel prize) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الجائزة'),
        content: Text('هل أنت متأكد من حذف "${prize.name}"؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 40),
              backgroundColor: AppColors.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await ref.read(adminRepositoryProvider).deleteWheelPrize(prize.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف الجائزة بنجاح')),
      );
      await _loadPrizes();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('تعذر حذف الجائزة', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final totalProb =
        _prizes.where((p) => p.isActive).fold<double>(0, (s, p) => s + p.probability);

    return AdminShellScaffold(
      title: 'إدارة عجلة الحظ',
      currentPath: AppRoutes.adminWheel,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(LucideIcons.plus),
        label: const Text('إضافة جائزة'),
      ),
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadPrizes,
        ),
      ],
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: theme.cardColor,
            child: Row(
              children: [
                const Icon(LucideIcons.gift, color: AppColors.violet),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'عدد الجوائز: ${_prizes.length}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                Text(
                  'مجموع الاحتمالية النشطة: ${totalProb.toStringAsFixed(0)}%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: qTheme.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _prizes.isEmpty
                    ? const Center(child: Text('لا توجد جوائز مسجلة حالياً'))
                    : RefreshIndicator(
                        onRefresh: _loadPrizes,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            84,
                          ),
                          itemCount: _prizes.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (_, idx) {
                            final prize = _prizes[idx];
                            final color = _parsePrizeHex(prize.color);
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                title: Text(
                                  prize.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                subtitle: Text(
                                  '${prize.arabicTypeLabel} • القيمة: ${prize.prizeValue.toStringAsFixed(0)} • الاحتمالية: ${prize.probability.toStringAsFixed(0)}%${prize.maxUses != null ? ' • الحد الأقصى: ${prize.maxUses}' : ''}',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'تعديل',
                                      icon: const Icon(
                                        LucideIcons.pencil,
                                        size: 18,
                                      ),
                                      onPressed: () => _openEditor(prize),
                                    ),
                                    IconButton(
                                      tooltip: 'حذف',
                                      icon: const Icon(
                                        LucideIcons.trash2,
                                        size: 18,
                                        color: AppColors.error,
                                      ),
                                      onPressed: () => _deletePrize(prize),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _WheelPrizeEditorSheet extends ConsumerStatefulWidget {
  const _WheelPrizeEditorSheet({this.existing});
  final AdminWheelPrizeModel? existing;

  @override
  ConsumerState<_WheelPrizeEditorSheet> createState() =>
      _WheelPrizeEditorSheetState();
}

class _WheelPrizeEditorSheetState
    extends ConsumerState<_WheelPrizeEditorSheet> {
  final _nameCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  final _probCtrl = TextEditingController();
  final _providerIdCtrl = TextEditingController();
  final _minOrderCtrl = TextEditingController();
  final _expiryCtrl = TextEditingController();
  final _maxUsesCtrl = TextEditingController();

  late String _prizeType;
  late String _color;
  late bool _isActive;
  bool _saving = false;

  static const _swatches = ['#4F46E5', '#F44336', '#10B981', '#F59E0B', '#8B5CF6'];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl.text = e?.name ?? '';
    _valueCtrl.text = (e?.prizeValue ?? 10).toStringAsFixed(0);
    _probCtrl.text = (e?.probability ?? 10).toStringAsFixed(0);
    _providerIdCtrl.text = e?.providerId ?? '';
    _minOrderCtrl.text = (e?.minOrderAmount ?? 0).toStringAsFixed(0);
    _expiryCtrl.text = '${e?.expiryDays ?? 7}';
    _maxUsesCtrl.text = e?.maxUses != null ? '${e!.maxUses}' : '';
    _prizeType = e?.prizeType ?? 'discount_percent';
    _color = e?.color ?? '#4F46E5';
    _isActive = e?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _valueCtrl.dispose();
    _probCtrl.dispose();
    _providerIdCtrl.dispose();
    _minOrderCtrl.dispose();
    _expiryCtrl.dispose();
    _maxUsesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final model = AdminWheelPrizeModel(
      id: widget.existing?.id ?? '',
      name: name,
      prizeType: _prizeType,
      prizeValue: double.tryParse(_valueCtrl.text.trim()) ?? 0,
      providerId: _providerIdCtrl.text.trim(),
      probability: double.tryParse(_probCtrl.text.trim()) ?? 10,
      color: _color,
      minOrderAmount: double.tryParse(_minOrderCtrl.text.trim()) ?? 0,
      expiryDays: int.tryParse(_expiryCtrl.text.trim()) ?? 7,
      maxUses: _maxUsesCtrl.text.trim().isEmpty
          ? null
          : int.tryParse(_maxUsesCtrl.text.trim()),
      isActive: _isActive,
    );

    setState(() => _saving = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      if (widget.existing != null) {
        await repo.updateWheelPrize(widget.existing!.id, model.toJson());
      } else {
        await repo.createWheelPrize(model.toJson());
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatArabicActionError('فشل حفظ الجائزة', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'إضافة جائزة جديدة' : 'تعديل الجائزة',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'اسم الجائزة *'),
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              initialValue: const [
                'discount_percent',
                'discount_flat',
                'free_delivery',
                'hard_luck',
                'no_prize',
                'discount',
                'free_service',
                'money',
              ].contains(_prizeType)
                  ? _prizeType
                  : 'discount_percent',
              decoration: const InputDecoration(labelText: 'نوع الجائزة'),
              items: const [
                DropdownMenuItem(
                  value: 'discount_percent',
                  child: Text('خصم مئوي (%)'),
                ),
                DropdownMenuItem(
                  value: 'discount_flat',
                  child: Text('خصم ثابت (ج.م)'),
                ),
                DropdownMenuItem(
                  value: 'discount',
                  child: Text('خصم'),
                ),
                DropdownMenuItem(
                  value: 'free_delivery',
                  child: Text('توصيل مجاني'),
                ),
                DropdownMenuItem(
                  value: 'free_service',
                  child: Text('خدمة مجانية'),
                ),
                DropdownMenuItem(
                  value: 'money',
                  child: Text('رصيد / جائزة نقدية'),
                ),
                DropdownMenuItem(
                  value: 'hard_luck',
                  child: Text('حظ أوفر (بدون جائزة)'),
                ),
                DropdownMenuItem(
                  value: 'no_prize',
                  child: Text('بدون جائزة'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _prizeType = v);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _valueCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'القيمة'),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: TextField(
                    controller: _probCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الاحتمالية (%)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minOrderCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'أقل طلب (ج.م)'),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: TextField(
                    controller: _expiryCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الصلاحية (أيام)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _providerIdCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'معرّف مقدم الخدمة (اختياري)',
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: TextField(
                    controller: _maxUsesCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الحد الأقصى للاستخدام (اختياري)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              children: _swatches.map((hex) {
                final selected = _color.toLowerCase() == hex.toLowerCase();
                return GestureDetector(
                  onTap: () => setState(() => _color = hex),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _parsePrizeHex(hex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? Colors.black : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('الجائزة مفعّلة'),
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
            ),
            const SizedBox(height: AppSpacing.sm),
            ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(LucideIcons.save, size: 16),
              label: Text(_saving ? 'جاري الحفظ...' : 'حفظ الجائزة'),
            ),
          ],
        ),
      ),
    );
  }
}
