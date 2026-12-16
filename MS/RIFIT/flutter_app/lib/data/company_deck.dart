import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';

typedef _CompanyDeckCall = Future<Json> Function(String, [Json]);

enum CompanyDeckFormat {
  pptx(
    'PPTX',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  ),
  pdf('PDF', 'application/pdf');

  const CompanyDeckFormat(this.label, this.mime);

  final String label;
  final String mime;
}

typedef CompanyDeckAccess = ({bool allowed, bool ai, String companyName});
typedef CompanyDeckSource = ({String? text, String? issue, bool limited});
typedef CompanyDeckEntry = ({String id, String title});

class CompanyDeckSlide {
  const CompanyDeckSlide(this.title, this.body);

  factory CompanyDeckSlide.fromJson(Json data) =>
      CompanyDeckSlide(data['title'] as String, data['body'] as String);

  final String title;
  final String body;

  Json toJson() => {'title': title, 'body': body};
}

class CompanyDeckDocument {
  const CompanyDeckDocument({
    required this.id,
    required this.revision,
    required this.slides,
    required this.generated,
  });

  factory CompanyDeckDocument.fromJson(Json data) => CompanyDeckDocument(
    id: data['id'] as String,
    revision: data['revision'] as int,
    slides: [
      for (final row in data['slides'] as List)
        CompanyDeckSlide.fromJson(Map<String, dynamic>.from(row as Map)),
    ],
    generated: data['source'] == 'ai',
  );

  final String id;
  final int revision;
  final List<CompanyDeckSlide> slides;
  final bool generated;
}

class CompanyDeckStore {
  const CompanyDeckStore(this._call);

  final _CompanyDeckCall _call;

  Future<CompanyDeckAccess> status() async {
    final data = await _call('companyDeckStatus');
    return (
      allowed: (data['allowed'] as bool?) ?? data['paid'] == true,
      ai: data['ai'] == true,
      companyName: data['companyName'] as String,
    );
  }

  Future<({List<CompanyDeckEntry> documents, String? next})> list({
    String? cursor,
  }) async {
    final data = await _call('listCompanyDecks', {'cursor': ?cursor});
    return (
      documents: [
        for (final row in data['documents'] as List)
          (id: row['id'] as String, title: row['title'] as String),
      ],
      next: data['next'] as String?,
    );
  }

  Future<CompanyDeckDocument> open(String id) async =>
      CompanyDeckDocument.fromJson(await _call('openCompanyDeck', {'id': id}));

  Future<CompanyDeckSource> readSource(String name, Uint8List bytes) async {
    final data = await _call('readCompanyDeckSource', {
      'name': name,
      'base64': base64Encode(bytes),
    });
    return (
      text: data['text'] as String?,
      issue: data['issue'] as String?,
      limited: data['limited'] == true,
    );
  }

  Future<CompanyDeckDocument> create(
    String requestId,
    Map<String, String> answers, {
    required bool ai,
  }) async => CompanyDeckDocument.fromJson(
    await _call(ai ? 'generateCompanyDeck' : 'createManualCompanyDeck', {
      'requestId': requestId,
      'answers': answers,
    }),
  );

  Future<CompanyDeckDocument> save(
    CompanyDeckDocument previous,
    List<CompanyDeckSlide> slides,
  ) async => CompanyDeckDocument.fromJson(
    await _call('saveCompanyDeck', {
      'id': previous.id,
      'revision': previous.revision,
      'slides': slides.map((slide) => slide.toJson()).toList(),
    }),
  );

  Future<({String name, Uint8List bytes})> download(
    CompanyDeckDocument document,
    CompanyDeckFormat format,
  ) async {
    final data = await _call('downloadCompanyDeck', {
      'id': document.id,
      'revision': document.revision,
      'format': format.name,
    });
    return (
      name: data['name'] as String,
      bytes: base64Decode(data['base64'] as String),
    );
  }
}
