import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../chat/domain/chat_models.dart';
import '../../../chat/presentation/provider_consultation_chat_screen.dart';
import '../../../explore/domain/category_utils.dart';
import '../provider_dashboard_provider.dart';

/// Conversations inbox tab displaying active & converted customer consultations
/// and launching the reusable [ProviderConsultationChatScreen].
class ConversationsTab extends ConsumerWidget {
  const ConversationsTab({super.key});

  Future<void> _openChat(
    BuildContext context,
    WidgetRef ref,
    ConsultationModel c,
    ProviderDashboardState state,
  ) async {
    final provider = state.provider;
    await ProviderConsultationChatScreen.show(
      context,
      consultationId: c.id,
      customerName: c.customerName ?? 'عميل',
      customerPhone: c.customerPhone,
      providerId: provider?.id,
      providerName: provider?.name,
      providerCategory: provider?.category,
      isCarService: isCarServiceProvider(provider?.category),
    );
    if (context.mounted) {
      ref.read(providerDashboardProvider.notifier).refreshConsultations();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final state = ref.watch(providerDashboardProvider);
    final notifier = ref.read(providerDashboardProvider.notifier);
    final consultations = state.consultations;

    return RefreshIndicator(
      onRefresh: notifier.refreshConsultations,
      child: state.consultationsLoading && consultations.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : consultations.isEmpty
              ? ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 64),
                      child: Column(
                        children: [
                          Icon(
                            LucideIcons.messageSquare,
                            size: 44,
                            color: qTheme.textMuted,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'لا توجد محادثات حالياً',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: qTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: consultations.length +
                      (state.consultationsHasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= consultations.length) {
                      return Center(
                        child: TextButton.icon(
                          onPressed: state.consultationsLoading
                              ? null
                              : notifier.loadMoreConsultations,
                          icon: const Icon(LucideIcons.chevronDown, size: 16),
                          label: const Text('تحميل المزيد'),
                        ),
                      );
                    }

                    final c = consultations[index];
                    final converted = c.status == 'converted_to_order';

                    return Card(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        onTap: () => _openChat(context, ref, c, state),
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.success.withValues(alpha: 0.14),
                          child: const Icon(
                            LucideIcons.user,
                            color: AppColors.successDarkText,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.customerName ?? 'عميل #${c.customerId}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (converted
                                        ? AppColors.info
                                        : AppColors.success)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusPill,
                                ),
                              ),
                              child: Text(
                                converted ? 'تحولت لطلب' : 'نشطة',
                                style: TextStyle(
                                  color: converted
                                      ? AppColors.infoDarkText
                                      : AppColors.successDarkText,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            c.lastMessage ?? 'اضغط لفتح المحادثة والرد',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        trailing: c.unreadCount > 0
                            ? CircleAvatar(
                                radius: 12,
                                backgroundColor: AppColors.error,
                                child: Text(
                                  '${c.unreadCount}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              )
                            : const Icon(LucideIcons.chevronLeft, size: 18),
                      ),
                    );
                  },
                ),
    );
  }
}
