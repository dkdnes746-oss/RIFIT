import 'package:catdog/psig_palette.dart';
import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'firebase/firebase_setup.dart';
import 'psig_daily_care.dart';
import 'psig_store.dart';
import 'screens/advice.dart';
import 'screens/birthday.dart';
import 'screens/birthday_ad_admin.dart';
import 'screens/care_pass.dart';
import 'screens/shared_care.dart';
import 'screens/ai_camera.dart';
import 'screens/health.dart';
import 'screens/health_trends.dart';
import 'screens/home.dart';
import 'screens/hospitals.dart';
import 'screens/phone_entry.dart';
import 'screens/records.dart';
import 'screens/shop.dart';

const _demoOnStart = bool.fromEnvironment('PSIG_DEMO_ON_START');
const _appCheck = bool.fromEnvironment('PSIG_APP_CHECK', defaultValue: true);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CatDogApp(firebaseSetup: _firebase(), startInPreview: _demoOnStart));
}

Future<FirebaseSetupStatus> _firebase() async {
  final status = await configureFirebase(
    options: firebaseOptionsFromEnvironment(),
    platform: defaultTargetPlatform,
  );
  if (status == FirebaseSetupStatus.ready && _appCheck) {
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: const AndroidPlayIntegrityProvider(),
        providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
      );
    } catch (_) {
      return FirebaseSetupStatus.failed;
    }
  }
  return status;
}

class CatDogApp extends StatelessWidget {
  const CatDogApp({
    required this.firebaseSetup,
    this.startInPreview = false,
    super.key,
  });

  final Future<FirebaseSetupStatus> firebaseSetup;
  final bool startInPreview;

  @override
  Widget build(BuildContext context) {
    const scheme = ColorScheme.light(
      primary: psigPlum,
      onPrimary: psigWhite,
      primaryContainer: psigPlum,
      onPrimaryContainer: psigWhite,
      secondary: psigPlum,
      onSecondary: psigWhite,
      secondaryContainer: psigPlum,
      onSecondaryContainer: psigWhite,
      tertiary: psigBlackberry,
      onTertiary: psigWhite,
      tertiaryContainer: psigWhite,
      onTertiaryContainer: psigBlackberry,
      error: psigBlackberry,
      onError: psigWhite,
      errorContainer: psigWhite,
      onErrorContainer: psigBlackberry,
      surface: psigWhite,
      onSurface: psigBlackberry,
      surfaceDim: psigWhite,
      surfaceBright: psigWhite,
      surfaceContainerLowest: psigWhite,
      surfaceContainerLow: psigWhite,
      surfaceContainer: psigWhite,
      surfaceContainerHigh: psigWhite,
      surfaceContainerHighest: psigWhite,
      onSurfaceVariant: psigBlackberry,
      outline: psigBlackberry,
      outlineVariant: psigPlum,
      inverseSurface: psigBlackberry,
      onInverseSurface: psigWhite,
      inversePrimary: psigWhite,
      shadow: psigBlackberry,
      scrim: psigBlackberry,
      surfaceTint: Colors.transparent,
    );
    return MaterialApp(
      title: 'PSIG',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        brightness: Brightness.light,
        fontFamily: 'NotoSansKR',
        scaffoldBackgroundColor: psigWhite,
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: psigBlackberry,
          indicatorColor: psigLavender,
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? psigPlum
                  : psigWhite,
            ),
          ),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.selected)
                  ? psigLavender
                  : psigWhite,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
      ),
      home: FutureBuilder(
        future: firebaseSetup,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: SafeArea(child: Center(child: CircularProgressIndicator())),
            );
          }
          return _Gate(
            available: snapshot.data == FirebaseSetupStatus.ready,
            startInPreview: startInPreview,
          );
        },
      ),
    );
  }
}

class _Gate extends StatefulWidget {
  const _Gate({required this.available, required this.startInPreview});

  final bool available, startInPreview;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  PsigStore? _demoStore;
  final _guest = PsigStore.guest();
  bool _preview = false;

  @override
  void initState() {
    super.initState();
    _preview = widget.startInPreview;
  }

  PsigStore get _demo => _demoStore ??= PsigStore.demo();

  @override
  void dispose() {
    _demoStore?.dispose();
    _guest.dispose();
    super.dispose();
  }

  void _openHospitals() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('동물병원 찾기')),
          body: PsigHospitals(store: _guest, mapOnly: true),
        ),
      ),
    );
  }

  Widget _entry() => PsigPhoneEntry(
    available: widget.available,
    onPreview: () => setState(() => _preview = true),
    onEmergency: () =>
        showPsigUrgentGuidance(context, onHospitals: _openHospitals),
    onHospitals: _openHospitals,
  );

  @override
  Widget build(BuildContext context) {
    if (_preview) {
      return PsigWorkspace(
        store: _demo,
        onExit: () async => setState(() => _preview = false),
      );
    }
    if (!widget.available) return _entry();
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) return _entry();
        return _LiveWorkspace(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

class _LiveWorkspace extends StatefulWidget {
  const _LiveWorkspace({required this.uid, super.key});

  final String uid;

  @override
  State<_LiveWorkspace> createState() => _LiveWorkspaceState();
}

class _LiveWorkspaceState extends State<_LiveWorkspace>
    with WidgetsBindingObserver {
  late final PsigStore _store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store = PsigStore.live(widget.uid);
    unawaited(_store.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_store.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PsigWorkspace(
    store: _store,
    onExit: () async {
      await _store.clearLocal();
      await FirebaseAuth.instance.signOut();
    },
  );
}

class PsigWorkspace extends StatefulWidget {
  const PsigWorkspace({required this.store, required this.onExit, super.key});

  final PsigStore store;
  final Future<void> Function() onExit;

  @override
  State<PsigWorkspace> createState() => _PsigWorkspaceState();
}

class _PsigWorkspaceState extends State<PsigWorkspace> {
  int _tab = 0;
  int _message = 0;
  bool _birthdayOpen = false;
  late PsigDailyCare _care;
  PsigStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _care = PsigDailyCare(store, onBirthdayOpened: _birthdayFromAlert);
    store.addListener(_purchaseNotice);
  }

  @override
  void didUpdateWidget(covariant PsigWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != store) {
      oldWidget.store.removeListener(_purchaseNotice);
      _care.dispose();
      _care = PsigDailyCare(store, onBirthdayOpened: _birthdayFromAlert);
      store.addListener(_purchaseNotice);
      _message = store.purchaseNoticeVersion;
      _tab = 0;
    }
  }

  @override
  void dispose() {
    store.removeListener(_purchaseNotice);
    _care.dispose();
    super.dispose();
  }

  void _purchaseNotice() {
    if (!mounted || store.purchaseNoticeVersion == _message) return;
    _message = store.purchaseNoticeVersion;
    final message = store.purchaseNotice;
    if (message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(message)));
        }
      });
    }
  }

  void _select(int index) => setState(() => _tab = index);

  void _birthdayFromAlert(String petId) {
    if (!mounted || !store.pets.any((pet) => pet['id'] == petId)) return;
    store.selectPet(petId);
    unawaited(_birthday());
  }

  Future<void> _birthday() async {
    if (_birthdayOpen) return;
    _birthdayOpen = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PsigBirthdays(
            store: store,
            onManageAds: () =>
                _page('생일 광고 관리', PsigBirthdayAdAdmin(store: store)),
          ),
        ),
      );
    } finally {
      _birthdayOpen = false;
    }
  }

  void _page(String title, Widget child) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(top: false, child: child),
        ),
      ),
    );
  }

  void _shop() => _page(
    '이용권',
    ListenableBuilder(
      listenable: store,
      builder: (_, _) => PsigShop(store: store),
    ),
  );

  void _hospitals() => _page('동물병원 찾기', PsigHospitals(store: store));

  void _sharedCare() => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => PsigSharedCare(store: store)));

  void _carePass() => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => PsigCarePass(store: store)));

  PsigHealth _health() => PsigHealth(
    store: store,
    onShop: _shop,
    onHospitals: _hospitals,
    onAdvice: _advice,
  );

  void _camera() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (routeContext) => PsigAiCamera(
        store: store,
        onHealth: () {
          Navigator.of(routeContext).pop();
          _select(1);
        },
      ),
    ),
  );

  void _trends() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (routeContext) => PsigHealthTrends(
        store: store,
        onRecords: () {
          Navigator.of(routeContext).pop();
          _select(2);
        },
      ),
    ),
  );

  void _advice([PsigJson? report]) => _page(
    '수의사 자문',
    ListenableBuilder(
      listenable: store,
      builder: (_, _) => PsigAdvice(
        store: store,
        report: report,
        onShop: _shop,
        onHospitals: _hospitals,
      ),
    ),
  );

  Future<void> _accountAction(
    Future<void> Function() run,
    String message,
  ) async {
    try {
      await run();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PsigException ? error.message : '작업을 완료하지 못했어요.',
            ),
          ),
        );
      }
    }
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _exit() async {
    if (store.pendingCount > 0 &&
        !await _confirm(
          '동기화 대기 중인 기록',
          '로그아웃하면 이 기기의 전송 대기 기록이 삭제돼요.',
          '로그아웃',
        )) {
      return;
    }
    await _accountAction(widget.onExit, '로그아웃했어요.');
  }

  Future<void> _delete() async {
    if (!await _confirm('계정 탈퇴', '계정과 반려동물 기록, 자문 자료 삭제를 요청합니다.', '계정 삭제')) {
      return;
    }
    await _accountAction(() async {
      await store.action('account.delete', {'confirm': true});
      await store.clearLocal(unregisterNotifications: false);
      await FirebaseAuth.instance.signOut();
    }, '계정 삭제를 요청했어요.');
  }

  Widget _account() => ListView(
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
    children: [
      Text('마이', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 12),
      ListTile(
        leading: const Icon(Icons.workspace_premium_outlined),
        title: const Text('구독과 건별 이용권'),
        onTap: _shop,
        trailing: const Icon(Icons.chevron_right),
      ),
      ListTile(
        leading: const Icon(Icons.group_outlined),
        title: const Text('가족·호텔 공동 돌봄'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _sharedCare,
      ),
      ListTile(
        leading: const Icon(Icons.favorite_border),
        title: const Text('14일 수의사 돌봄 패스'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _carePass,
      ),
      ListTile(
        leading: const Icon(Icons.chat_bubble_outline),
        title: Text(store.isVet ? '배정된 자문' : '수의사 자문과 내역'),
        onTap: _advice,
        trailing: const Icon(Icons.chevron_right),
      ),
      ListTile(
        leading: const Icon(Icons.storefront_outlined),
        title: const Text('생일 광고 제휴 신청'),
        onTap: () => showBirthdayAdApplication(context, store),
        trailing: const Icon(Icons.chevron_right),
      ),
      if (store.preview)
        SwitchListTile(
          secondary: const Icon(Icons.medical_services_outlined),
          title: const Text('예시 수의사 모드'),
          subtitle: const Text('신청에 답변하는 화면을 확인해 보세요.'),
          value: store.isVet,
          onChanged: store.setDemoRole,
        )
      else ...[
        ListTile(
          leading: const Icon(Icons.notifications_none),
          title: const Text('자문 답변 알림 받기'),
          onTap: () =>
              _accountAction(store.registerNotifications, '답변 알림을 등록했어요.'),
        ),
        ListTile(
          leading: const Icon(Icons.sync),
          title: const Text('건강 기록 동기화'),
          onTap: store.refresh,
          subtitle: store.pendingCount > 0
              ? Text('전송 대기 ${store.pendingCount}건')
              : null,
        ),
      ],
      const Divider(),
      ListTile(
        leading: const Icon(Icons.logout),
        title: Text(store.preview ? '체험 종료' : '로그아웃'),
        onTap: _exit,
      ),
      if (!store.preview)
        ListTile(
          leading: const Icon(Icons.person_remove_outlined),
          title: const Text('회원탈퇴'),
          onTap: _delete,
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final largeLabels = MediaQuery.textScalerOf(context).scale(12) > 18;
      final compactHeight = MediaQuery.sizeOf(context).height < 425;
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (store.preview)
                SizedBox(
                  width: double.infinity,
                  child: ColoredBox(
                    color: colors.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 6,
                      ),
                      child: Text(
                        store.isVet ? '예시 데이터 · 수의사 화면' : '예시 데이터 · 체험 모드',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              if (store.notice case final notice?)
                Material(
                  color: colors.errorContainer,
                  child: ListTile(
                    dense: true,
                    title: Text(notice),
                    trailing: IconButton(
                      tooltip: '다시 불러오기',
                      icon: const Icon(Icons.refresh),
                      onPressed: store.refresh,
                    ),
                  ),
                ),
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  sizing: StackFit.expand,
                  children: [
                    PsigHome(
                      store: store,
                      care: _care,
                      onCheck: () => _select(1),
                      onAdvice: _advice,
                      onHospitals: () => _select(3),
                      onRecords: () => _select(2),
                      onCamera: _camera,
                      onTrends: _trends,
                      onSharedCare: _sharedCare,
                      onCarePass: _carePass,
                      onBirthday: _birthday,
                      onGuidedCheck: (summary) =>
                          _health().openGuided(context, summary),
                    ),
                    _health(),
                    PsigRecords(
                      store: store,
                      care: _care,
                      onShop: _shop,
                      onTrends: _trends,
                    ),
                    PsigHospitals(store: store, mapActive: _tab == 3),
                    _account(),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(10, 2, 10, 7),
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: psigBlackberry,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: psigBlackberry.withValues(alpha: .24),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: NavigationBar(
                    height: largeLabels && !compactHeight ? 84 : 68,
                    selectedIndex: _tab,
                    onDestinationSelected: _select,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        label: '홈',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.fact_check_outlined),
                        label: '체크',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.event_note_outlined),
                        label: '기록',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.place_outlined),
                        label: '지도',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person_outline),
                        label: '마이',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
