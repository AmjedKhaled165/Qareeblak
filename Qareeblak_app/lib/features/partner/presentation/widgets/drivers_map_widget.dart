import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/env_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/network/socket_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/partner_repository.dart';
import '../../domain/partner_models.dart';

/// Reusable live OpenStreetMap fleet map widget centered on New Assiut
/// matching `src/components/partner/drivers-map.tsx`.
class DriversMapWidget extends ConsumerStatefulWidget {
  const DriversMapWidget({
    super.key,
    this.supervisorFilterId,
    this.showHeaderBanner = true,
  });

  final String? supervisorFilterId;
  final bool showHeaderBanner;

  @override
  ConsumerState<DriversMapWidget> createState() => _DriversMapWidgetState();
}

class _DriversMapWidgetState extends ConsumerState<DriversMapWidget> {
  final _mapCtrl = MapController();
  SocketService? _socket;

  final Map<String, HalanUserModel> _allowedCouriers = {};
  final Map<String, DriverLocationUpdate> _liveLocations = {};
  DriverLocationUpdate? _selectedDriver;
  bool _isLoading = true;
  bool _allowedCouriersLoadFailed = false;

  @override
  void initState() {
    super.initState();
    _initMapFeed();
  }

  Future<void> _initMapFeed() async {
    _socket = ref.read(socketServiceProvider);
    _socket?.joinManagersFleet();

    _socket?.on('updateLocation', _onLocationUpdate);
    _socket?.on('driver-location', _onLocationUpdate);
    _socket?.on('driver-status-changed', _onDriverStatusChanged);
    _socket?.on('driver-courier-status-changed', _onCourierStatusChanged);
    _socket?.on('driver-offline', _onDriverOffline);

    if (mounted) {
      setState(() {
        _isLoading = true;
        _allowedCouriersLoadFailed = false;
      });
    }
    try {
      final users = await ref.read(partnerRepositoryProvider).getUsers(
            role: 'courier',
            supervisorId: widget.supervisorFilterId,
          );
      if (!mounted) return;
      setState(() {
        _allowedCouriers.clear();
        for (final u in users) {
          _allowedCouriers[u.id] = u;
        }
        _allowedCouriersLoadFailed = false;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _allowedCouriersLoadFailed = true;
          _isLoading = false;
        });
      }
    }
  }

  String? _findAllowedCourierKey(String? rawId, [String? altId]) {
    if (rawId != null && _allowedCouriers.containsKey(rawId)) return rawId;
    if (altId != null && _allowedCouriers.containsKey(altId)) return altId;
    return null;
  }

  void _onLocationUpdate(dynamic raw) {
    if (!mounted) return;
    final update = DriverLocationUpdate.tryFromSocketMap(raw);
    if (update == null) return;

    final matchedAllowedKey =
        _findAllowedCourierKey(update.driverId, update.encodedDriverId);

    // Security fail-closed: when scoped to a supervisor, block all updates
    // unless assigned couriers loaded successfully and match update.driverId/encodedDriverId.
    if (widget.supervisorFilterId != null) {
      if (_isLoading ||
          _allowedCouriersLoadFailed ||
          matchedAllowedKey == null) {
        return;
      }
    } else if (_allowedCouriers.isNotEmpty && matchedAllowedKey == null) {
      return;
    }

    final canonicalKey = matchedAllowedKey ?? update.driverId;
    final knownUser = _allowedCouriers[canonicalKey];
    final enriched = update.copyWith(
      name: (update.name != null && update.name!.isNotEmpty)
          ? update.name
          : knownUser?.name,
      courierStatus: update.courierStatus ?? knownUser?.courierStatus,
    );

    setState(() {
      _liveLocations[canonicalKey] = enriched;
      if (_selectedDriver?.driverId == update.driverId ||
          _selectedDriver?.driverId == canonicalKey) {
        _selectedDriver = enriched;
      }
    });
  }

  void _onDriverStatusChanged(dynamic raw) {
    if (!mounted || raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    final driverId = (map['driverId'] ?? '').toString();
    final encodedDriverId = map['encodedDriverId']?.toString();
    if (driverId.isEmpty && (encodedDriverId == null || encodedDriverId.isEmpty)) {
      return;
    }

    final status = map['status']?.toString();
    if (status == 'offline' || map['isAvailable'] == false) {
      final canonicalKey = _findAllowedCourierKey(driverId, encodedDriverId) ??
          (driverId.isNotEmpty ? driverId : encodedDriverId!);
      setState(() {
        _liveLocations.remove(driverId);
        if (encodedDriverId != null) _liveLocations.remove(encodedDriverId);
        _liveLocations.remove(canonicalKey);
        if (_selectedDriver != null &&
            (_selectedDriver!.matchesDriverId(driverId) ||
                (encodedDriverId != null &&
                    _selectedDriver!.matchesDriverId(encodedDriverId)))) {
          _selectedDriver = null;
        }
      });
    }
  }

  void _onCourierStatusChanged(dynamic raw) {
    if (!mounted || raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    final driverId = (map['driverId'] ?? '').toString();
    final encodedDriverId = map['encodedDriverId']?.toString();
    final courierStatus = map['courierStatus']?.toString();
    if ((driverId.isEmpty &&
            (encodedDriverId == null || encodedDriverId.isEmpty)) ||
        courierStatus == null) {
      return;
    }

    final canonicalKey = _findAllowedCourierKey(driverId, encodedDriverId) ??
        (driverId.isNotEmpty ? driverId : encodedDriverId!);
    setState(() {
      final user = _allowedCouriers[canonicalKey];
      if (user != null) {
        _allowedCouriers[canonicalKey] =
            user.copyWith(courierStatus: courierStatus);
      }
      final loc = _liveLocations[canonicalKey] ?? _liveLocations[driverId];
      if (loc != null) {
        _liveLocations[canonicalKey] =
            loc.copyWith(courierStatus: courierStatus);
      }
    });
  }

  void _onDriverOffline(dynamic raw) {
    if (!mounted) return;
    final driverId = raw is Map
        ? (raw['driverId'] ?? raw['courierId'] ?? '').toString()
        : raw?.toString() ?? '';
    final encodedDriverId = raw is Map ? raw['encodedDriverId']?.toString() : null;
    if (driverId.isEmpty && (encodedDriverId == null || encodedDriverId.isEmpty)) {
      return;
    }
    final canonicalKey = _findAllowedCourierKey(driverId, encodedDriverId) ??
        (driverId.isNotEmpty ? driverId : encodedDriverId!);
    setState(() {
      _liveLocations.remove(driverId);
      if (encodedDriverId != null) _liveLocations.remove(encodedDriverId);
      _liveLocations.remove(canonicalKey);
      if (_selectedDriver != null &&
          (_selectedDriver!.matchesDriverId(driverId) ||
              (encodedDriverId != null &&
                  _selectedDriver!.matchesDriverId(encodedDriverId)))) {
        _selectedDriver = null;
      }
    });
  }

  @override
  void dispose() {
    _socket?.leaveManagersFleet();
    _socket?.off('updateLocation', _onLocationUpdate);
    _socket?.off('driver-location', _onLocationUpdate);
    _socket?.off('driver-status-changed', _onDriverStatusChanged);
    _socket?.off('driver-courier-status-changed', _onCourierStatusChanged);
    _socket?.off('driver-offline', _onDriverOffline);
    _mapCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final activeList = _liveLocations.values.toList();

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapCtrl,
          options: MapOptions(
            initialCenter: activeList.isNotEmpty
                ? activeList.first.point
                : EnvConfig.newAssiutCenter,
            initialZoom: 14.2,
            onTap: (_, _) => setState(() => _selectedDriver = null),
          ),
          children: [
            TileLayer(
              urlTemplate: EnvConfig.osmTileUrl,
              userAgentPackageName: EnvConfig.osmUserAgentPackageName,
            ),
            MarkerLayer(
              markers: activeList.map((driver) {
                final selected = _selectedDriver?.driverId == driver.driverId;
                final label = driver.name?.isNotEmpty == true
                    ? driver.name!
                    : 'مندوب #${driver.driverId}';
                return Marker(
                  point: driver.point,
                  width: 112,
                  height: 64,
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedDriver = driver),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryLight
                                : AppColors.secondary,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryLight
                                : AppColors.success,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            LucideIcons.bike,
                            size: 15,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),

        if (widget.showHeaderBanner)
          PositionedDirectional(
            top: AppSpacing.sm,
            start: AppSpacing.sm,
            end: AppSpacing.sm,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: theme.cardColor.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(color: qTheme.cardBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.radio,
                    color: AppColors.successDarkText,
                    size: 16,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      _isLoading
                          ? 'جاري تحميل المناديب...'
                          : 'المناديب النشطون على الخريطة: ${activeList.length} من ${_allowedCouriers.length}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'توسيط الخريطة',
                    onPressed: () {
                      _mapCtrl.move(
                        activeList.isNotEmpty
                            ? activeList.first.point
                            : EnvConfig.newAssiutCenter,
                        14.2,
                      );
                    },
                    icon: const Icon(LucideIcons.locateFixed, size: 18),
                  ),
                ],
              ),
            ),
          ),

        if (_allowedCouriersLoadFailed)
          PositionedDirectional(
            top: AppSpacing.sm,
            start: AppSpacing.sm,
            end: AppSpacing.sm,
            child: Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.triangleAlert,
                      size: 16,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'تعذر تحميل قائمة المناديب المصرح بهم.',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _initMapFeed,
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        if (_selectedDriver != null)
          PositionedDirectional(
            start: AppSpacing.md,
            end: AppSpacing.md,
            bottom: AppSpacing.md,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppColors.secondary,
                          child: Icon(
                            LucideIcons.bike,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedDriver!.name ??
                                    'مندوب #${_selectedDriver!.driverId}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'الحالة: ${_selectedDriver!.courierStatus ?? 'متاح'} • آخر تحديث ${DateFormat('HH:mm').format(_selectedDriver!.timestamp.toLocal())}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: qTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () =>
                              setState(() => _selectedDriver = null),
                          icon: const Icon(LucideIcons.x, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 42),
                      ),
                      onPressed: () {
                        final d = _selectedDriver!;
                        final encodedName = Uri.encodeComponent(
                          d.name ?? 'مندوب',
                        );
                        context.push(
                          '/partner/tracking/${Uri.encodeComponent(d.driverId)}?name=$encodedName',
                        );
                      },
                      icon: const Icon(LucideIcons.navigation, size: 16),
                      label: const Text('تتبع المندوب والتفاصيل'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Modal bottom sheet showing live fleet tracking from Owner Dashboard.
class OwnerMapModal extends StatelessWidget {
  const OwnerMapModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.9,
        child: OwnerMapModal(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.mapPin, color: AppColors.secondary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'خريطة المناديب المباشرة',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
          ),
          const Expanded(child: DriversMapWidget()),
        ],
      ),
    );
  }
}
