import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'employer_page.dart';
import 'firebase_options.dart';
import 'job_search_page.dart';
import 'oneday_access.dart';
import 'oneday_account.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';
import 'worker_pages.dart';

const _demoStorageKey = 'oneday.demo.v1';
const _localAuth = bool.fromEnvironment('ONEDAY_AUTH_EMULATOR');
const _publicAccountAccess = bool.fromEnvironment('ONEDAY_ACCOUNT_SIGNUP');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_localAuth) {
    runApp(
      const OnedayApp(connectAccount: FirebaseAccountGateway.connectEmulator),
    );
    return;
  }
  final query = Uri.base.queryParameters;
  final action = query['action'];
  if (_publicAccountAccess && action == 'account') {
    runApp(
      const OnedayApp(connectAccount: FirebaseAccountGateway.connectProduction),
    );
    return;
  }
  final pickTime = action == 'choose-work-time';
  final demoRole = !pickTime && query['role'] == OnedayRole.employer.name
      ? OnedayRole.employer
      : OnedayRole.worker;
  runApp(
    OnedayApp(
      demo: await _loadDemo(_demoStorageKey),
      openTimePicker: pickTime,
      demoRole: demoRole,
    ),
  );
  unawaited(_connectFirebase());
}

Future<OnedayDemo> _loadDemo(String storageKey) async {
  final preferences = SharedPreferencesAsync();
  String? saved;
  try {
    saved = await preferences.getString(storageKey);
  } catch (error) {
    debugPrint('Oneday demo storage is unavailable: ${error.runtimeType}');
  }
  return OnedayDemo(
    saved: saved,
    save: (snapshot) => preferences.setString(storageKey, snapshot),
  );
}

Future<void> _connectFirebase() async {
  try {
    await initializeOnedayFirebaseApp();
  } on FirebaseException catch (error) {
    debugPrint('Firebase initialization failed: ${error.code}');
  }
}

class OnedayApp extends StatefulWidget {
  const OnedayApp({
    super.key,
    this.demo,
    this.connectAccount,
    this.openTimePicker = false,
    this.demoRole,
  });
  final OnedayDemo? demo;
  final Future<OnedayAccountGateway> Function()? connectAccount;
  final bool openTimePicker;
  final OnedayRole? demoRole;

  @override
  State<OnedayApp> createState() => _OnedayAppState();
}

class _OnedayAppState extends State<OnedayApp> {
  late final OnedayDemo _demo = widget.demo ?? OnedayDemo();

  @override
  void dispose() {
    if (widget.demo == null && widget.connectAccount == null) _demo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connect = widget.connectAccount;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: onedayAppName,
      theme: onedayTheme(),
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: connect == null
          ? _OnedayHome(
              demo: _demo,
              openTimePicker: widget.openTimePicker,
              lockedRole: widget.demoRole,
            )
          : OnedayAccess(
              connect: connect,
              buildHome: (account, signOut) => _AccountHome(
                key: ValueKey(account.uid),
                account: account,
                onSignOut: signOut,
              ),
            ),
    );
  }
}

class _AccountHome extends StatefulWidget {
  const _AccountHome({
    super.key,
    required this.account,
    required this.onSignOut,
  });
  final OnedayAccount account;
  final VoidCallback onSignOut;

  @override
  State<_AccountHome> createState() => _AccountHomeState();
}

class _AccountHomeState extends State<_AccountHome> {
  late final Future<OnedayDemo> _demo = _loadDemo(
    '$_demoStorageKey.account.${widget.account.uid}',
  );

  @override
  void dispose() {
    unawaited(_demo.then((demo) => demo.dispose()));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _demo,
    builder: (context, snapshot) {
      final demo = snapshot.data;
      if (demo == null) {
        return const Scaffold(
          body: Center(
            child: CircularProgressIndicator(semanticsLabel: '홈을 불러오는 중'),
          ),
        );
      }
      return _OnedayHome(
        demo: demo,
        lockedRole: widget.account.role,
        onSignOut: widget.onSignOut,
      );
    },
  );
}

class _OnedayHome extends StatefulWidget {
  const _OnedayHome({
    required this.demo,
    this.lockedRole,
    this.onSignOut,
    this.openTimePicker = false,
  });
  final OnedayDemo demo;
  final OnedayRole? lockedRole;
  final VoidCallback? onSignOut;
  final bool openTimePicker;

  @override
  State<_OnedayHome> createState() => _OnedayHomeState();
}

class _OnedayHomeState extends State<_OnedayHome> {
  int _tab = 0;
  ({DateTime day, int revision})? _scheduledSearch;
  late bool _employer = widget.lockedRole == OnedayRole.employer;

  void _openTab(int index) {
    FocusScope.of(context).unfocus();
    setState(() => _tab = index);
  }

  void _switchRole() {
    FocusScope.of(context).unfocus();
    setState(() => _employer = !_employer);
  }

  void _browseScheduleDay(DateTime day) {
    FocusScope.of(context).unfocus();
    setState(() {
      _scheduledSearch = (
        day: day,
        revision: (_scheduledSearch?.revision ?? 0) + 1,
      );
      _tab = 0;
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.demo,
    builder: (context, _) => PopScope(
      canPop: widget.lockedRole != null || !_employer,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _employer && widget.lockedRole == null) _switchRole();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _BrandBar(
                employer: _employer,
                onSwitch: widget.lockedRole == null ? _switchRole : null,
                onSignOut: widget.onSignOut,
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1570),
                    child: IndexedStack(
                      index: _employer ? 1 : 0,
                      sizing: StackFit.expand,
                      children: [
                        IndexedStack(
                          index: _tab,
                          sizing: StackFit.expand,
                          children: [
                            for (final (index, page) in <Widget>[
                              JobSearchPage(
                                demo: widget.demo,
                                scheduledSearch: _scheduledSearch,
                                openTimePicker: widget.openTimePicker,
                              ),
                              FavoritesPage(
                                demo: widget.demo,
                                onExplore: () => _openTab(0),
                              ),
                              SchedulePage(
                                demo: widget.demo,
                                onExploreDay: _browseScheduleDay,
                              ),
                              ChatPage(demo: widget.demo),
                              ProfilePage(demo: widget.demo),
                            ].indexed)
                              AnimatedOpacity(
                                opacity: _tab == index ? 1 : 0,
                                duration: motionDuration(context, 160),
                                child: page,
                              ),
                          ],
                        ),
                        EmployerPage(demo: widget.demo),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _employer
            ? null
            : _TabBar(selected: _tab, onSelected: _openTab),
      ),
    ),
  );
}

class _BrandBar extends StatelessWidget {
  const _BrandBar({required this.employer, this.onSwitch, this.onSignOut});
  final bool employer;
  final VoidCallback? onSwitch;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: paperColor,
        border: Border(bottom: BorderSide(color: lineColor)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1570),
          child: Padding(
            padding: EdgeInsets.fromLTRB(wide ? 32 : 14, 8, wide ? 32 : 14, 8),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: brandColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(
                      Icons.bolt_rounded,
                      size: 24,
                      color: paperColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    onedayAppName,
                    style: sectionTitleStyle.copyWith(fontSize: wide ? 23 : 18),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                const Tag(
                  '가상 데이터',
                  color: mintTint,
                  foreground: mintInk,
                  icon: Icons.science_outlined,
                ),
                if (onSignOut != null || onSwitch != null)
                  const SizedBox(width: 7),
                if (onSignOut != null)
                  IconButton(
                    key: const Key('sign-out'),
                    tooltip: '로그아웃',
                    onPressed: onSignOut,
                    icon: const Icon(Icons.logout_rounded, size: 21),
                  )
                else if (onSwitch != null)
                  OutlinedButton.icon(
                    key: const Key('switch-role'),
                    onPressed: onSwitch,
                    icon: Icon(
                      employer
                          ? Icons.person_outline
                          : Icons.storefront_outlined,
                      size: 16,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 38),
                      padding: EdgeInsets.symmetric(horizontal: wide ? 13 : 8),
                    ),
                    label: Text(
                      employer ? '구직자 모드' : '사장님 모드',
                      style: smallLabelStyle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onSelected});
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: paperColor,
      border: Border(top: BorderSide(color: lineColor)),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: NavigationBar(
            backgroundColor: paperColor,
            indicatorColor: brandTint,
            height: 63,
            animationDuration: motionDuration(context),
            selectedIndex: selected,
            onDestinationSelected: onSelected,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore_rounded),
                label: '탐색',
              ),
              NavigationDestination(
                icon: Icon(Icons.favorite_border),
                selectedIcon: Icon(Icons.favorite_rounded),
                label: '찜',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: '내 일정',
              ),
              NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline_rounded),
                selectedIcon: Icon(Icons.chat_bubble_rounded),
                label: '채팅',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'MY',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
