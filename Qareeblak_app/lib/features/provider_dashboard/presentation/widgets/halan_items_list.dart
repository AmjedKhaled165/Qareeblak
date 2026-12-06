import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../data/provider_dashboard_repository.dart';
import '../../domain/provider_dashboard_models.dart';

/// Displays live Halan delivery items fetched for a booking when linked via [halanOrderId],
/// falling back cleanly to [fallbackItems] or [fallbackText].
class HalanItemsList extends ConsumerStatefulWidget {
  const HalanItemsList({
    super.key,
    this.halanOrderId,
    required this.bookingId,
    this.fallbackItems = const [],
    this.fallbackText = '',
  });

  final String? halanOrderId;
  final String bookingId;
  final List<HalanOrderItem> fallbackItems;
  final String fallbackText;

  @override
  ConsumerState<HalanItemsList> createState() => _HalanItemsListState();
}

class _HalanItemsListState extends ConsumerState<HalanItemsList> {
  List<HalanOrderItem>? _liveItems;

  @override
  void initState() {
    super.initState();
    if (widget.halanOrderId != null && widget.halanOrderId!.isNotEmpty) {
      Future.microtask(_load);
    }
  }

  Future<void> _load() async {
    final items = await ref
        .read(providerDashboardRepositoryProvider)
        .fetchLiveHalanItems(
          halanOrderId: widget.halanOrderId,
          bookingId: widget.bookingId,
        );
    if (mounted && items.isNotEmpty) {
      setState(() => _liveItems = items);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items =
        (_liveItems != null && _liveItems!.isNotEmpty)
            ? _liveItems!
            : widget.fallbackItems;

    if (items.isEmpty) {
      if (widget.fallbackText.trim().isEmpty) return const SizedBox.shrink();
      return Text(
        widget.fallbackText,
        style: theme.textTheme.bodySmall,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: items
          .map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '${item.name} ×${item.quantity}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (item.freeQuantity > 0)
                    Container(
                      margin: const EdgeInsetsDirectional.only(end: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '+ ${item.freeQuantity} هدية',
                        style: const TextStyle(
                          color: AppColors.successDarkText,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  if (item.price > 0)
                    Text(
                      '${item.lineTotal == item.lineTotal.roundToDouble() ? item.lineTotal.toInt() : item.lineTotal.toStringAsFixed(2)} ج.م',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}
