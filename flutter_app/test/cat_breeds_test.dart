import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cat_cam/ui/cat_breeds.dart';
import 'package:cat_cam/ui/cat_scene.dart';

void main() {
  testWidgets('render all 20 vector cat breeds and 8 activities cleanly', (tester) async {
    expect(CatBreeds.all.length, 20);
    expect(CatAnimMode.values.length, 8);
    expect({for (final b in CatBreeds.all) b.id}.length, 20);
    for (final g in CatBreedGroup.values) {
      expect(CatBreeds.inGroup(g).length, 4, reason: 'group ${g.name} count');
    }

    const cols = 4;
    const rows = 2;
    const cellW = 240.0;
    const cellH = 175.0;
    final sampleBreeds = [
      CatBreeds.cheeseTabby, // play
      CatBreeds.siamese, // sleep
      CatBreeds.tuxedo, // walk
      CatBreeds.scottishFold, // hospital
      CatBreeds.ragdoll, // home (캣타워 휴식)
      CatBreeds.turkishAngora, // bath (목욕·샤워)
      CatBreeds.bengal, // eat (밥·간식)
      CatBreeds.sphynx, // groom (그루밍)
    ];

    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder, const Rect.fromLTWH(0, 0, cols * cellW, rows * cellH));
    c.drawRect(const Rect.fromLTWH(0, 0, cols * cellW, rows * cellH), Paint()..color = const Color(0xFFF6F8FA));

    // 20종 × 8활동 = 160조합 무결성 검증
    for (final b in CatBreeds.all) {
      for (final m in CatAnimMode.values) {
        VectorCatRenderer.drawActor(c, 420, m, breed: b, overlayOnly: false);
      }
    }

    // 대표 8종 활동 그리드 렌더 (상단 배경 덮어씌우고 깔끔히 배치)
    c.drawRect(const Rect.fromLTWH(0, 0, cols * cellW, rows * cellH), Paint()..color = const Color(0xFFF6F8FA));
    for (var i = 0; i < CatAnimMode.values.length; i++) {
      final mode = CatAnimMode.values[i];
      final b = sampleBreeds[i];
      final col = i % cols;
      final row = i ~/ cols;
      c.save();
      c.translate(col * cellW, row * cellH);
      c.drawRRect(
        RRect.fromLTRBR(8, 8, cellW - 8, cellH - 8, const Radius.circular(16)),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      c.save();
      c.translate(12, 16);
      c.translate(-48, -20);
      VectorCatRenderer.drawActor(c, 420, mode, breed: b, overlayOnly: true);
      c.restore();
      c.restore();
    }

    final pic = recorder.endRecording();
    final bytes = await tester.runAsync(() async {
      final img = await pic.toImage((cols * cellW).toInt(), (rows * cellH).toInt());
      return img.toByteData(format: ui.ImageByteFormat.png);
    });
    expect(bytes, isNotNull);
    expect(bytes!.lengthInBytes, greaterThan(10000));

    final outDir = Platform.environment['CATCAM_PREVIEW_DIR'];
    if (outDir != null && outDir.isNotEmpty) {
      final out = File('$outDir/cat_activities_8.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes.buffer.asUint8List());
    }
  });
}
