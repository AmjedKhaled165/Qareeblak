import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/env_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/router/app_routes.dart';
import '../../data/admin_repository.dart';
import '../../domain/admin_models.dart';
import '../shell/admin_shell_scaffold.dart';

/// Super Admin Geographic Zones & Service Area Preview (`/admin/zones`).
class AdminZonesScreen extends ConsumerStatefulWidget {
  const AdminZonesScreen({super.key});

  @override
  ConsumerState<AdminZonesScreen> createState() => _AdminZonesScreenState();
}

class _AdminZonesScreenState extends ConsumerState<AdminZonesScreen> {
  bool _isLoading = true;
  bool _isUnsupported = false;
  List<AdminZoneModel> _zones = const [];

  @override
  void initState() {
    super.initState();
    _loadZones();
  }

  Future<void> _loadZones() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(adminRepositoryProvider).getZones();
      if (!mounted) return;
      final list = res.zones.isNotEmpty
          ? res.zones
          : [
              AdminZoneModel(
                id: 'new-assiut',
                name: 'أسيوط الجديدة (النطاق التشغيلي)',
                centerLat: EnvConfig.newAssiutCenter.latitude,
                centerLng: EnvConfig.newAssiutCenter.longitude,
                radiusKm: 6.5,
                deliveryFee: 20,
              ),
            ];
      setState(() {
        _zones = list;
        _isUnsupported = res.isUnsupported;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sw = EnvConfig.newAssiutSouthWest;
    final ne = EnvConfig.newAssiutNorthEast;

    return AdminShellScaffold(
      title: 'التحكم الجغرافي والمناطق',
      currentPath: AppRoutes.adminZones,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          icon: const Icon(LucideIcons.refreshCw),
          onPressed: _loadZones,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                if (_isUnsupported)
                  Container(
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: const Text(
                      'نقطة إدارة المناطق (/admin/zones) غير مفعلة حالياً؛ يتم عرض النطاق التشغيلي الافتراضي لأسيوط الجديدة.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                SizedBox(
                  height: 260,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    child: FlutterMap(
                      options: const MapOptions(
                        initialCenter: EnvConfig.newAssiutCenter,
                        initialZoom: 13.0,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: EnvConfig.osmTileUrl,
                          userAgentPackageName:
                              EnvConfig.osmUserAgentPackageName,
                        ),
                        PolygonLayer(
                          polygons: [
                            Polygon(
                              points: [
                                LatLng(sw.latitude, sw.longitude),
                                LatLng(ne.latitude, sw.longitude),
                                LatLng(ne.latitude, ne.longitude),
                                LatLng(sw.latitude, ne.longitude),
                              ],
                              color:
                                  AppColors.primaryLight.withValues(alpha: 0.16),
                              borderColor: AppColors.primaryLight,
                              borderStrokeWidth: 2,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ..._zones.map(
                  (z) => Card(
                    child: ListTile(
                      leading: const Icon(
                        LucideIcons.mapPin,
                        color: AppColors.primaryLight,
                      ),
                      title: Text(
                        z.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        'نصف القطر: ${z.radiusKm.toStringAsFixed(1)} كم • التوصيل الأساسي: ${z.deliveryFee.toStringAsFixed(0)} ج.م',
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (z.isActive
                                  ? AppColors.success
                                  : AppColors.warning)
                              .withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusPill),
                        ),
                        child: Text(
                          z.isActive ? 'نشط' : 'متوقف',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                            color: z.isActive
                                ? AppColors.successDarkText
                                : AppColors.warningDarkText,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
