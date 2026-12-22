import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project_t/services/media_save_service.dart';
import 'package:project_t/widgets/chat_media_widgets.dart';

void main() {
  test('저장 확장자: 서버 형식 → 파일명 → 기본값 순서', () {
    const base = 'https://firebasestorage.googleapis.com/v0/b/x/o/chat_media%2Froom%2F';
    String ext(String url, bool video, [String? type]) =>
        MediaSaveService.fileExtension(url: url, isVideo: video, contentType: type);

    expect(ext('${base}a.mp4?alt=media&token=t', true, 'video/quicktime'), 'mov');
    expect(ext('${base}a.MOV?alt=media&token=t', true, 'application/octet-stream'), 'mov');
    expect(ext('${base}a?alt=media', true), 'mp4');
    expect(ext('${base}a?alt=media', false), 'jpg');
  });

  testWidgets('사진 뷰어에 저장 버튼이 보임', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ChatImageViewerScreen(imageUrl: 'https://example.com/a.jpg')));
    expect(find.byTooltip('사진첩에 저장'), findsOneWidget);
  });
}
