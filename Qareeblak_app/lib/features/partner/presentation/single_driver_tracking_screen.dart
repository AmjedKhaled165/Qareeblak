import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/env_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/theme/app_theme.dart';
import '../data/partner_repository.dart';
import '../domain/partner_models.dart';

/// Single Driver live GPS tracking & KPI details screen (`/partner/tracking/:id`)
/// matching `src/app/partner/tracking/[id]/page.tsx`.
class SingleDriverTrackingScreen extends ConsumerStatefulWidget {
  const SingleDriverTrackingScreen({
    super.key,
    required this.driverId,
    this.initialDriverName,
  });

  final String driverId;
  final String? initialDriverName;

  @override
  ConsumerState<SingleDriverTrackingScreen> createState() =>
      _SingleDriverTrackingScreenState();
}

class _SingleDriverTrackingScreenState
    extends ConsumerState<SingleDriverTrackingScreen> {
  final _mapCtrl = MapController();
  SocketService? _socket;

  HalanUserModel? _driver;
  List<HalanOrderModel> _orders = const [];
  DriverLocationUpdate? _liveLocation;
  bool _isFollowing = true;
  bool _isLoading = true;
  String? _loadError;
  String _viewMode = 'map'; // 'map' | 'details'

  @override
  void initState() {
    super.initState();
    _initTracking();
  }

  Future<void> _initTracking() async {
    _socket = ref.read(socketServiceProvider);
    _socket?.joinDriverTracking(widget.driverId);
    _socket?.on('updateLocation', _onLocation);
    _socket?.on('driver-location', _onLocation);

    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    final repo = ref.read(partnerRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getUserById(widget.driverId),
        repo.getOrders(courierId: widget.driverId),
      ]);
      if (!mounted) return;
      setState(() {
        _driver = results[0] as HalanUserModel?;
        _orders = results[1] as List<HalanOrderModel>;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadError = 'تعذر تحميل بيانات المندوب وطلباته. اضغط تحديث لإعادة المحاولة.';
          _isLoading = false;
        });
      }
    }
  }

  void _onLocation(dynamic raw) {
    if (!mounted) return;
    final parsed = DriverLocationUpdate.tryFromSocketMap(raw);
    if (parsed == null) return;
    final matchesWidgetId = parsed.matchesDriverId(widget.driverId);
    final matchesLoadedId =
        _driver != null && parsed.matchesDriverId(_driver!.id);
    if (!matchesWidgetId && !matchesLoadedId) return;

    setState(() => _liveLocation = parsed);
    if (_isFollowing) {
      try {
        _mapCtrl.move(parsed.point, 15.8);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _socket?.leaveDriverTracking(widget.driverId);
    _socket?.off('updateLocation', _onLocation);
    _socket?.off('driver-location', _onLocation);
    _mapCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final displayName =
        _driver?.name ?? widget.initialDriverName ?? 'مندوب #${widget.driverId}';

    final delivered = _orders.where((o) => o.isDelivered).toList();
    final earnings =
        delivered.fold<double>(0, (sum, o) => sum + o.deliveryFee);

    return Scaffold(
      appBar: AppBar(
        title: Text(displayName),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _initTracking,
            icon: const Icon(LucideIcons.refreshCw, size: 19),
          ),
        ],
      ),
      body: Column(
        children: [
          // Toggle bar
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'map',
                  label: Text('الخريطة المباشرة'),
                  icon: Icon(LucideIcons.map, size: 16),
                ),
                ButtonSegment(
                  value: 'details',
                  label: Text('الإحصائيات والبيانات'),
                  icon: Icon(LucideIcons.barChart3, size: 16),
                ),
              ],
              selected: {_viewMode},
              onSelectionChanged: (sel) =>
                  setState(() => _viewMode = sel.first),
            ),
          ),

          if (_loadError != null)
            MaterialBanner(
              content: Text(_loadError!),
              actions: [
                TextButton(
                  onPressed: _initTracking,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _viewMode == 'map'
                    ? _buildMapView(theme, qTheme, displayName)
                    : _buildDetailsView(
                        theme,
                        qTheme,
                        displayName,
                        delivered.length,
                        earnings,
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapView(
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    String displayName,
  ) {
    final center = _liveLocation?.point ?? EnvConfig.newAssiutCenter;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapCtrl,
          options: MapOptions(
            initialCenter: center,
            initialZoom: 15.0,
            onPositionChanged: (_, hasGesture) {
              if (hasGesture && _isFollowing) {
                setState(() => _isFollowing = false);
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: EnvConfig.osmTileUrl,
              userAgentPackageName: EnvConfig.osmUserAgentPackageName,
            ),
            MarkerLayer(
              markers: [
                if (_liveLocation != null)
                  Marker(
                    point: _liveLocation!.point,
                    width: 48,
                    height: 48,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.secondary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                      child: const Icon(
                        LucideIcons.bike,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        PositionedDirectional(
          top: AppSpacing.sm,
          end: AppSpacing.sm,
          child: FilterChip(
            selected: _isFollowing,
            label: Text(_isFollowing ? 'المتابعة مفعلة' : 'إعادة التتبع'),
            avatar: const Icon(LucideIcons.navigation, size: 15),
            onSelected: (v) {
              setState(() => _isFollowing = v);
              if (v && _liveLocation != null) {
                _mapCtrl.move(_liveLocation!.point, 15.8);
              }
            },
          ),
        ),

        PositionedDirectional(
          start: AppSpacing.md,
          end: AppSpacing.md,
          bottom: AppSpacing.md,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor:
                        (_liveLocation != null
                                ? AppColors.success
                                : AppColors.warning)
                            .withValues(alpha: 0.14),
                    child: Icon(
                      LucideIcons.mapPin,
                      color: _liveLocation != null
                          ? AppColors.successDarkText
                          : AppColors.warningDarkText,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (_loadError != null)
            MaterialBanner(
              content: Text(_loadError!),
              actions: [
                TextButton(
                  onPressed: _initTracking,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),

          Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          _liveLocation != null
                              ? 'آخر إشارة: ${DateFormat('HH:mm:ss').format(_liveLocation!.timestamp.toLocal())} • السرعة ${(_liveLocation!.speed * 3.6).toStringAsFixed(0)} كم/س'
                              : 'بانتظار إشارة GPS من المندوب...',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsView(
    ThemeData theme,
    QareeblakThemeExtension qTheme,
    String displayName,
    int deliveredCount,
    double earnings,
  ) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'الحالة: ${_driver?.courierStatus ?? 'متاح'}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.successDarkText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_driver?.phone != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(LucideIcons.phone, size: 15),
                      const SizedBox(width: 6),
                      Text(_driver!.phone!),
                    ],
                  ),
                ],
                if (_driver?.cashNumber != null) ...[
                  const SizedBox(height: 4),
                  Text('محفظة كاش: ${_driver!.cashNumber!}'),
                ],
                if (_driver?.instapayAccount != null) ...[
                  const SizedBox(height: 4),
                  Text('إنستاباي: ${_driver!.instapayAccount!}'),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            if (_loadError != null)
            MaterialBanner(
              content: Text(_loadError!),
              actions: [
                TextButton(
                  onPressed: _initTracking,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),

          Expanded(
              child: _StatTile(
                label: 'إجمالي الطلبات',
                value: '${_orders.length}',
                accent: AppColors.primaryLight,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            if (_loadError != null)
            MaterialBanner(
              content: Text(_loadError!),
              actions: [
                TextButton(
                  onPressed: _initTracking,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),

          Expanded(
              child: _StatTile(
                label: 'تم توصيلها',
                value: '$deliveredCount',
                accent: AppColors.successDarkText,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _StatTile(
          label: 'إجمالي رسوم التوصيل',
          value: '${earnings.toStringAsFixed(0)} ج.م',
          accent: AppColors.secondary,
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: qTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
