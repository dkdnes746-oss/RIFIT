import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'onboarding/components.dart';
import 'onboarding/data.dart';
import 'onboarding/experience.dart';
import 'onboarding/intro.dart';

void main() => runApp(const RifitOnboardingPreview());

class RifitOnboardingPreview extends StatefulWidget {
  const RifitOnboardingPreview({super.key});

  @override
  State<RifitOnboardingPreview> createState() => _RifitOnboardingPreviewState();
}

class _RifitOnboardingPreviewState extends State<RifitOnboardingPreview> {
  late final _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const IntroView()),
      GoRoute(
        path: '/sample',
        builder: (context, state) {
          final query = state.uri.queryParameters;
          return ExperienceView(
            role: query['role'] == Role.vendor.name ? Role.vendor : Role.buyer,
            sector: findOption(Sector.values, query['sector']),
            contract: findOption(Contract.values, query['contract']),
          );
        },
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: '리핏 | 아웃소싱 비교와 입찰 준비',
    debugShowCheckedModeBanner: false,
    theme: onboardingTheme(),
    routerConfig: _router,
  );
}
