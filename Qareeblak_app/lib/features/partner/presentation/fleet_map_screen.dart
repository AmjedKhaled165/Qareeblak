import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_session_provider.dart';
import '../../../../core/auth/user_role.dart';
import 'widgets/drivers_map_widget.dart';

/// Full-screen Partner Fleet Map (`/partner/map`) matching
/// `src/app/partner/map/page.tsx`.
class FleetMapScreen extends ConsumerWidget {
  const FleetMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supervisorFilter = ref.watch(
      authSessionProvider.select(
        (s) => s.role == UserRole.partnerSupervisor ? s.userId : null,
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('خريطة أسطول التوصيل'),
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowRight),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: DriversMapWidget(
        supervisorFilterId: supervisorFilter,
      ),
    );
  }
}
