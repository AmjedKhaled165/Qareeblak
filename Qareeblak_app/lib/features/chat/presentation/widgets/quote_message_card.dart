import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/chat_models.dart';

/// Interactive price quote card matching `PharmacyChat.tsx` and `ConsultationChat.tsx`.
class QuoteMessageCard extends StatelessWidget {
  const QuoteMessageCard({
    super.key,
    required this.message,
    required this.quote,
    this.isProviderView = false,
    this.isAccepting = false,
    this.onAccept,
  });

  final ChatMessageModel message;
  final QuoteDataModel quote;
  final bool isProviderView;
  final bool isAccepting;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final isAccepted = quote.isAccepted;
    final isCarService = quote.isCarService;

    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: AppColors.success.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.success.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Emerald-Teal Gradient Header
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [Color(0xFF059669), Color(0xFF0D9488)],
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isCarService
                      ? LucideIcons.car
                      : LucideIcons.shoppingBag,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    isCarService ? 'عرض رحلة / توصيل' : 'عرض سعر',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (isAccepted)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                    child: const Text(
                      '✅ تم القبول',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Body
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isCarService) ...[
                  _DetailRow(
                    label: 'الخدمة:',
                    value: quote.items.isNotEmpty ? quote.items.first.name : '-',
                  ),
                  if (quote.appointmentDate != null &&
                      quote.appointmentDate!.isNotEmpty)
                    _DetailRow(
                      label: 'تاريخ الرحلة:',
                      value: quote.appointmentDate!,
                    ),
                  if (quote.appointmentTime != null &&
                      quote.appointmentTime!.isNotEmpty)
                    _DetailRow(
                      label: 'وقت الرحلة:',
                      value: quote.appointmentTime!,
                    ),
                ] else ...[
                  for (var i = 0; i < quote.items.length; i++) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            quote.items[i].name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '${_fmtPrice(quote.items[i].price)} ج.م',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.successDarkText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    if (i < quote.items.length - 1)
                      Divider(
                        height: AppSpacing.md,
                        color: qTheme.cardBorder.withValues(alpha: 0.6),
                      ),
                  ],
                ],
                if (quote.notes != null && quote.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    quote.notes!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: qTheme.textSecondary,
                    ),
                  ),
                ],
                const Divider(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'الإجمالي',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${_fmtPrice(quote.totalPrice)} ج.م',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.successDarkText,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Action Footer
          if (!isProviderView && !isAccepted)
            Container(
              color: AppColors.success.withValues(alpha: 0.08),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                ),
                onPressed: isAccepting ? null : onAccept,
                icon: isAccepting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.circleCheck, size: 18),
                label: Text(
                  isCarService ? 'قبول العرض' : 'قبول العرض وتأكيد الطلب',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            )
          else if (isAccepted)
            Container(
              color: AppColors.success.withValues(alpha: 0.1),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                quote.bookingId != null && quote.bookingId!.isNotEmpty
                    ? '✅ تم قبول العرض - طلب #${quote.bookingId}'
                    : '✅ تم قبول العرض وتأكيد الطلب',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.successDarkText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),

          // Timestamp bar
          Container(
            color: qTheme.elevatedSurface.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 6,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  DateFormat('HH:mm').format(message.createdAt.toLocal()),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: qTheme.textMuted,
                    fontSize: 10,
                  ),
                ),
                if (isProviderView)
                  Icon(
                    message.isRead ? LucideIcons.checkCheck : LucideIcons.check,
                    size: 13,
                    color: message.isRead ? AppColors.info : qTheme.textMuted,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _fmtPrice(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final qTheme = context.qTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: qTheme.textSecondary,
                ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}
