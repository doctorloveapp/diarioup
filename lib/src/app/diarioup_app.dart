import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../presentation/design_system/diarioup_theme.dart';
import '../presentation/design_system/diarioup_tokens.dart';
import '../presentation/controllers/app_flow_controller.dart';
import '../presentation/l10n/app_copy.dart';
import '../presentation/providers/app_providers.dart';
import '../presentation/routing/app_router.dart';
import '../domain/profile/profile_customization.dart';
import '../presentation/providers/circular_providers.dart';
import '../domain/circulars/circular.dart';

final class DiarioUpApp extends ConsumerWidget {
  const DiarioUpApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(circularNotificationPayloadProvider, (previous, next) {
      final payload = next.asData?.value;
      if (payload?.startsWith('circular:') == true) {
        ref.read(pendingCircularPayloadProvider.notifier).state = payload;
      }
    });
    ref.listen(pendingCircularPayloadProvider, (previous, next) {
      if (next != null) unawaited(_openCircular(ref, next));
    });
    ref.listen(appFlowProvider, (previous, next) {
      final payload = ref.read(pendingCircularPayloadProvider);
      if (!next.isRestoring && payload != null && next.isAuthenticated) {
        unawaited(_openCircular(ref, payload));
      }
    });
    final router = ref.watch(appRouterProvider);
    final profileId = ref.watch(
      appFlowProvider.select((state) => state.activeProfile?.sourceProfileId),
    );
    final customization = profileId == null
        ? const ProfileCustomization()
        : ref.watch(profileCustomizationProvider(profileId)).asData?.value ??
              const ProfileCustomization();
    final primary = Color(
      customization.primaryColorValue ?? DiarioUpColors.indaco.toARGB32(),
    );
    final background = Color(
      customization.backgroundColorValue ?? DiarioUpColors.sfondo.toARGB32(),
    );
    final themeMode = switch (customization.themeMode) {
      DiaryThemeMode.system => ThemeMode.system,
      DiaryThemeMode.light => ThemeMode.light,
      DiaryThemeMode.dark => ThemeMode.dark,
    };
    return MaterialApp.router(
      title: AppCopy.appName,
      debugShowCheckedModeBanner: false,
      theme: DiarioUpTheme.light(
        primaryColor: primary,
        backgroundColor: background,
      ),
      darkTheme: DiarioUpTheme.dark(
        primaryColor: primary,
        backgroundColor: background,
      ),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: DiarioUpTheme.systemUiOverlayStyle(
            Theme.of(context).brightness,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }

  Future<void> _openCircular(WidgetRef ref, String payload) async {
    final profileId = ref.read(appFlowProvider).activeProfile?.sourceProfileId;
    if (profileId == null) return;
    final parts = payload.split(':');
    if (parts.length != 3 || parts[1] != circularHash(profileId)) {
      ref.read(pendingCircularPayloadProvider.notifier).state = null;
      return;
    }
    ref.read(pendingCircularPayloadProvider.notifier).state = null;
    try {
      final repository = await ref.read(circularRepositoryProvider.future);
      final circulars = await repository.watch(profileId).first;
      final circular = circulars
          .where((c) => circularHash(c.id) == parts[2])
          .firstOrNull;
      if (circular != null &&
          ref.read(appFlowProvider).activeProfile?.sourceProfileId ==
              profileId) {
        ref
            .read(appRouterProvider)
            .goNamed(
              'circular-detail',
              pathParameters: {'circularId': circular.id},
            );
      }
    } on Object {
      /* Never display content belonging to an inaccessible profile. */
    }
  }
}
