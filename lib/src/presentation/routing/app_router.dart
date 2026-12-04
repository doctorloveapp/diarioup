import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../controllers/app_flow_controller.dart';
import '../pages/dashboard_page.dart';
import '../pages/homework_detail_page.dart';
import '../pages/info_privacy_page.dart';
import '../pages/login_page.dart';
import '../pages/onboarding_page.dart';
import '../pages/privacy_notice_page.dart';
import '../pages/startup_page.dart';
import '../pages/circular_detail_page.dart';
import '../pages/circular_pdf_page.dart';

abstract final class AppRoutes {
  static const String startup = '/startup';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String dashboard = '/dashboard';
  static const String homeworkDetailName = 'homework-detail';
  static const String infoPrivacyName = 'info-privacy';
  static const String privacyName = 'privacy-notice';
}

final class _RouterRefresh extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerRefreshProvider = Provider<_RouterRefresh>((Ref ref) {
  final refresh = _RouterRefresh();
  ref.listen<AppFlowState>(
    appFlowProvider,
    (AppFlowState? previous, AppFlowState next) => refresh.refresh(),
  );
  ref.onDispose(refresh.dispose);
  return refresh;
});

final appRouterProvider = Provider<GoRouter>((Ref ref) {
  final refresh = ref.watch(routerRefreshProvider);
  final router = GoRouter(
    initialLocation: AppRoutes.startup,
    refreshListenable: refresh,
    redirect: (context, state) {
      final flow = ref.read(appFlowProvider);
      final path = state.uri.path;
      if (flow.isRestoring) {
        return path == AppRoutes.startup ? null : AppRoutes.startup;
      }
      if (path == AppRoutes.startup) {
        if (flow.isAuthenticated) return AppRoutes.dashboard;
        return flow.onboardingCompleted
            ? AppRoutes.login
            : AppRoutes.onboarding;
      }
      if (!flow.onboardingCompleted && path != AppRoutes.onboarding) {
        return AppRoutes.onboarding;
      }
      if (flow.onboardingCompleted &&
          !flow.isAuthenticated &&
          path != AppRoutes.login) {
        return AppRoutes.login;
      }
      if (flow.isAuthenticated && !path.startsWith(AppRoutes.dashboard)) {
        return AppRoutes.dashboard;
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.startup,
        builder: (context, state) => const StartupPage(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.dashboard,
        builder: (context, state) => const DashboardPage(),
        routes: <RouteBase>[
          GoRoute(
            path: 'circular/:circularId',
            name: 'circular-detail',
            builder: (context, state) => CircularDetailPage(
              profileId: ref
                  .read(appFlowProvider)
                  .activeProfile!
                  .sourceProfileId,
              circularId: state.pathParameters['circularId']!,
            ),
            routes: [
              GoRoute(
                path: 'allegato/:attachmentId',
                name: 'circular-attachment',
                builder: (context, state) => CircularAttachmentPage(
                  profileId: ref
                      .read(appFlowProvider)
                      .activeProfile!
                      .sourceProfileId,
                  circularId: state.pathParameters['circularId']!,
                  attachmentId: state.pathParameters['attachmentId']!,
                  initialPage:
                      int.tryParse(state.uri.queryParameters['page'] ?? '') ??
                      1,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'homework/:homeworkId',
            name: AppRoutes.homeworkDetailName,
            builder: (context, state) => HomeworkDetailPage(
              homeworkId: state.pathParameters['homeworkId']!,
            ),
          ),
          GoRoute(
            path: 'info',
            name: AppRoutes.infoPrivacyName,
            builder: (context, state) {
              final profile = ref.read(appFlowProvider).activeProfile!;
              return InfoPrivacyPage(profileId: profile.sourceProfileId);
            },
            routes: <RouteBase>[
              GoRoute(
                path: 'privacy',
                name: AppRoutes.privacyName,
                builder: (context, state) => const PrivacyNoticePage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
