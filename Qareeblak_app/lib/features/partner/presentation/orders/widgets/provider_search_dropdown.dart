import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_spacing.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../explore/data/providers_repository.dart';
import '../../../../explore/domain/discovery_models.dart';

/// Debounced provider/store search picker backed by `ProvidersRepository.searchProviders`.
class ProviderSearchDropdown extends ConsumerStatefulWidget {
  const ProviderSearchDropdown({
    super.key,
    required this.onSelected,
    this.initialProviderId,
    this.initialProviderName,
    this.hintText = 'ابحث عن متجر أو مقدم خدمة...',
    this.debounceDuration = const Duration(milliseconds: 280),
  });

  final ValueChanged<ProviderSearchResult?> onSelected;
  final String? initialProviderId;
  final String? initialProviderName;
  final String hintText;
  final Duration debounceDuration;

  @override
  ConsumerState<ProviderSearchDropdown> createState() =>
      _ProviderSearchDropdownState();
}

class _ProviderSearchDropdownState
    extends ConsumerState<ProviderSearchDropdown> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  ProviderSearchResult? _selected;
  List<ProviderSearchResult> _results = const [];
  bool _isSearching = false;
  bool _showResults = false;

  @override
  void initState() {
    super.initState();
    final initName = widget.initialProviderName?.trim();
    if (initName != null && initName.isNotEmpty) {
      _selected = ProviderSearchResult(
        id: widget.initialProviderId ?? '',
        name: initName,
        category: '',
      );
      _controller.text = initName;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const [];
        _showResults = false;
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _showResults = true;
    });

    _debounce = Timer(widget.debounceDuration, () async {
      try {
        final repo = ref.read(providersRepositoryProvider);
        final hits = await repo.searchProviders(query: trimmed);
        if (!mounted) return;
        setState(() {
          _results = hits;
          _isSearching = false;
          _showResults = true;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _results = const [];
          _isSearching = false;
        });
      }
    });
  }

  void _selectProvider(ProviderSearchResult provider) {
    _debounce?.cancel();
    setState(() {
      _selected = provider;
      _controller.text = provider.name;
      _showResults = false;
      _results = const [];
    });
    widget.onSelected(provider);
  }

  void _clearSelection() {
    _debounce?.cancel();
    setState(() {
      _selected = null;
      _controller.clear();
      _results = const [];
      _showResults = false;
    });
    widget.onSelected(null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    if (_selected != null) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: AppColors.primaryLight.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: AppColors.primaryLight.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.store, size: 16, color: AppColors.primaryLight),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selected!.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_selected!.category.isNotEmpty)
                    Text(
                      _selected!.category,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: qTheme.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(LucideIcons.x, size: 16),
              tooltip: 'إزالة المتجر',
              visualDensity: VisualDensity.compact,
              onPressed: _clearSelection,
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          onChanged: _onQueryChanged,
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: const Icon(LucideIcons.search, size: 18),
            suffixIcon: _isSearching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : (_controller.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: _clearSelection,
                      )
                    : null),
            isDense: true,
          ),
        ),
        if (_showResults && (_results.isNotEmpty || !_isSearching))
          Container(
            margin: const EdgeInsets.only(top: AppSpacing.xxs),
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: qTheme.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: Material(
                color: theme.cardColor,
                child: _results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Text(
                          'لا توجد نتائج مطابقة',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _results.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: qTheme.cardBorder),
                        itemBuilder: (context, index) {
                          final item = _results[index];
                          return ListTile(
                            dense: true,
                            leading: const Icon(
                              LucideIcons.store,
                              size: 18,
                              color: AppColors.primaryLight,
                            ),
                            title: Text(
                              item.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: item.category.isNotEmpty
                                ? Text(item.category)
                                : null,
                            onTap: () => _selectProvider(item),
                          );
                        },
                      ),
              ),
            ),
          ),
      ],
    );
  }
}
