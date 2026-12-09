import 'package:catdog/psig_palette.dart';
import 'dart:async';
import 'dart:io' show File, FileSystemException;
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show DeviceOrientation;

import '../psig_store.dart';

const _night = psigBlackberry;
const _sage = psigWhite;

enum _Target {
  eye('눈', Icons.remove_red_eye_outlined, '가이드 안에 눈을 맞춰 주세요.'),
  skin('피부', Icons.blur_on_rounded, '피부가 보이는 부분을 가이드 안에 맞춰 주세요.'),
  teeth(
    '치아',
    Icons.sentiment_satisfied_alt_outlined,
    '입이 자연스럽게 벌어졌을 때 치아를 맞춰 주세요.',
  );

  const _Target(this.label, this.icon, this.guide);

  final String label;
  final IconData icon;
  final String guide;
}

class PsigAiCamera extends StatefulWidget {
  const PsigAiCamera({required this.store, this.onHealth, super.key});

  final PsigStore store;
  final VoidCallback? onHealth;

  @override
  State<PsigAiCamera> createState() => _PsigAiCameraState();
}

class _PsigAiCameraState extends State<PsigAiCamera>
    with WidgetsBindingObserver {
  _Target _target = _Target.eye;
  CameraController? _controller;
  Future<void> _release = Future<void>.value();
  Uint8List? _photo;
  bool _demoCapture = false;
  bool _opening = false;
  bool _capturing = false;
  bool _authorized = false;
  bool _suspended = false;
  String? _error;

  bool get _demo => widget.store.preview;
  bool get _review => _demoCapture || _photo != null;
  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _suspended = false;
        if (_authorized && !_review) unawaited(_openCamera());
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _suspended = true;
        if (_controller != null && mounted) setState(_stopCamera);
      case AppLifecycleState.inactive:
        // Permission dialogs can temporarily make the app inactive.
        break;
    }
  }

  Future<void> _disposeController(CameraController controller) async {
    try {
      await controller.dispose();
    } on CameraException {
      // A device may release its camera first when the app backgrounds.
    }
  }

  void _stopCamera() {
    final camera = _controller;
    if (camera == null) return;
    _controller = null;
    _release = _disposeController(camera);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopCamera();
    super.dispose();
  }

  Future<void> _openCamera() async {
    if (_demo || !_supported || _opening || _controller != null || _suspended) {
      return;
    }
    setState(() {
      _opening = true;
      _error = null;
    });
    CameraController? pending;
    try {
      await _release;
      if (!mounted || _suspended) return;
      final devices = await availableCameras();
      if (!mounted || _suspended) return;
      if (devices.isEmpty) {
        setState(() => _error = '사용할 수 있는 카메라를 찾지 못했어요.');
        return;
      }
      final device =
          devices
              .where(
                (camera) => camera.lensDirection == CameraLensDirection.back,
              )
              .firstOrNull ??
          devices.first;
      pending = CameraController(
        device,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await pending.initialize();
      if (!mounted || _suspended) return;
      setState(() {
        _controller = pending;
        _authorized = true;
      });
      pending = null;
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() {
        _authorized = false;
        _error = switch (error.code) {
          'CameraAccessDenied' ||
          'CameraAccessDeniedWithoutPrompt' ||
          'CameraAccessRestricted' => '카메라 권한을 사용할 수 없어요. 기기 설정에서 권한을 확인해 주세요.',
          _ => '카메라를 열 수 없어요. 잠시 후 다시 시도해 주세요.',
        };
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = '카메라를 열 수 없어요. 잠시 후 다시 시도해 주세요.');
      }
    } finally {
      if (pending != null) await _disposeController(pending);
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _takePhoto() async {
    if (_review || _capturing) return;
    if (_demo) {
      setState(() => _demoCapture = true);
      return;
    }
    final camera = _controller;
    if (camera == null || !camera.value.isInitialized) return;
    setState(() {
      _capturing = true;
      _error = null;
    });
    XFile? picture;
    try {
      picture = await camera.takePicture();
      final bytes = await picture.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _stopCamera();
      });
    } on CameraException {
      if (mounted) {
        setState(() => _error = '사진을 촬영하지 못했어요. 다시 시도해 주세요.');
      }
    } on FileSystemException {
      if (mounted) {
        setState(() => _error = '촬영한 사진을 열 수 없어요. 다시 시도해 주세요.');
      }
    } finally {
      if (picture != null) {
        try {
          await File(picture.path).delete();
        } on FileSystemException {
          // The camera cache may have already removed this temporary file.
        }
      }
      if (mounted) setState(() => _capturing = false);
    }
  }

  void _retake() {
    setState(() {
      _demoCapture = false;
      _photo = null;
      _error = null;
    });
    if (_authorized) unawaited(_openCamera());
  }

  Future<void> _exampleResult() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: psigWhite,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 2, 22, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${_target.label} 촬영 결과 예시',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: _night,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 9),
                    const Text(
                      '촬영 부위가 프레임 안에 들어왔는지, 초점과 밝기가 충분한지 확인하세요. '
                      '이 예시 화면은 촬영 확인 절차를 보여줍니다.',
                      style: TextStyle(color: _night, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _backdrop() {
    if (_photo case final bytes?) {
      return Image.memory(bytes, fit: BoxFit.cover, excludeFromSemantics: true);
    }
    if (_demo) {
      final pet = widget.store.pets
          .where((pet) => pet['id'] == widget.store.petId)
          .firstOrNull;
      final cat = pet?['species'] == 'cat';
      return Image.asset(
        cat ? 'assets/images/gureum.jpg' : 'assets/images/mocha-camera.webp',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => Image.asset(
          cat ? 'assets/images/gureum.jpg' : 'assets/images/mocha.jpg',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const ColoredBox(color: _night),
        ),
      );
    }
    if (_controller case final camera? when camera.value.isInitialized) {
      return _LivePreview(camera: camera);
    }
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-.1, -.17),
          radius: .89,
          colors: [psigBlackberry, _night],
        ),
      ),
    );
  }

  Widget _stage({double? guideHeight}) {
    final guide = Stack(
      fit: StackFit.expand,
      children: [
        if (!_review)
          LayoutBuilder(
            builder: (context, box) {
              final size = math.min(
                260.0,
                math.min(box.maxWidth * .63, box.maxHeight * .81),
              );
              return Center(
                child: _Guide(target: _target, size: size),
              );
            },
          ),
        if (_opening)
          const Center(child: CircularProgressIndicator(color: Colors.white)),
      ],
    );
    return Column(
      children: [
        if (guideHeight == null)
          Expanded(child: guide)
        else if (!_review)
          SizedBox(height: guideHeight, child: guide),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Semantics(
            liveRegion: true,
            child: _GlassPill(
              _review
                  ? (_demo ? '예시 사진 확인' : '이 기기에서 촬영한 사진 확인')
                  : _error ?? _target.guide,
            ),
          ),
        ),
      ],
    );
  }

  Widget _controls() {
    if (_review) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 9,
            runSpacing: 7,
            children: [
              OutlinedButton.icon(
                onPressed: _retake,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: const Color(0x49182D2A),
                  side: const BorderSide(color: Color(0x8dffffff)),
                  minimumSize: const Size(44, 48),
                ),
                icon: const Icon(Icons.replay_rounded, size: 19),
                label: const Text('다시 촬영'),
              ),
              FilledButton(
                onPressed: _demo
                    ? _exampleResult
                    : widget.onHealth ?? () => Navigator.maybePop(context),
                style: FilledButton.styleFrom(
                  backgroundColor: _sage,
                  foregroundColor: _night,
                  minimumSize: const Size(44, 48),
                ),
                child: Text(
                  _demo
                      ? '예시 결과 보기'
                      : widget.onHealth == null
                      ? '완료'
                      : '건강 체크로 이동',
                ),
              ),
            ],
          ),
        ],
      );
    }
    final live = _controller?.value.isInitialized == true;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 362),
          child: _ModeStrip(
            target: _target,
            onChanged: (mode) => setState(() => _target = mode),
          ),
        ),
        const SizedBox(height: 16),
        if (_demo || live)
          _Shutter(onPressed: _capturing ? null : _takePhoto)
        else if (_supported)
          FilledButton.icon(
            onPressed: _opening ? null : _openCamera,
            style: FilledButton.styleFrom(
              backgroundColor: _sage,
              foregroundColor: _night,
              minimumSize: const Size(44, 48),
            ),
            icon: const Icon(Icons.camera_alt_outlined, size: 20),
            label: Text(
              _opening
                  ? '카메라 준비 중'
                  : _error == null
                  ? '카메라 켜기'
                  : '카메라 다시 켜기',
            ),
          )
        else
          const Text(
            'Android 또는 iOS 앱에서 카메라를 사용할 수 있어요.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, height: 1.35),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _night,
    body: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: _backdrop()),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xc5182D2A),
                Color(0x24182D2A),
                Color(0x00182D2A),
                Color(0x19182D2A),
                Color(0xd0182D2A),
                Color(0xf3182D2A),
              ],
              stops: [0, .14, .31, .53, .84, 1],
            ),
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(10, 8, 10, 16),
          child: Column(
            children: [
              _CameraHeader(
                title: _review ? '촬영 확인' : 'AI 카메라',
                preview: _demo,
                onBack: _review ? _retake : () => Navigator.maybePop(context),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final split =
                        box.maxWidth >= 420 &&
                        box.maxWidth > box.maxHeight * 1.35 &&
                        box.maxHeight < 420;
                    final enlarged =
                        MediaQuery.textScalerOf(context).scale(14) > 21;
                    final compact = box.maxHeight < (enlarged ? 480 : 300);
                    final guideHeight = (box.maxHeight * .44).clamp(
                      78.0,
                      180.0,
                    );
                    final controls = Padding(
                      padding: const EdgeInsets.fromLTRB(12, 18, 12, 4),
                      child: _controls(),
                    );
                    if (split) {
                      return Row(
                        children: [
                          Expanded(
                            child: compact
                                ? Center(
                                    child: SingleChildScrollView(
                                      primary: false,
                                      child: _stage(guideHeight: guideHeight),
                                    ),
                                  )
                                : _stage(),
                          ),
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(
                                primary: false,
                                child: controls,
                              ),
                            ),
                          ),
                        ],
                      );
                    }
                    if (compact) {
                      return SingleChildScrollView(
                        child: Column(
                          children: [
                            _stage(guideHeight: guideHeight),
                            controls,
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        Expanded(child: _stage()),
                        controls,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _CameraHeader extends StatelessWidget {
  const _CameraHeader({
    required this.title,
    required this.preview,
    required this.onBack,
  });

  final String title;
  final bool preview;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 57,
        child: Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: onBack,
            tooltip: '뒤로',
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
            color: Colors.white,
          ),
        ),
      ),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      SizedBox(
        width: 57,
        child: preview ? const _GlassPill('체험', compact: true) : null,
      ),
    ],
  );
}

class _LivePreview extends StatelessWidget {
  const _LivePreview({required this.camera});
  final CameraController camera;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: camera,
    child: CameraPreview(camera),
    builder: (context, value, child) {
      final device = value.previewSize;
      if (device == null) return const ColoredBox(color: _night);
      final orientation =
          value.lockedCaptureOrientation ?? value.deviceOrientation;
      final landscape =
          orientation == DeviceOrientation.landscapeLeft ||
          orientation == DeviceOrientation.landscapeRight;
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: landscape ? device.width : device.height,
            height: landscape ? device.height : device.width,
            child: child,
          ),
        ),
      );
    },
  );
}

class _ModeStrip extends StatelessWidget {
  const _ModeStrip({required this.target, required this.onChanged});

  final _Target target;
  final ValueChanged<_Target> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    shape: const StadiumBorder(side: BorderSide(color: Color(0x53ffffff))),
    clipBehavior: Clip.antiAlias,
    color: const Color(0x87182D2A),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final value in _Target.values)
            Expanded(
              child: Semantics(
                selected: target == value,
                child: TextButton(
                  onPressed: () => onChanged(value),
                  style: TextButton.styleFrom(
                    foregroundColor: target == value ? _night : Colors.white,
                    backgroundColor: target == value
                        ? _sage
                        : Colors.transparent,
                    minimumSize: const Size(44, 47),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 5,
                    children: [Icon(value.icon, size: 17), Text(value.label)],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _GlassPill extends StatelessWidget {
  const _GlassPill(this.label, {this.compact = false});

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      shape: StadiumBorder(side: BorderSide(color: Color(0x63ffffff))),
      color: Color(0x96182D2A),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 15,
        vertical: compact ? 4 : 9,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 11 : 13,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    ),
  );
}

class _Shutter extends StatelessWidget {
  const _Shutter({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '사진 촬영',
    excludeFromSemantics: true,
    child: Semantics(
      label: '사진 촬영',
      button: true,
      enabled: onPressed != null,
      child: Material(
        shape: const CircleBorder(
          side: BorderSide(color: Color(0xceffffff), width: 2),
        ),
        color: const Color(0x39182D2A),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: SizedBox.square(
              dimension: 55,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: onPressed == null ? psigPlum : Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Guide extends StatelessWidget {
  const _Guide({required this.target, required this.size});

  final _Target target;
  final double size;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(target),
        tween: Tween(begin: reduce ? 1 : .945, end: 1),
        duration: reduce ? Duration.zero : const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) =>
            Transform.scale(scale: value, child: child),
        child: CustomPaint(
          size: Size.square(size),
          painter: _GuidePainter(target),
        ),
      ),
    );
  }
}

class _GuidePainter extends CustomPainter {
  const _GuidePainter(this.target);

  final _Target target;

  @override
  void paint(Canvas canvas, Size size) {
    final aspect = switch (target) {
      _Target.eye => .83,
      _Target.skin => 1.0,
      _Target.teeth => .64,
    };
    final box = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: math.max(0, size.width - 12),
      height: math.max(0, size.height * aspect - 12),
    );
    final radius = math.min(12.0, box.shortestSide * .10);
    final reach = math.min(34.0, box.shortestSide * .26);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xf7ffffff);
    final trace = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x66ffffff);
    canvas.drawOval(box.deflate(radius + 5), trace);
    for (final (x, y, dx, dy) in [
      (box.left, box.top, 1, 1),
      (box.right, box.top, -1, 1),
      (box.left, box.bottom, 1, -1),
      (box.right, box.bottom, -1, -1),
    ]) {
      final corner = Path()
        ..moveTo(x, y + dy * reach)
        ..lineTo(x, y + dy * radius)
        ..quadraticBezierTo(x, y, x + dx * radius, y)
        ..lineTo(x + dx * reach, y);
      canvas.drawPath(corner, line);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter oldDelegate) => oldDelegate.target != target;
}
