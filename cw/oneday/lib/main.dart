import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'employer_page.dart';
import 'firebase_options.dart';
import 'job_search_page.dart';
import 'oneday_demo.dart';
import 'oneday_theme.dart';
import 'worker_pages.dart';

const _appName = '틈메이트';
const _demoStorageKey = 'oneday.demo.v1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = SharedPreferencesAsync();
  String? saved;
  try {
    saved = await preferences.getString(_demoStorageKey);
  } catch (error) {
    debugPrint('Oneday demo storage is unavailable: ${error.runtimeType}');
  }
  runApp(
    OnedayApp(
      demo: OnedayDemo(
        saved: saved,
        save: (snapshot) => preferences.setString(_demoStorageKey, snapshot),
      ),
    ),
  );
  unawaited(_connectFirebase());
}

Future<void> _connectFirebase() async {
  try {
    await initializeOnedayFirebaseApp();
  } on FirebaseException catch (error) {
    debugPrint('Firebase initialization failed: ${error.code}');
  }
}

class OnedayApp extends StatefulWidget {
  const OnedayApp({super.key, this.demo});
  final OnedayDemo? demo;

  @override
  State<OnedayApp> createState() => _OnedayAppState();
}

class _OnedayAppState extends State<OnedayApp> {
  late final OnedayDemo _demo = widget.demo ?? OnedayDemo();

  @override
  void dispose() {
    if (widget.demo == null) _demo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: _appName,
    theme: onedayTheme(),
    locale: const Locale('ko'),
    supportedLocales: const [Locale('ko')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: _OnedayHome(demo: _demo),
  );
}

class _OnedayHome extends StatefulWidget {
  const _OnedayHome({required this.demo});
  final OnedayDemo demo;

  @override
  State<_OnedayHome> createState() => _OnedayHomeState();
}

class _OnedayHomeState extends State<_OnedayHome> {
  int _tab = 0;
  bool _employer = false;

  void _openTab(int index) {
    FocusScope.of(context).unfocus();
    setState(() => _tab = index);
  }

  void _switchRole() {
    FocusScope.of(context).unfocus();
    setState(() => _employer = !_employer);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.demo,
    builder: (context, _) => PopScope(
      canPop: !_employer,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _employer) _switchRole();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _BrandBar(employer: _employer, onSwitch: _switchRole),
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
                              JobSearchPage(demo: widget.demo),
                              FavoritesPage(
                                demo: widget.demo,
                                onExplore: () => _openTab(0),
                              ),
                              SchedulePage(demo: widget.demo),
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
  const _BrandBar({required this.employer, required this.onSwitch});
  final bool employer;
  final VoidCallback onSwitch;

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
                    color: limeColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(Icons.bolt_rounded, size: 24, color: inkColor),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _appName,
                    style: sectionTitleStyle.copyWith(fontSize: wide ? 23 : 18),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                const Tag('가상 데이터', icon: Icons.science_outlined),
                const SizedBox(width: 7),
                OutlinedButton.icon(
                  key: const Key('switch-role'),
                  onPressed: onSwitch,
                  icon: Icon(
                    employer ? Icons.person_outline : Icons.storefront_outlined,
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
            indicatorColor: limeTint,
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
