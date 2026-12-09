import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'psig_demo.dart';
import 'psig_device.dart';
import 'psig_photo.dart';

export 'psig_demo.dart'
    show PsigException, PsigJson, psigId, psigProductIds, psigUrgentFlags;

const _region = 'asia-northeast3';
const _allowedFormats = {
  'mp4': 'video/mp4',
  'mov': 'video/quicktime',
  'm4v': 'video/x-m4v',
};

class PsigStore extends ChangeNotifier {
  PsigStore.demo() : _demo = PsigDemo(), uid = 'demo', guest = false {
    _apply(_demo!.snapshot());
  }

  PsigStore.guest() : _demo = null, uid = '', guest = true;

  PsigStore.live(this.uid) : _demo = null, guest = false {
    _purchases = InAppPurchase.instance.purchaseStream.listen(
      (items) => unawaited(_handlePurchases(items)),
      onError: (Object _) => _purchaseMessage('구매 상태를 확인하지 못했습니다.'),
    );
  }

  final String uid;
  final bool guest;
  final PsigDemo? _demo;
  final _device = PsigDeviceData();
  final _reminders = PsigReminders();
  final _sharedChanges = StreamController<void>.broadcast();

  Stream<void> watchShared(String id) => preview
      ? _sharedChanges.stream
      : FirebaseFirestore.instance
            .collection('sharedLive')
            .doc(id)
            .snapshots()
            .where((snap) => !snap.metadata.isFromCache)
            .map((_) {});

  final Map<String, ProductDetails> _products = {};
  final Set<String> _processingPurchases = {};
  final Set<String> _loadingPages = {};
  StreamSubscription<List<PurchaseDetails>>? _purchases;
  StreamSubscription<String>? _tokens;
  StreamSubscription<RemoteMessage>? _messages;
  String? _registeredToken;
  Future<void>? _flushing;
  bool _closed = false;
  int _refreshSequence = 0;

  PsigJson _data = {};
  List<PsigJson> _pending = [];
  String? petId;
  bool busy = false;
  bool offline = false;
  String? notice;
  String? purchaseNotice;
  int purchaseNoticeVersion = 0;

  bool get preview => _demo != null;
  bool get isVet => _data['isVet'] == true;
  bool get adviceEnabled => _data['adviceEnabled'] != false;
  int get pendingCount => _pending.length;

  List<PsigJson> _list(String key) =>
      (_data[key] as List?)?.whereType<PsigJson>().toList() ?? [];

  List<PsigJson> get pets => _list('pets');
  List<PsigJson> get reports => _list('reports');
  List<PsigJson> get consultations => _list('consultations');
  List<PsigJson> get vets => _list('vets');
  PsigJson get entitlements =>
      _data['entitlements'] as PsigJson? ??
      {
        'subscription': false,
        'textChecks': 1,
        'walkCredits': 0,
        'behaviorCredits': 0,
        'vetCredits': 0,
        'carePassCredits': 0,
      };

  List<PsigJson> get records {
    final byId = {
      for (final row in _list('records')) row['id']: row,
      for (final row in _list('medications')) row['id']: row,
      for (final draft in _pending)
        if (draft['_delete'] != true) draft['id']: {...draft, 'pending': true},
    };
    for (final draft in _pending) {
      if (draft['_delete'] == true) byId.remove(draft['id']);
    }
    return byId.values.toList()..sort(
      (a, b) =>
          (b['at']?.toString() ?? '').compareTo(a['at']?.toString() ?? ''),
    );
  }

  void _emit() {
    if (!_closed) notifyListeners();
  }

  void _apply(PsigJson snapshot) {
    if (_closed) return;
    _data = snapshot;
    final known = pets;
    if (!known.any((pet) => pet['id'] == petId)) {
      petId = known.firstOrNull?['id']?.toString();
    }
    _emit();
  }

  bool hasMore(String collection) =>
      (_data['cursors'] as PsigJson?)?[collection] is String;

  bool get medicationSnapshotComplete =>
      !busy &&
      !offline &&
      (_data['cursors'] as PsigJson?)?.containsKey('medications') == true &&
      !hasMore('medications');

  bool get petSnapshotComplete =>
      !busy &&
      !offline &&
      (_data['cursors'] as PsigJson?)?.containsKey('pets') == true &&
      !hasMore('pets');

  bool loadingMore(String collection) => _loadingPages.contains(collection);

  Future<void> loadMore(String collection) async {
    final method = switch (collection) {
      'records' => 'record.page',
      'medications' => 'medication.page',
      'reports' => 'report.page',
      _ => null,
    };
    final cursor = (_data['cursors'] as PsigJson?)?[collection];
    if (method == null || cursor is! String || !_loadingPages.add(collection)) {
      return;
    }
    final sequence = _refreshSequence;
    _emit();
    try {
      final page = await _call(method, {'cursor': cursor});
      if (_closed || sequence != _refreshSequence) return;
      final items = (page['items'] as List?)?.whereType<PsigJson>() ?? const [];
      final rows = {
        for (final row in _list(collection)) row['id']: row,
        for (final row in items) row['id']: row,
      };
      _apply({
        ..._data,
        collection: rows.values.toList(),
        'cursors': {
          ...?_data['cursors'] as PsigJson?,
          collection: page['nextCursor'],
        },
      });
    } on PsigException catch (error) {
      if (sequence == _refreshSequence) notice = error.message;
    } finally {
      _loadingPages.remove(collection);
      _emit();
    }
  }

  void selectPet(String id) {
    if (id == petId || !pets.any((pet) => pet['id'] == id)) return;
    petId = id;
    _emit();
  }

  void setDemoRole(bool veterinarian) {
    if (_demo == null) return;
    _demo.isVet = veterinarian;
    _apply(_demo.snapshot());
  }

  Future<PsigJson> _call(String name, [PsigJson data = const {}]) async {
    if (_closed || FirebaseAuth.instance.currentUser?.uid != uid) {
      throw const PsigException('다시 로그인해 주세요.', code: 'unauthenticated');
    }
    final function = FirebaseFunctions.instanceFor(region: _region)
        .httpsCallable(
          'psigAction',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 150)),
        );
    try {
      final result = await function.call<dynamic>({
        'action': name,
        'data': data,
      });
      if (_closed) throw const PsigException('로그인 상태가 바뀌었습니다.');
      return (_jsonValue(result.data) as PsigJson?) ?? {};
    } on FirebaseFunctionsException catch (error) {
      throw PsigException(switch (error.code) {
        'unavailable' || 'deadline-exceeded' => '서버 응답을 기다리고 있어요. 연결을 확인해 주세요.',
        'unauthenticated' => '다시 로그인해 주세요.',
        'permission-denied' => '이 작업을 할 권한이 없습니다.',
        'not-found' => '서비스가 준비되면 이 기능을 사용할 수 있어요.',
        'resource-exhausted' => error.message ?? '잠시 후 다시 시도해 주세요.',
        'failed-precondition' ||
        'invalid-argument' => error.message ?? '입력 내용을 다시 확인해 주세요.',
        _ => '요청을 처리하지 못했습니다. 잠시 후 다시 시도해 주세요.',
      }, code: error.code);
    }
  }

  dynamic _jsonValue(dynamic value) => switch (value) {
    Map() => {
      for (final entry in value.entries)
        entry.key.toString(): _jsonValue(entry.value),
    },
    List() => value.map(_jsonValue).toList(),
    _ => value,
  };

  Future<void> refresh() async {
    if (_demo != null) {
      _apply(_demo.snapshot());
      return;
    }
    if (_closed || guest) return;
    final token = ++_refreshSequence;
    busy = true;
    _emit();
    try {
      _pending = await _device.drafts(uid);
      if (_data.isEmpty) {
        final cached = await _device.read(uid);
        if (token == _refreshSequence && cached.isNotEmpty) _apply(cached);
      }
      await _syncDrafts();
      final result = await _call('snapshot');
      if (token != _refreshSequence || _closed) return;
      offline = false;
      notice = _pending.isEmpty ? null : '동기화되지 않은 기록이 있어요.';
      _apply(result);
      if (!isVet) await _device.write(uid, result);
    } catch (error) {
      if (token != _refreshSequence || _closed) return;
      offline = true;
      notice = error is PsigException ? error.message : '데이터를 불러오지 못했습니다.';
    } finally {
      if (token == _refreshSequence && !_closed) {
        busy = false;
        _emit();
      }
    }
  }

  Future<void> _syncDrafts() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    for (final draft in await _device.drafts(uid)) {
      try {
        final removing = draft['_delete'] == true;
        await _call(
          removing ? 'record.delete' : 'record.save',
          removing ? {'id': draft['id']} : draft,
        );
        await _device.sent(uid, draft);
      } on PsigException catch (error) {
        if (_network(error)) rethrow;
        if (draft['_delete'] == true && error.code == 'not-found') {
          await _device.sent(uid, draft);
        }
      }
    }
    _pending = await _device.drafts(uid);
  }

  bool _network(PsigException error) => const {
    'unavailable',
    'deadline-exceeded',
    'network-request-failed',
  }.contains(error.code);

  Future<PsigJson> action(String name, [PsigJson data = const {}]) async {
    if (guest) {
      if (name == 'hospital.search') return {'items': <PsigJson>[]};
      throw const PsigException('로그인 후 사용할 수 있습니다.');
    }
    final input = <String, dynamic>{...data};
    if ([
      'analysis.create',
      'advice.create',
      'record.save',
      'record.delete',
    ].contains(name)) {
      input.putIfAbsent('requestId', psigId);
    }
    if (name == 'record.save') {
      input.putIfAbsent('id', psigId);
      for (final key in ['at', 'dueAt']) {
        final value = DateTime.tryParse(input[key]?.toString() ?? '');
        if (value != null) input[key] = value.toUtc().toIso8601String();
      }
    }
    if (_demo != null) {
      final response = _demo.doAction(name, input);
      if (name.startsWith('shared.') &&
          !const {
            'shared.snapshot',
            'shared.entries',
            'shared.photo',
          }.contains(name)) {
        if (!_sharedChanges.isClosed) _sharedChanges.add(null);
      }
      if (!const {
        'shared.snapshot',
        'shared.entries',
        'shared.photo',
        'carePass.list',
        'carePass.draft',
        'carePass.report',
        'care.interpret',
        'birthday.shops',
        'birthday.adMine',
        'birthday.adAdminList',
      }.contains(name)) {
        _apply(_demo.snapshot());
      }
      return response;
    }

    PsigJson response;
    try {
      if (name == 'record.save' || name == 'record.delete') await _syncDrafts();
      response = await _call(name, input);
    } on PsigException catch (error) {
      if ((name != 'record.save' && name != 'record.delete') ||
          !_network(error)) {
        rethrow;
      }
      final draft = {...input, if (name == 'record.delete') '_delete': true};
      await _device.putDraft(uid, draft);
      _pending = await _device.drafts(uid);
      offline = true;
      notice = '오프라인에 저장했어요. 연결되면 기록을 동기화합니다.';
      response = {...input, 'pending': true};
      _emit();
    }
    if (name == 'record.save') {
      final scheduled = {...input, ...response};
      unawaited(_reminders.schedule(uid, scheduled).catchError((Object _) {}));
    } else if (name == 'record.delete' && input['id'] is String) {
      unawaited(
        _reminders.cancel(uid, input['id'] as String).catchError((Object _) {}),
      );
    }
    if (!name.startsWith('birthday.') &&
        ![
          'hospital.search',
          'shared.snapshot',
          'shared.entries',
          'shared.photo',
          'carePass.list',
          'carePass.draft',
          'carePass.report',
          'care.interpret',
          'account.delete',
          'notification.register',
          'notification.unregister',
        ].contains(name) &&
        response['pending'] != true) {
      await refresh();
    }
    return response;
  }

  Future<PsigJson> analyzeMealPhoto({
    required String petId,
    required Uint8List imageBytes,
    num? measuredGrams,
  }) async {
    if (guest || _closed || !pets.any((pet) => pet['id'] == petId)) {
      throw const PsigException('식사를 기록할 반려동물을 다시 선택해 주세요.');
    }
    if (measuredGrams != null &&
        (!measuredGrams.isFinite ||
            measuredGrams <= 0 ||
            measuredGrams > 2000)) {
      throw const PsigException('급여량은 0g 초과, 2,000g 이하로 입력해 주세요.');
    }
    if (preview) {
      final amount = measuredGrams ?? 50;
      return {
        'demo': true,
        'status': 'ready',
        'portionGrams': amount,
        'items': [
          {
            'name': '예시 건사료',
            'calories': amount * 3.6,
            'protein': amount * .28,
            'fat': amount * .14,
            'carbs': amount * .38,
            'basis': '체험용 가상 라벨과 급여량으로 계산한 예시',
          },
        ],
        'notes': ['체험 모드에서는 실제 사진을 분석하거나 서버로 전송하지 않아요.'],
      };
    }
    Uint8List jpeg;
    try {
      jpeg = await compute(preparePsigPhoto, imageBytes);
    } on FormatException catch (error) {
      throw PsigException(error.message);
    } catch (_) {
      throw const PsigException('이 사진을 읽을 수 없어요. 다시 찍거나 다른 사진을 선택해 주세요.');
    }
    return _call('nutrition.analyze', {
      'petId': petId,
      'imageBase64': base64Encode(jpeg),
      'portionGrams': ?measuredGrams,
    });
  }

  Future<String> uploadVideo(String path) async {
    if (preview) return 'demo-video';
    final file = File(path);
    final extension = path.split('.').last.toLowerCase();
    final mime = _allowedFormats[extension];
    if (mime == null) {
      throw const PsigException('MP4 또는 MOV 동영상을 선택해 주세요.');
    }
    final size = await file.length();
    if (size < 1 || size > 25 * 1024 * 1024) {
      throw const PsigException('동영상 파일은 25MB까지 첨부할 수 있어요.');
    }
    final prepared = await _call('video.prepare', {
      'extension': extension,
      'size': size,
    });
    final url = Uri.tryParse(prepared['url']?.toString() ?? '');
    final reference = prepared['path'];
    final headers = prepared['headers'] as PsigJson?;
    if (url == null ||
        url.scheme != 'https' ||
        url.host != 'storage.googleapis.com' ||
        url.userInfo.isNotEmpty ||
        headers?['Content-Type'] != mime ||
        headers?['Content-Length'] != size.toString() ||
        headers?['x-goog-if-generation-match'] != '0' ||
        reference is! String ||
        !reference.startsWith('users/$uid/videos/')) {
      throw const PsigException('영상 업로드를 준비하지 못했어요. 다시 시도해 주세요.');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25);
    try {
      final request = await client.putUrl(url);
      request.followRedirects = false;
      request.contentLength = size;
      request.headers.set(HttpHeaders.contentTypeHeader, mime);
      request.headers.set('x-goog-if-generation-match', '0');
      await request
          .addStream(file.openRead())
          .timeout(const Duration(seconds: 90));
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const PsigException('영상을 업로드하지 못했어요.');
      }
      await response.drain<void>().timeout(const Duration(seconds: 10));
      return reference;
    } catch (_) {
      throw const PsigException('영상 업로드에 실패했어요. 연결을 확인하고 다시 시도해 주세요.');
    } finally {
      client.close(force: true);
    }
  }

  Future<List<ProductDetails>> products() async {
    if (preview) return [];
    if (!await InAppPurchase.instance.isAvailable()) return [];
    final result = await InAppPurchase.instance.queryProductDetails(
      psigProductIds,
    );
    if (result.error != null) {
      throw const PsigException('스토어 상품 정보를 불러오지 못했습니다.');
    }
    for (final product in result.productDetails) {
      _products[product.id] = product;
    }
    return result.productDetails;
  }

  String _storeAccount() {
    final bytes = sha256
        .convert(utf8.encode('psig-store-account-v1:$uid'))
        .bytes
        .sublist(0, 16);
    bytes[6] = (bytes[6] & 15) | 0x50;
    bytes[8] = (bytes[8] & 63) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> buy(String id) async {
    if (!psigProductIds.contains(id)) throw const PsigException('상품을 확인해 주세요.');
    if (_demo case final demo?) {
      demo.buy(id);
      _apply(demo.snapshot());
      return;
    }
    if (id == 'psig_care_pass_14d' &&
        (await _call('carePass.list'))['enabled'] != true) {
      throw const PsigException('돌봄 패스 접수를 준비하고 있어요.');
    }
    if (!_products.containsKey(id)) await products();
    final product = _products[id];
    if (product == null) throw const PsigException('현재 스토어에서 구매할 수 없는 상품입니다.');
    final param = PurchaseParam(
      productDetails: product,
      applicationUserName: _storeAccount(),
    );
    final started = id == 'psig_plus_monthly'
        ? await InAppPurchase.instance.buyNonConsumable(purchaseParam: param)
        : await InAppPurchase.instance.buyConsumable(
            purchaseParam: param,
            autoConsume: !Platform.isAndroid,
          );
    if (!started) throw const PsigException('결제 화면을 열지 못했습니다.');
  }

  Future<void> restorePurchases() async {
    if (preview) return;
    await InAppPurchase.instance.restorePurchases(
      applicationUserName: _storeAccount(),
    );
    await refresh();
  }

  void _purchaseMessage(String message) {
    purchaseNotice = message;
    ++purchaseNoticeVersion;
    _emit();
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (_closed) return;
      if (!psigProductIds.contains(purchase.productID)) continue;
      if (purchase.status == PurchaseStatus.pending) {
        _purchaseMessage('스토어에서 결제를 처리하고 있어요.');
        continue;
      }
      if (purchase.status == PurchaseStatus.canceled) {
        _purchaseMessage('구매가 취소되었어요.');
        continue;
      }
      if (purchase.status == PurchaseStatus.error) {
        _purchaseMessage('구매를 완료하지 못했어요.');
        continue;
      }
      final receipt = purchase.verificationData.serverVerificationData;
      final key = sha256.convert(utf8.encode(receipt)).toString();
      if (!_processingPurchases.add(key)) continue;
      try {
        final result = await _call('commerce.verify', {
          'productId': purchase.productID,
          'purchaseId': purchase.purchaseID,
          'platform': Platform.isIOS ? 'ios' : 'android',
          'verificationData': receipt,
        });
        if (result['entitlements'] case final PsigJson balance?) {
          _data = {..._data, 'entitlements': balance};
        }
        if (Platform.isAndroid && purchase.productID != 'psig_plus_monthly') {
          final addon = InAppPurchase.instance
              .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
          final result = await addon.consumePurchase(purchase);
          if (result.responseCode != BillingResponse.ok &&
              result.responseCode != BillingResponse.itemNotOwned) {
            throw const PsigException('이용권은 적립됐어요. 스토어의 구매 처리 상태를 확인 중입니다.');
          }
        } else if (purchase.pendingCompletePurchase) {
          await InAppPurchase.instance.completePurchase(purchase);
        }
        _purchaseMessage('구매가 확인되어 이용권 목록을 업데이트했어요.');
        await refresh();
      } catch (error) {
        _purchaseMessage(
          error is PsigException
              ? error.message
              : '구매를 확인하지 못했어요. 스토어에서 구매 복원을 시도해 주세요.',
        );
      } finally {
        _processingPurchases.remove(key);
      }
    }
  }

  Future<void> registerNotifications() async {
    if (preview || _closed) return;
    final messaging = FirebaseMessaging.instance;
    final permission = await messaging.requestPermission();
    if (permission.authorizationStatus == AuthorizationStatus.denied) {
      throw const PsigException('기기 설정에서 PSIG 알림을 허용해 주세요.');
    }
    if (Platform.isIOS && await messaging.getAPNSToken() == null) {
      throw const PsigException('이 기기의 푸시 등록을 확인하고 잠시 후 다시 시도해 주세요.');
    }
    final token = await messaging.getToken();
    if (token == null) {
      throw const PsigException('알림 등록을 완료하지 못했어요.');
    }
    await _registerToken(token);
    _tokens ??= messaging.onTokenRefresh.listen(
      (next) => unawaited(_registerToken(next).catchError((Object _) {})),
    );
    _messages ??= FirebaseMessaging.onMessage.listen(
      (_) => unawaited(refresh()),
    );
  }

  Future<void> _registerToken(String next) async {
    await _call('notification.register', {'token': next});
    final previous = _registeredToken;
    _registeredToken = next;
    if (previous != null && previous != next) {
      await _call('notification.unregister', {'token': previous});
    }
  }

  Future<void> clearLocal({bool unregisterNotifications = true}) async {
    if (preview) return;
    final token = _registeredToken;
    if (token != null && unregisterNotifications) {
      try {
        await _call('notification.unregister', {'token': token});
      } catch (_) {}
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    try {
      await _reminders.cancelAll();
    } catch (_) {}
    await _device.clean(uid);
    _pending = [];
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_sharedChanges.close());
    unawaited(_purchases?.cancel());
    unawaited(_tokens?.cancel());
    unawaited(_messages?.cancel());
    super.dispose();
  }
}
