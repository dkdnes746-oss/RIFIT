Future<({String name, String base64})?> pickPdf() async =>
    throw UnsupportedError('파일 선택은 웹에서 이용할 수 있습니다.');
void saveText(String filename, String content) =>
    throw UnsupportedError('웹에서 다운로드해 주세요.');
void savePdf(String filename, String base64) =>
    throw UnsupportedError('웹에서 다운로드해 주세요.');
