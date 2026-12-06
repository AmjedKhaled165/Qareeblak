import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';
import 'admin_user_details_sheet.dart';

/// Super Admin CRM & User Management Screen (`/admin/users/**`) matching
/// `src/components/admin/UserManager.tsx`.
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({
    super.key,
    required this.currentPath,
    this.pageTitle = 'إدارة المستخدمين (CRM)',
    this.initialRole = '',
    this.initialSearch = '',
    this.hideRoleTabs = false,
  });

  final String currentPath;
  final String pageTitle;
  final String initialRole;
  final String initialSearch;
  final bool hideRoleTabs;

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final _searchCtrl = TextEditingController();

  late String _roleFilter;
  bool? _bannedFilter; // null = الكل, false = نشط, true = محظور
  int _page = 1;
  int _totalPages = 1;
  int _totalUsers = 0;
  bool _isLoading = true;
  List<AdminUserModel> _users = const [];

  @override
  void initState() {
    super.initState();
    _roleFilter = widget.initialRole;
    _searchCtrl.text = widget.initialSearch;
    _loadUsers();
  }

  @override
  void didUpdateWidget(covariant AdminUsersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialRole != widget.initialRole ||
        oldWidget.initialSearch != widget.initialSearch) {
      _roleFilter = widget.initialRole;
      _searchCtrl.text = widget.initialSearch;
      _page = 1;
      _loadUsers();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(adminRepositoryProvider).getUsers(
            page: _page,
            type: _roleFilter.isEmpty ? null : _roleFilter,
            search: _searchCtrl.text.trim(),
            banned: _bannedFilter,
          );
      if (!mounted) return;
      setState(() {
        _users = res.users;
        _page = res.page;
        _totalPages = res.totalPages;
        _totalUsers = res.total;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return AdminShellScaffold(
      title: widget.pageTitle,
      currentPath: widget.currentPath,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadUsers,
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: TextField(
              controller: _searchCtrl,
              onSubmitted: (_) {
                _page = 1;
                _loadUsers();
              },
              decoration: InputDecoration(
                hintText: 'بحث بالاسم، البريد، أو رقم الهاتف...',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () {
                          _searchCtrl.clear();
                          _page = 1;
                          _loadUsers();
                        },
                      )
                    : null,
                isDense: true,
              ),
            ),
          ),

          // Role Filter Chips
          if (!widget.hideRoleTabs)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                itemCount: kAdminUserTypeLabels.length,
                separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
                itemBuilder: (_, idx) {
                  final entry = kAdminUserTypeLabels.entries.elementAt(idx);
                  return ChoiceChip(
                    label: Text(entry.value),
                    selected: _roleFilter == entry.key,
                    onSelected: (_) {
                      setState(() {
                        _roleFilter = entry.key;
                        _page = 1;
                      });
                      _loadUsers();
                    },
                  );
                },
              ),
            ),

          // Ban Status Chips
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                  child: ChoiceChip(
                    label: Text('الكل ($_totalUsers)'),
                    selected: _bannedFilter == null,
                    onSelected: (_) {
                      setState(() {
                        _bannedFilter = null;
                        _page = 1;
                      });
                      _loadUsers();
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                  child: ChoiceChip(
                    label: const Text('نشط'),
                    selected: _bannedFilter == false,
                    onSelected: (_) {
                      setState(() {
                        _bannedFilter = false;
                        _page = 1;
                      });
                      _loadUsers();
                    },
                  ),
                ),
                ChoiceChip(
                  label: const Text('محظور'),
                  selected: _bannedFilter == true,
                  onSelected: (_) {
                    setState(() {
                      _bannedFilter = true;
                      _page = 1;
                    });
                    _loadUsers();
                  },
                ),
              ],
            ),
          ),
          Divider(height: 1, color: qTheme.cardBorder),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _users.isEmpty
                    ? Center(
                        child: Text(
                          'لا يوجد مستخدمون مطابقون',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: qTheme.textMuted,
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadUsers,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: _users.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.xs),
                          itemBuilder: (context, idx) {
                            final user = _users[idx];
                            return Card(
                              child: ListTile(
                                onTap: () => AdminUserDetailsSheet.show(
                                  context,
                                  userId: user.id,
                                  initialUser: user,
                                  onUpdated: _loadUsers,
                                ),
                                leading: CircleAvatar(
                                  backgroundColor: (user.isBanned
                                          ? AppColors.error
                                          : AppColors.primaryLight)
                                      .withValues(alpha: 0.14),
                                  child: Icon(
                                    user.isBanned
                                        ? LucideIcons.ban
                                        : LucideIcons.user,
                                    size: 18,
                                    color: user.isBanned
                                        ? AppColors.error
                                        : AppColors.primaryLight,
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        user.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.violet
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(
                                          AppSpacing.radiusPill,
                                        ),
                                      ),
                                      child: Text(
                                        user.arabicRoleLabel,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: AppColors.violet,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  '${user.phone ?? user.email} • ${user.isBanned ? 'محظور' : 'نشط'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing:
                                    const Icon(LucideIcons.chevronLeft, size: 16),
                              ),
                            );
                          },
                        ),
                      ),
          ),

          // Pagination Bar
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(top: BorderSide(color: qTheme.cardBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                    ),
                    onPressed: _page > 1
                        ? () {
                            setState(() => _page -= 1);
                            _loadUsers();
                          }
                        : null,
                    icon: const Icon(LucideIcons.chevronRight, size: 16),
                    label: const Text('السابق'),
                  ),
                  Text(
                    'صفحة $_page من $_totalPages',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                    ),
                    onPressed: _page < _totalPages
                        ? () {
                            setState(() => _page += 1);
                            _loadUsers();
                          }
                        : null,
                    icon: const Icon(LucideIcons.chevronLeft, size: 16),
                    label: const Text('التالي'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
