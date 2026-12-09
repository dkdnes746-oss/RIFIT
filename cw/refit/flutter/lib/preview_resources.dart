typedef _Entry = Map<String, dynamic>;

/// Each public preview role represents one fictional organization. Its posts
/// and private tickets stay in this browser session and never reach Firebase.
class PreviewResources {
  PreviewResources(this.role);
  final String role;
  static final _boards = <String, _MemoryBoard>{};
  _MemoryBoard get _board =>
      _boards.putIfAbsent(role, () => _MemoryBoard(role));

  String _required(_Entry input, String key, int max) {
    final text = input[key];
    if (text is! String || text.trim().isEmpty || text.trim().length > max) {
      throw StateError('입력 내용을 확인해 주세요. 최대 $max자입니다.');
    }
    return text.trim();
  }

  _Entry _page(List<_Entry> entries, dynamic cursor) {
    final previous = cursor == null
        ? -1
        : entries.indexWhere((entry) => entry['id'] == cursor);
    if (cursor != null && previous < 0) throw StateError('목록을 다시 불러와 주세요.');
    final page = entries.skip(previous + 1).take(15).toList();
    return {
      'items': page,
      'nextCursor': previous + 1 + page.length < entries.length
          ? page.last['id']
          : null,
    };
  }

  dynamic execute(String action, Map<String, dynamic> input) {
    final board = _board;
    final post = board.posts
        .where((p) => p['id'] == input['postId'])
        .firstOrNull;
    switch (action) {
      case 'resources.listPosts':
        return _page(board.posts, input['after']);
      case 'resources.myTickets':
        return _page(board.tickets, input['after']);
      case 'resources.listReplies':
        if (post == null) throw StateError('게시글을 찾을 수 없습니다.');
        return _page(board.replies[post['id']] ?? [], input['after']);
      case 'resources.createPost':
      case 'resources.reply':
      case 'resources.createTicket':
        final request = _required(input, 'requestId', 128);
        final key = '$action/${input['postId'] ?? ''}/$request';
        if (board.requests.containsKey(key)) return {'id': board.requests[key]};
        final body = _required(
          input,
          'body',
          action == 'resources.createPost'
              ? 1000
              : action == 'resources.reply'
              ? 350
              : 600,
        );
        final id = 'preview-${board.next++}';
        final item = <String, dynamic>{
          'id': id,
          'body': body,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        switch (action) {
          case 'resources.createPost':
            item.addAll({
              'title': _required(input, 'title', 80),
              'author': board.author,
              'replyCount': 0,
            });
            board.posts.insert(0, item);
          case 'resources.reply':
            if (post == null) throw StateError('게시글을 찾을 수 없습니다.');
            item['author'] = board.author;
            (board.replies[post['id']] ??= []).insert(0, item);
            post['replyCount'] = (post['replyCount'] as int) + 1;
          default:
            item['status'] = 'received';
            board.tickets.insert(0, item);
        }
        board.requests[key] = id;
        return {'id': id};
      default:
        throw UnsupportedError('요청한 자료실 기능을 찾을 수 없습니다.');
    }
  }
}

class _MemoryBoard {
  _MemoryBoard(String role) : author = role == 'buyer' ? '사용기업 예시' : '운영기업 예시' {
    posts.add({
      'id': 'example-$role',
      'author': author,
      'createdAt': null,
      'replyCount': 0,
      'title': role == 'buyer'
          ? '제안요청서에 현장 방문 일정을 넣는 편인가요?'
          : '물류센터 인수인계는 어느 범위까지 잡으시나요?',
      'body': role == 'buyer'
          ? '공통 질의응답을 준비하고 있습니다. 현장 방문을 선택으로 두는지 필수로 두는지 경험을 나누고 싶습니다.'
          : '신규 현장을 준비 중입니다. 재고 인수인계와 안전교육 문서 중 어떤 항목을 먼저 확인하는지 궁금합니다.',
    });
  }
  final String author;
  final posts = <_Entry>[], tickets = <_Entry>[];
  final replies = <String, List<_Entry>>{}, requests = <String, String>{};
  int next = 1;
}
