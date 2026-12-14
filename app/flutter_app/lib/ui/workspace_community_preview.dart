import 'dart:convert';

import '../data/models.dart';
import 'preferences.dart';

typedef CommunityComment = ({String author, String body});

class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.title,
    required this.author,
    required this.body,
    this.comments = const [],
  });

  final String id;
  final String title;
  final String author;
  final String body;
  final List<CommunityComment> comments;

  static List<CommunityPost> decode(String raw) {
    if (jsonDecode(raw) case final List<dynamic> entries) {
      return [
        for (final entry in entries)
          if (entry case {
            'id': final String id,
            'title': final String title,
            'author': final String author,
            'body': final String body,
            'comments': final List<dynamic> comments,
          })
            CommunityPost(
              id: id,
              title: title,
              author: author,
              body: body,
              comments: [
                for (final comment in comments)
                  if (comment case {
                    'author': final String author,
                    'body': final String body,
                  })
                    (author: author, body: body),
              ],
            ),
      ];
    }
    return const [];
  }

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'body': body,
    'comments': [
      for (final comment in comments)
        {'author': comment.author, 'body': comment.body},
    ],
  };
}

class CommunityPreview {
  CommunityPreview(this.role);

  final CompanyRole role;

  String get _key => 'rifit.blue-community-preview.v1.${role.name}';

  List<CommunityPost> read() {
    final seed = _samples[role]!;
    try {
      final saved = readCommunityPreview(_key);
      return saved == null ? seed : CommunityPost.decode(saved);
    } catch (_) {
      return seed;
    }
  }

  List<CommunityPost> addPost({
    required String title,
    required String author,
    required String body,
  }) {
    final posts = read();
    var timestamp = DateTime.now().microsecondsSinceEpoch;
    while (posts.any((post) => post.id == 'post-$timestamp')) {
      timestamp++;
    }
    return _save([
      CommunityPost(id: 'post-$timestamp', title: title, author: author, body: body),
      ...posts,
    ]);
  }

  List<CommunityPost> addComment(String postId, CommunityComment comment) {
    final posts = read();
    final index = posts.indexWhere((post) => post.id == postId);
    if (index == -1) throw StateError('Post is outside the selected role');
    final post = posts[index];
    final updated = CommunityPost(
      id: post.id,
      title: post.title,
      author: post.author,
      body: post.body,
      comments: [...post.comments, comment],
    );
    final saved = posts.toList();
    saved[index] = updated;
    return _save(saved);
  }

  List<CommunityPost> _save(List<CommunityPost> posts) {
    writeCommunityPreview(_key, jsonEncode(posts));
    return posts;
  }
}

const _samples = <CompanyRole, List<CommunityPost>>{
  CompanyRole.buyer: [
    CommunityPost(
      id: 'buyer-proposal',
      title: '협력사 제안서, 어떤 항목부터 비교하시나요?',
      author: '예시 · 사용기업',
      body:
          '제안서마다 인력 배치와 견적 항목을 나누는 방식이 다릅니다. 저희는 먼저 업무 범위와 포함 비용을 맞춰 보고 있습니다. '
          '유사 실적이나 교대 인력 계획은 어느 단계에서 비교하시나요?',
    ),
  ],
  CompanyRole.vendor: [
    CommunityPost(
      id: 'vendor-logistics',
      title: '다른 사업장의 물류 실적도 제출할 수 있나요?',
      author: '예시 · 공급기업',
      body:
          '같은 법인이 다른 사업장에서 수행한 물류 운영 실적이 있습니다. 현재 공고는 유사 업무의 실적증명서를 요구하는데, '
          '실제 수행 범위와 계약 주체를 어떤 기준으로 확인하시는지 궁금합니다.',
    ),
    CommunityPost(
      id: 'vendor-handover',
      title: '담당자 변경 시 입찰서류 어떻게 인계하시나요?',
      author: '예시 · 공급기업',
      body:
          '담당자가 바뀌는 시기에 제출한 제안서 버전과 견적 근거를 찾느라 시간이 걸렸습니다. 지금은 공고별로 마감, 최종 제출 파일, '
          '미완료 업무를 한 곳에 적고 있습니다. 함께 남겨 두면 좋은 항목이 있을까요?',
    ),
  ],
};
