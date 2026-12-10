import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:path_drawing/path_drawing.dart';

import 'cat_scene.dart';

/// 20종 코드 벡터 고양이의 대분류.
enum CatBreedGroup {
  tabby('태비 · 줄무늬'),
  patterned('얼룩 · 바이컬러'),
  pointed('포인트 · 샴계'),
  solid('단색 · 클래식'),
  specialty('개성파 · 특수모');

  const CatBreedGroup(this.label);
  final String label;
}

enum CatEarStyle { normal, folded, large, tufted, round }

enum CatBodyStyle { normal, fluffy, chubby, sleek }

enum CatCoatPattern {
  tabby,
  classicSwirl,
  tuxedo,
  calico,
  cow,
  tortie,
  pointMask,
  solid,
  rosette,
  sphynx,
}

/// 코드(Canvas/Path)만으로 그려지는 고양이 품종/모색 스펙.
class CatBreedSpec {
  const CatBreedSpec({
    required this.id,
    required this.name,
    required this.englishName,
    required this.group,
    required this.tagline,
    required this.fur,
    required this.furSecondary,
    required this.muzzle,
    required this.earInner,
    required this.nose,
    required this.cheek,
    required this.eyeLeft,
    required this.eyeRight,
    this.earStyle = CatEarStyle.normal,
    this.bodyStyle = CatBodyStyle.normal,
    this.pattern = CatCoatPattern.solid,
    this.whitePaws = true,
    this.hasRuff = false,
    this.hasVBlaze = false,
    this.hasBib = false,
    this.altRightEarColor,
  });

  final String id;
  final String name;
  final String englishName;
  final CatBreedGroup group;
  final String tagline;

  final Color fur;
  final Color furSecondary;
  final Color muzzle;
  final Color earInner;
  final Color nose;
  final Color cheek;
  final Color eyeLeft;
  final Color eyeRight;

  final CatEarStyle earStyle;
  final CatBodyStyle bodyStyle;
  final CatCoatPattern pattern;
  final bool whitePaws;
  final bool hasRuff;
  final bool hasVBlaze;
  final bool hasBib;
  final Color? altRightEarColor;
}

/// 5개 분류 × 4종 = 총 20종 카탈로그.
abstract final class CatBreeds {
  static const cheeseTabby = CatBreedSpec(
    id: 'cheese_tabby',
    name: '치즈 태비',
    englishName: 'Cheese Tabby',
    group: CatBreedGroup.tabby,
    tagline: '냥캠 기본 오리지널 노랑 줄무늬',
    fur: Color(0xFFFFA940),
    furSecondary: Color(0xFFDF7E1B),
    muzzle: Color(0xFFFFF5E6),
    earInner: Color(0xFFFF95A8),
    nose: Color(0xFFFF7A90),
    cheek: Color(0xFFFF9FB2),
    eyeLeft: Color(0xFF151B24),
    eyeRight: Color(0xFF151B24),
    pattern: CatCoatPattern.tabby,
  );

  static const mackerelTabby = CatBreedSpec(
    id: 'mackerel_tabby',
    name: '고등어 태비',
    englishName: 'Mackerel Tabby',
    group: CatBreedGroup.tabby,
    tagline: '은회색 등 줄무늬와 연두빛 눈',
    fur: Color(0xFF9AA4B2),
    furSecondary: Color(0xFF475161),
    muzzle: Color(0xFFF6F8FA),
    earInner: Color(0xFFFF9EB0),
    nose: Color(0xFFD97282),
    cheek: Color(0xFFFFA8B8),
    eyeLeft: Color(0xFF6BCB77),
    eyeRight: Color(0xFF6BCB77),
    pattern: CatCoatPattern.tabby,
  );

  static const creamTabby = CatBreedSpec(
    id: 'cream_tabby',
    name: '크림 태비',
    englishName: 'Cream Tabby',
    group: CatBreedGroup.tabby,
    tagline: '부드러운 버터크림빛 순한 줄무늬',
    fur: Color(0xFFF7D59C),
    furSecondary: Color(0xFFD99E5B),
    muzzle: Color(0xFFFFFBF2),
    earInner: Color(0xFFFFB2BF),
    nose: Color(0xFFFF8DA0),
    cheek: Color(0xFFFFB8C6),
    eyeLeft: Color(0xFFD98A2B),
    eyeRight: Color(0xFFD98A2B),
    pattern: CatCoatPattern.tabby,
  );

  static const americanShorthair = CatBreedSpec(
    id: 'american_shorthair',
    name: '아메리칸 쇼트헤어',
    englishName: 'American Shorthair',
    group: CatBreedGroup.tabby,
    tagline: '실버 바탕에 굵은 클래식 소용돌이 무늬',
    fur: Color(0xFFC5CCD6),
    furSecondary: Color(0xFF3E4652),
    muzzle: Color(0xFFF4F6F9),
    earInner: Color(0xFFFFA3B5),
    nose: Color(0xFFC45C6E),
    cheek: Color(0xFFFFA8B8),
    eyeLeft: Color(0xFF3CB371),
    eyeRight: Color(0xFF3CB371),
    bodyStyle: CatBodyStyle.chubby,
    pattern: CatCoatPattern.classicSwirl,
    whitePaws: false,
  );

  static const calico = CatBreedSpec(
    id: 'calico',
    name: '삼색이',
    englishName: 'Calico',
    group: CatBreedGroup.patterned,
    tagline: '흰 털 위 치즈·검정 패치와 짝짝이 귀',
    fur: Color(0xFFFDFBF7),
    furSecondary: Color(0xFFFF9436),
    muzzle: Color(0xFF2D333D), // 세 번째 색상(다크 패치)으로 활용
    earInner: Color(0xFFFF9DB0),
    nose: Color(0xFFFF7A90),
    cheek: Color(0xFFFFA6B8),
    eyeLeft: Color(0xFF151B24),
    eyeRight: Color(0xFF151B24),
    pattern: CatCoatPattern.calico,
    altRightEarColor: Color(0xFF2D333D),
  );

  static const tuxedo = CatBreedSpec(
    id: 'tuxedo',
    name: '턱시도',
    englishName: 'Tuxedo',
    group: CatBreedGroup.patterned,
    tagline: '까만 정장에 하얀 턱받이와 양말',
    fur: Color(0xFF272D38),
    furSecondary: Color(0xFF141820),
    muzzle: Color(0xFFFFFFFF),
    earInner: Color(0xFF545E6E),
    nose: Color(0xFF424A58),
    cheek: Color(0xFFFF8AA0),
    eyeLeft: Color(0xFFFFC947),
    eyeRight: Color(0xFFFFC947),
    pattern: CatCoatPattern.tuxedo,
    hasBib: true,
  );

  static const cow = CatBreedSpec(
    id: 'cow',
    name: '젖소 냥이',
    englishName: 'Cow Cat',
    group: CatBreedGroup.patterned,
    tagline: '순백 위 동글동글 먹색 얼룩무늬',
    fur: Color(0xFFFAFAFA),
    furSecondary: Color(0xFF252A33),
    muzzle: Color(0xFFFFFFFF),
    earInner: Color(0xFFFFA3B5),
    nose: Color(0xFF252A33),
    cheek: Color(0xFFFFA8B8),
    eyeLeft: Color(0xFF151B24),
    eyeRight: Color(0xFF151B24),
    pattern: CatCoatPattern.cow,
    altRightEarColor: Color(0xFF252A33),
  );

  static const tortoiseshell = CatBreedSpec(
    id: 'tortoiseshell',
    name: '카오스 (거북이)',
    englishName: 'Tortoiseshell',
    group: CatBreedGroup.patterned,
    tagline: '진한 코코아 털 속 호박·금빛 브린들 얼룩',
    fur: Color(0xFF3E3028),
    furSecondary: Color(0xFFE38B29),
    muzzle: Color(0xFFF3C677),
    earInner: Color(0xFF8C6B5D),
    nose: Color(0xFF2E221D),
    cheek: Color(0xFFE68A6E),
    eyeLeft: Color(0xFFF5A623),
    eyeRight: Color(0xFFF5A623),
    pattern: CatCoatPattern.tortie,
    whitePaws: false,
  );

  static const siamese = CatBreedSpec(
    id: 'siamese',
    name: '샴',
    englishName: 'Siamese',
    group: CatBreedGroup.pointed,
    tagline: '우아한 크림 털·다크 씰포인트·사파이어 눈',
    fur: Color(0xFFF3E6D3),
    furSecondary: Color(0xFF4A3428),
    muzzle: Color(0xFF4A3428),
    earInner: Color(0xFF3B281E),
    nose: Color(0xFF2C1D16),
    cheek: Color(0xFFC99D88),
    eyeLeft: Color(0xFF4CA8FF),
    eyeRight: Color(0xFF4CA8FF),
    earStyle: CatEarStyle.large,
    bodyStyle: CatBodyStyle.sleek,
    pattern: CatCoatPattern.pointMask,
    whitePaws: false,
  );

  static const ragdoll = CatBreedSpec(
    id: 'ragdoll',
    name: '랙돌',
    englishName: 'Ragdoll',
    group: CatBreedGroup.pointed,
    tagline: '역V자 흰 무늬와 풍성한 갈기·푸른 눈',
    fur: Color(0xFFF7F5F2),
    furSecondary: Color(0xFF6B5344),
    muzzle: Color(0xFFFFFFFF),
    earInner: Color(0xFF8C7364),
    nose: Color(0xFFFF8DA0),
    cheek: Color(0xFFFFB2C2),
    eyeLeft: Color(0xFF4FA8FF),
    eyeRight: Color(0xFF4FA8FF),
    bodyStyle: CatBodyStyle.fluffy,
    pattern: CatCoatPattern.pointMask,
    hasRuff: true,
    hasVBlaze: true,
  );

  static const birman = CatBreedSpec(
    id: 'birman',
    name: '버만',
    englishName: 'Birman',
    group: CatBreedGroup.pointed,
    tagline: '샴페인 아이보리 모피에 새하얀 발 장갑',
    fur: Color(0xFFF5EAD8),
    furSecondary: Color(0xFF5D4436),
    muzzle: Color(0xFFFFFFFF),
    earInner: Color(0xFF705547),
    nose: Color(0xFF3E2B22),
    cheek: Color(0xFFDDA898),
    eyeLeft: Color(0xFF3B82F6),
    eyeRight: Color(0xFF3B82F6),
    bodyStyle: CatBodyStyle.fluffy,
    pattern: CatCoatPattern.pointMask,
    whitePaws: true,
    hasRuff: true,
  );

  static const himalayan = CatBreedSpec(
    id: 'himalayan',
    name: '히말라얀',
    englishName: 'Himalayan',
    group: CatBreedGroup.pointed,
    tagline: '둥근 복슬 체형에 에스프레소 마스크 포인트',
    fur: Color(0xFFFDF8EE),
    furSecondary: Color(0xFF3A2820),
    muzzle: Color(0xFF3A2820),
    earInner: Color(0xFF2B1C16),
    nose: Color(0xFF241712),
    cheek: Color(0xFFB38678),
    eyeLeft: Color(0xFF59B4FF),
    eyeRight: Color(0xFF59B4FF),
    earStyle: CatEarStyle.round,
    bodyStyle: CatBodyStyle.fluffy,
    pattern: CatCoatPattern.pointMask,
    whitePaws: false,
    hasRuff: true,
  );

  static const russianBlue = CatBreedSpec(
    id: 'russian_blue',
    name: '러시안 블루',
    englishName: 'Russian Blue',
    group: CatBreedGroup.solid,
    tagline: '은빛 도는 블루그레이 모피와 에메랄드 눈',
    fur: Color(0xFF6D7B8D),
    furSecondary: Color(0xFF525F70),
    muzzle: Color(0xFF8B99AB),
    earInner: Color(0xFF9E8799),
    nose: Color(0xFF475363),
    cheek: Color(0xFF9EAAC0),
    eyeLeft: Color(0xFF2ECC71),
    eyeRight: Color(0xFF2ECC71),
    bodyStyle: CatBodyStyle.sleek,
    pattern: CatCoatPattern.solid,
    whitePaws: false,
  );

  static const bombay = CatBreedSpec(
    id: 'bombay',
    name: '봄베이 블랙',
    englishName: 'Bombay',
    group: CatBreedGroup.solid,
    tagline: '작은 흑표범 같은 윤기와 구리빛 금안',
    fur: Color(0xFF1F242D),
    furSecondary: Color(0xFF12151B),
    muzzle: Color(0xFF2B313D),
    earInner: Color(0xFF3B4252),
    nose: Color(0xFF111318),
    cheek: Color(0xFF474E5E),
    eyeLeft: Color(0xFFFFB020),
    eyeRight: Color(0xFFFFB020),
    pattern: CatCoatPattern.solid,
    whitePaws: false,
  );

  static const turkishAngora = CatBreedSpec(
    id: 'turkish_angora',
    name: '터키시 앙고라 (오드아이)',
    englishName: 'Turkish Angora',
    group: CatBreedGroup.solid,
    tagline: '순백 장모에 파랑·노랑 양쪽 눈이 다른 오드아이',
    fur: Color(0xFFFCFCFD),
    furSecondary: Color(0xFFE5EAF0),
    muzzle: Color(0xFFFFFFFF),
    earInner: Color(0xFFFFA8BA),
    nose: Color(0xFFFF889E),
    cheek: Color(0xFFFFB6C4),
    eyeLeft: Color(0xFF3B9EFF),
    eyeRight: Color(0xFFFFC133),
    bodyStyle: CatBodyStyle.fluffy,
    pattern: CatCoatPattern.solid,
    hasRuff: true,
  );

  static const britishShorthair = CatBreedSpec(
    id: 'british_shorthair',
    name: '브리티시 쇼트헤어',
    englishName: 'British Shorthair',
    group: CatBreedGroup.solid,
    tagline: '통통한 곰돌이 볼살과 호박빛 코퍼 눈',
    fur: Color(0xFF7D8997),
    furSecondary: Color(0xFF5D6875),
    muzzle: Color(0xFF9AA5B2),
    earInner: Color(0xFF8E828E),
    nose: Color(0xFF505966),
    cheek: Color(0xFFABA0AE),
    eyeLeft: Color(0xFFE67E22),
    eyeRight: Color(0xFFE67E22),
    earStyle: CatEarStyle.round,
    bodyStyle: CatBodyStyle.chubby,
    pattern: CatCoatPattern.solid,
    whitePaws: false,
  );

  static const scottishFold = CatBreedSpec(
    id: 'scottish_fold',
    name: '스코티시 폴드',
    englishName: 'Scottish Fold',
    group: CatBreedGroup.specialty,
    tagline: '앞으로 쏙 접힌 작은 귀와 동글동글 얼굴',
    fur: Color(0xFFE6DFD5),
    furSecondary: Color(0xFFB5AA9B),
    muzzle: Color(0xFFFFFCF7),
    earInner: Color(0xFFFFA3B5),
    nose: Color(0xFFFF889E),
    cheek: Color(0xFFFFB5C2),
    eyeLeft: Color(0xFFD9822B),
    eyeRight: Color(0xFFD9822B),
    earStyle: CatEarStyle.folded,
    bodyStyle: CatBodyStyle.chubby,
    pattern: CatCoatPattern.tabby,
  );

  static const persian = CatBreedSpec(
    id: 'persian',
    name: '페르시안 친칠라',
    englishName: 'Persian Chinchilla',
    group: CatBreedGroup.specialty,
    tagline: '풍성한 갈기와 은백색 솜사탕 같은 몸매',
    fur: Color(0xFFF3F6FA),
    furSecondary: Color(0xFFBCC5D1),
    muzzle: Color(0xFFFFFFFF),
    earInner: Color(0xFFFFAFC0),
    nose: Color(0xFFE57388),
    cheek: Color(0xFFFFB5C4),
    eyeLeft: Color(0xFF28B485),
    eyeRight: Color(0xFF28B485),
    earStyle: CatEarStyle.round,
    bodyStyle: CatBodyStyle.fluffy,
    pattern: CatCoatPattern.solid,
    hasRuff: true,
  );

  static const bengal = CatBreedSpec(
    id: 'bengal',
    name: '뱅갈',
    englishName: 'Bengal',
    group: CatBreedGroup.specialty,
    tagline: '황금빛 털 위 야생 표범 로제트 무늬',
    fur: Color(0xFFF0A23B),
    furSecondary: Color(0xFF5C3314),
    muzzle: Color(0xFFFFF0D9),
    earInner: Color(0xFFE6917A),
    nose: Color(0xFFC45C46),
    cheek: Color(0xFFE89A84),
    eyeLeft: Color(0xFF39B56B),
    eyeRight: Color(0xFF39B56B),
    pattern: CatCoatPattern.rosette,
    whitePaws: false,
  );

  static const sphynx = CatBreedSpec(
    id: 'sphynx',
    name: '스핑크스',
    englishName: 'Sphynx',
    group: CatBreedGroup.specialty,
    tagline: '매끈한 복숭아 피부·큼직한 귀·주름 포인트',
    fur: Color(0xFFF2CFC2),
    furSecondary: Color(0xFFC99684),
    muzzle: Color(0xFFFBE7DF),
    earInner: Color(0xFFE89898),
    nose: Color(0xFFDF8288),
    cheek: Color(0xFFF0969E),
    eyeLeft: Color(0xFF4CA8FF),
    eyeRight: Color(0xFF4CA8FF),
    earStyle: CatEarStyle.large,
    bodyStyle: CatBodyStyle.sleek,
    pattern: CatCoatPattern.sphynx,
    whitePaws: false,
  );

  static const List<CatBreedSpec> all = [
    // 태비
    cheeseTabby,
    mackerelTabby,
    creamTabby,
    americanShorthair,
    // 얼룩/바이컬러
    calico,
    tuxedo,
    cow,
    tortoiseshell,
    // 포인트
    siamese,
    ragdoll,
    birman,
    himalayan,
    // 단색/클래식
    russianBlue,
    bombay,
    turkishAngora,
    britishShorthair,
    // 개성파
    scottishFold,
    persian,
    bengal,
    sphynx,
  ];

  static CatBreedSpec byId(String? id) {
    if (id == null || id == 'classic') return cheeseTabby;
    for (final b in all) {
      if (b.id == id) return b;
    }
    return cheeseTabby;
  }

  static List<CatBreedSpec> inGroup(CatBreedGroup group) =>
      [for (final b in all) if (b.group == group) b];
}

/// [CatBreedSpec]을 기반으로 4가지 상태(`play / sleep / walk / hospital`)를
/// 순수 코드 벡터(Canvas/Path)로 그려내는 범용 렌더러.
abstract final class VectorCatRenderer {
  static const _ink = Color(0xFF151B24);
  static const _toy = Color(0xFF59A5FF);
  static const _toy2 = Color(0xFF3182F6);
  static final _paths = <String, Path>{};
  static Path _path(String d) => _paths.putIfAbsent(d, () => parseSvgPathData(d));

  static void drawActor(
    Canvas c,
    int ms,
    CatAnimMode mode, {
    required CatBreedSpec breed,
    required bool overlayOnly,
  }) {
    switch (mode) {
      case CatAnimMode.play:
        _drawPlay(c, ms, breed: breed, overlayOnly: overlayOnly);
      case CatAnimMode.sleep:
        _drawSleep(c, ms, breed: breed);
      case CatAnimMode.walk:
        _drawWalk(c, ms, breed: breed, overlayOnly: overlayOnly);
      case CatAnimMode.hospital:
        _drawHospital(c, ms, breed: breed, overlayOnly: overlayOnly);
      case CatAnimMode.home:
        _drawHome(c, ms, breed: breed, overlayOnly: overlayOnly);
      case CatAnimMode.bath:
        _drawBath(c, ms, breed: breed, overlayOnly: overlayOnly);
      case CatAnimMode.eat:
        _drawEat(c, ms, breed: breed, overlayOnly: overlayOnly);
      case CatAnimMode.groom:
        _drawGroom(c, ms, breed: breed, overlayOnly: overlayOnly);
    }
  }

  static Color _pawColor(CatBreedSpec b) {
    if (b.pattern == CatCoatPattern.pointMask && !b.whitePaws) return b.furSecondary;
    if (b.whitePaws) return b.pattern == CatCoatPattern.calico ? const Color(0xFFFFFFFF) : b.muzzle;
    return b.fur;
  }

  static Color _tailColor(CatBreedSpec b) {
    if (b.pattern == CatCoatPattern.pointMask) return b.furSecondary;
    if (b.pattern == CatCoatPattern.calico || b.pattern == CatCoatPattern.cow) return b.furSecondary;
    return b.fur;
  }

  // ---------------- 몸통 무늬 공통 헬퍼 ----------------

  static void _drawTorsoMarkings(Canvas c, CatBreedSpec b, {bool compact = false}) {
    final p = Paint()..isAntiAlias = true;
    switch (b.pattern) {
      case CatCoatPattern.tabby:
        _stroke(c, 'M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0', b.furSecondary, 3);
      case CatCoatPattern.classicSwirl:
        _stroke(c, 'M148,103 q10,-8 20,0 M170,99 q10,-8 20,0', b.furSecondary, 3.6);
        c.drawOval(
          const Rect.fromLTRB(158, 108, 192, 134),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2
            ..color = b.furSecondary,
        );
        c.drawCircle(const Offset(175, 121), 5, p..color = b.furSecondary);
      case CatCoatPattern.tuxedo:
        if (b.hasBib) {
          c.drawOval(const Rect.fromLTRB(128, 104, 154, 136), p..color = b.muzzle);
        }
      case CatCoatPattern.calico:
        c.drawOval(const Rect.fromLTRB(156, 95, 194, 124), p..color = b.furSecondary);
        c.drawOval(const Rect.fromLTRB(176, 110, 212, 138), p..color = b.muzzle);
        c.drawOval(const Rect.fromLTRB(142, 112, 166, 130), p..color = b.furSecondary);
      case CatCoatPattern.cow:
        c.drawOval(const Rect.fromLTRB(152, 98, 182, 126), p..color = b.furSecondary);
        c.drawOval(const Rect.fromLTRB(184, 108, 210, 132), p..color = b.furSecondary);
        c.drawCircle(const Offset(146, 125), 7, p..color = b.furSecondary);
      case CatCoatPattern.tortie:
        p.color = b.furSecondary;
        c.drawOval(const Rect.fromLTRB(150, 102, 166, 115), p);
        c.drawOval(const Rect.fromLTRB(175, 98, 194, 114), p);
        c.drawOval(const Rect.fromLTRB(162, 120, 180, 134), p);
        c.drawOval(const Rect.fromLTRB(190, 118, 206, 131), p);
        c.drawCircle(const Offset(170, 110), 4.5, p..color = b.muzzle);
      case CatCoatPattern.rosette:
        for (final o in const [
          Offset(154, 112),
          Offset(174, 106),
          Offset(192, 116),
          Offset(164, 126),
          Offset(183, 128),
        ]) {
          c.drawCircle(o, 6.2, p..color = b.furSecondary);
          c.drawCircle(o, 3.2, p..color = const Color(0xFFD68227));
        }
      case CatCoatPattern.sphynx:
        _stroke(
          c,
          'M146,102 q10,4 20,0 M152,110 q12,4 24,0 M182,102 q8,4 16,0',
          b.furSecondary.withValues(alpha: 0.55),
          1.6,
        );
      case CatCoatPattern.pointMask:
      case CatCoatPattern.solid:
        if (b.id == 'persian') {
          _stroke(c, 'M152,102 q10,-4 20,0 M174,100 q10,-4 20,0', b.furSecondary, 2.2);
        }
        if (b.hasRuff) {
          final ruffColor =
              (b.pattern == CatCoatPattern.pointMask && b.muzzle == b.furSecondary) ? const Color(0xFFFFF8EE) : b.muzzle;
          c.drawOval(
            compact ? const Rect.fromLTRB(126, 104, 156, 136) : const Rect.fromLTRB(124, 102, 158, 138),
            p..color = ruffColor,
          );
        }
    }
  }

  // ---------------- 1. 놀고 있는 고양이 ----------------

  static void _drawPlay(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final tail = _pingPong(ms, 1600, -8, 14);
    final wand = _pingPong(ms, 2400, -9, 13);
    final pupilX = _pingPong(ms, 2400, -1.8, 1.2);
    final pupilY = _pingPong(ms, 2400, -1, -2);
    final ballX = _pingPong(ms, 2400, 72, 98);
    final ballSpin = _pingPong(ms, 2400, -210, 0);
    final paw = _keyframes(ms, 2400, const [0, 720, 1080, 1320, 1560, 1920, 2400], const [0, 0, -62, -48, -70, 0, 0]);
    final head = _keyframes(ms, 2400, const [0, 1080, 1560, 2400], const [0, -7, -7, 0]);
    final wiggle = _keyframes(ms, 2400, const [0, 720, 960, 1680, 2400], const [0, 0, -3, -3, 0]);

    p.color = overlayOnly ? const Color.fromARGB(42, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(108, 140, 228, 151), p);
    c.drawOval(Rect.fromLTRB(ballX - 9, 143, ballX + 9, 149), p);

    // 낚싯대
    c.save();
    if (overlayOnly) {
      _rotate(c, wand, 62, 30);
      _stroke(c, 'M56,28 L68,38', const Color(0xFF8B95A1), 3.2);
      c.drawCircle(const Offset(56, 28), 2.8, p..color = _toy2);
      c.drawLine(
        const Offset(68, 38),
        const Offset(72, 58),
        Paint()
          ..color = const Color.fromARGB(210, 180, 190, 205)
          ..strokeWidth = 1.3,
      );
      c.translate(72, 62);
    } else {
      _rotate(c, wand, 70, -6);
      c.drawLine(
        const Offset(70, -6),
        const Offset(70, 52),
        Paint()
          ..color = const Color.fromARGB(204, 255, 250, 243)
          ..strokeWidth = 1.2,
      );
      c.translate(70, 56);
    }
    _oval(c, -5, 6, 4, 10.5, const Color(0xFFFF7E95), 20);
    _oval(c, 5, 6, 4, 10.5, _toy, -20);
    _oval(c, 0, 7.5, 3.5, 11.5, const Color(0xFFFFC247));
    c.drawCircle(const Offset(0, -1), 3.8, p..color = const Color(0xFFFFC247));
    c.restore();

    // 꼬리 (체형에 따라 두께 다름)
    c.save();
    _rotate(c, tail, 208, 128);
    if (breed.bodyStyle == CatBodyStyle.fluffy) {
      _stroke(c, 'M205,123 C232,118 240,94 230,78', _tailColor(breed), 14);
    } else if (breed.bodyStyle == CatBodyStyle.sleek) {
      _stroke(c, 'M206,125 C235,120 245,92 232,74', _tailColor(breed), 6.5);
    } else {
      _fill(c, 'M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z', _tailColor(breed));
    }
    c.restore();

    // 몸통
    c.save();
    c.translate(0, wiggle);
    final torsoRect = switch (breed.bodyStyle) {
      CatBodyStyle.chubby => const Rect.fromLTRB(124, 90, 220, 147),
      CatBodyStyle.sleek => const Rect.fromLTRB(132, 97, 212, 145),
      CatBodyStyle.fluffy => const Rect.fromLTRB(124, 92, 219, 147),
      CatBodyStyle.normal => const Rect.fromLTRB(128, 94, 216, 146),
    };
    c.drawOval(torsoRect, p..color = breed.fur);
    if (breed.fur.computeLuminance() > 0.85) {
      c.drawOval(
        torsoRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFD0D7E2),
      );
    }
    _drawTorsoMarkings(c, breed);
    c.drawOval(const Rect.fromLTRB(182, 134, 210, 146), p..color = _pawColor(breed));
    c.drawOval(const Rect.fromLTRB(137, 134, 159, 146), p..color = _pawColor(breed));
    c.restore();

    // 앞발
    c.save();
    _rotate(c, paw, 128, 112);
    final armColor = breed.pattern == CatCoatPattern.pointMask ? breed.furSecondary : breed.fur;
    c.drawRRect(RRect.fromLTRBR(120, 108, 135, 142, const Radius.circular(7.5)), p..color = armColor);
    c.drawOval(const Rect.fromLTRB(118.5, 134, 136.5, 146), p..color = _pawColor(breed));
    c.restore();

    // 머리
    _drawHead(
      c,
      breed: breed,
      pivotX: 122,
      pivotY: 100,
      rot: head,
      pupilX: pupilX,
      pupilY: pupilY,
      closedEyes: false,
      whiskerColor: overlayOnly ? const Color.fromARGB(220, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );

    // 털실 공
    c.save();
    c.translate(ballX, 145);
    c.rotate(_rad(ballSpin));
    c.drawCircle(const Offset(0, -9), 9, p..color = _toy);
    _stroke(c, 'M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1', const Color(0xFF2563EB), 1.4);
    c.restore();
  }

  // ---------------- 2. 자는 고양이 ----------------

  static void _drawSleep(Canvas c, int ms, {required CatBreedSpec breed}) {
    final p = Paint()..isAntiAlias = true;
    final breath = _pingPong(ms, 3200, 0, 1);
    final tail = _pingPong(ms, 3800, -24, -15);
    final zFloat = (ms % 2800) / 2800.0;

    c.drawOval(const Rect.fromLTRB(80, 137, 244, 152), p..color = const Color.fromARGB(45, 20, 26, 36));
    c.drawOval(const Rect.fromLTRB(84, 128, 240, 150), p..color = const Color(0xFFCFD9E6));
    c.drawOval(const Rect.fromLTRB(91, 126, 233, 145), p..color = const Color(0xFFEBF1F8));

    c.save();
    _rotate(c, tail, 206, 132);
    if (breed.bodyStyle == CatBodyStyle.fluffy) {
      _stroke(c, 'M203,128 C230,126 238,108 228,94', _tailColor(breed), 13);
    } else if (breed.bodyStyle == CatBodyStyle.sleek) {
      _stroke(c, 'M204,129 C232,126 240,106 228,92', _tailColor(breed), 6);
    } else {
      _fill(c, 'M204,132 C232,130 240,108 228,94 C224,89 218,93 221,98 C227,108 221,121 202,124 Z', _tailColor(breed));
    }
    c.restore();

    c.drawOval(Rect.fromLTRB(124, 98 - breath * 2.8, 218, 143), p..color = breed.fur);
    _drawTorsoMarkings(c, breed, compact: true);

    c.drawOval(const Rect.fromLTRB(108, 131, 130, 142), p..color = _pawColor(breed));
    c.drawOval(const Rect.fromLTRB(132, 132, 152, 142), p..color = _pawColor(breed));

    c.save();
    c.translate(4, 10 - breath * 1.0);
    _drawHead(
      c,
      breed: breed,
      pivotX: 122,
      pivotY: 100,
      rot: -7,
      pupilX: 0,
      pupilY: 0,
      closedEyes: true,
      whiskerColor: const Color.fromARGB(200, 140, 150, 165),
    );
    final bubbleR = 2.4 + breath * 3.6;
    final bx = 104.0 - breath * 2.0;
    final by = 99.0 - breath * 1.5;
    c.drawCircle(Offset(bx, by), bubbleR, p..color = const Color.fromARGB(135, 210, 234, 255));
    c.drawCircle(
      Offset(bx, by),
      bubbleR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color.fromARGB(210, 255, 255, 255),
    );
    c.drawCircle(Offset(bx - bubbleR * 0.32, by - bubbleR * 0.32), 1.1, p..color = const Color(0xFFFFFFFF));
    c.restore();

    final z1Y = 58 - zFloat * 14;
    final z1Alpha = ((1 - (zFloat * 2 - 1).abs()) * 230).round().clamp(40, 230);
    _stroke(c, 'M158,$z1Y h9 l-9,9 h9', Color.fromARGB(z1Alpha, 107, 124, 255), 2.3);
    final z2Phase = ((ms + 1400) % 2800) / 2800.0;
    final z2Y = 46 - z2Phase * 12;
    final z2Alpha = ((1 - (z2Phase * 2 - 1).abs()) * 210).round().clamp(30, 210);
    _stroke(c, 'M174,$z2Y h6.5 l-6.5,6.5 h6.5', Color.fromARGB(z2Alpha, 120, 165, 255), 1.9);
  }

  // ---------------- 3. 산책 중인 고양이 ----------------

  static void _drawWalk(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final phase = ((ms % 860) / 860.0) * 2 * math.pi;
    final swing = math.sin(phase) * 21.0;
    final bob = -math.sin(phase).abs() * 4.0;
    final tail = _pingPong(ms, 860, 6, 18);

    p.color = overlayOnly ? const Color.fromARGB(40, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(110, 142, 222, 150), p);

    final leaf1X = 92.0 + ((ms ~/ 18) % 145);
    final leaf2X = 92.0 + (((ms + 1300) ~/ 18) % 145);
    _ovalAt(c, leaf1X, 145, 4.5, 2.2, const Color(0xFF2EB875), -15);
    _ovalAt(c, leaf2X, 147, 3.8, 1.9, const Color(0xFF5CD699), 12);

    _drawWalkLeg(c, breed: breed, x: 140, y: 122 + bob, angle: swing, dark: true);
    _drawWalkLeg(c, breed: breed, x: 186, y: 122 + bob, angle: -swing, dark: true);

    c.save();
    c.translate(0, bob);
    _rotate(c, tail, 204, 112);
    if (breed.bodyStyle == CatBodyStyle.fluffy) {
      _stroke(c, 'M202,110 C224,102 234,74 224,56', _tailColor(breed), 13);
    } else if (breed.bodyStyle == CatBodyStyle.sleek) {
      _stroke(c, 'M202,112 C226,102 236,72 225,54', _tailColor(breed), 6);
    } else {
      _fill(c, 'M202,114 C224,104 236,74 226,55 C222,49 215,53 218,60 C224,74 216,96 200,104 Z', _tailColor(breed));
    }
    c.restore();

    c.save();
    c.translate(0, bob);
    c.drawOval(const Rect.fromLTRB(126, 92, 212, 136), p..color = breed.fur);
    _drawTorsoMarkings(c, breed, compact: true);
    _stroke(c, 'M134,98 C132,114 136,126 146,132 M148,94 C150,112 148,124 144,132', const Color(0xFF2EB875), 3.6);
    c.drawCircle(const Offset(131, 118), 3.6, p..color = const Color(0xFFFFC233));
    c.drawCircle(const Offset(131, 118.5), 1.1, p..color = const Color(0xFFB87400));
    c.restore();

    _drawWalkLeg(c, breed: breed, x: 128, y: 122 + bob, angle: -swing, dark: false);
    _drawWalkLeg(c, breed: breed, x: 196, y: 122 + bob, angle: swing, dark: false);

    c.save();
    c.translate(0, bob * 0.85);
    _drawHead(
      c,
      breed: breed,
      pivotX: 122,
      pivotY: 98,
      rot: 3,
      pupilX: -1.6,
      pupilY: -1.2,
      closedEyes: false,
      whiskerColor: overlayOnly ? const Color.fromARGB(220, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );
    c.restore();

    final bx = 68 + math.sin(ms / 360.0) * 5.0;
    final by = 62 + math.cos(ms / 280.0) * 6.0;
    final flap = 0.42 + _pingPong(ms, 240, 0, 0.58);
    c.save();
    c.translate(bx, by);
    c.scale(flap, 1);
    c.drawOval(const Rect.fromLTRB(-8, -7, 0, 2), p..color = const Color(0xFFFFC83D));
    c.drawOval(const Rect.fromLTRB(0, -7, 8, 2), p);
    c.drawOval(const Rect.fromLTRB(-6, 0, 0, 6.5), p..color = const Color(0xFFFF7E95));
    c.drawOval(const Rect.fromLTRB(0, 0, 6, 6.5), p);
    c.restore();
  }

  static void _drawWalkLeg(
    Canvas c, {
    required CatBreedSpec breed,
    required double x,
    required double y,
    required double angle,
    required bool dark,
  }) {
    final p = Paint()..isAntiAlias = true;
    final legCol = dark
        ? Color.lerp(breed.fur, const Color(0xFF000000), 0.16)!
        : (breed.pattern == CatCoatPattern.pointMask ? breed.furSecondary : breed.fur);
    c.save();
    _rotate(c, angle, x + 5.5, y);
    c.drawRRect(RRect.fromLTRBR(x, y, x + 11, y + 23, const Radius.circular(5.5)), p..color = legCol);
    c.drawOval(Rect.fromLTRB(x - 1, y + 18, x + 12, y + 25), p..color = _pawColor(breed));
    c.restore();
  }

  // ---------------- 4. 병원 간 고양이 ----------------

  static void _drawHospital(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final tail = _pingPong(ms, 2600, -12, 2);
    final head = _pingPong(ms, 3000, -2.5, 3.5);
    final pupilX = _pingPong(ms, 3000, -1.8, 1.5);
    final blinkCycle = ms % 2800;
    final blink = blinkCycle >= 2620 && blinkCycle <= 2780;
    final heartPulse = _pingPong(ms, 1200, 0.9, 1.14);
    final heartBob = _pingPong(ms, 1800, -3, 3);

    p.color = overlayOnly ? const Color.fromARGB(42, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(118, 141, 218, 150), p);
    c.drawOval(const Rect.fromLTRB(58, 142, 92, 149), p);

    c.drawRRect(RRect.fromLTRBR(69, 112, 81, 120, const Radius.circular(3)), p..color = const Color(0xFFD0D8E4));
    c.drawRRect(RRect.fromLTRBR(59, 117, 91, 144, const Radius.circular(6)), p..color = const Color(0xFFF2F5FA));
    c.drawRRect(RRect.fromLTRBR(59, 136, 91, 144, const Radius.circular(5)), p..color = const Color(0xFFDCE3EE));
    c.drawRRect(RRect.fromLTRBR(73, 123.5, 77, 136.5, const Radius.circular(1.5)), p..color = const Color(0xFFF04452));
    c.drawRRect(RRect.fromLTRBR(68.5, 128, 81.5, 132, const Radius.circular(1.5)), p..color = const Color(0xFFF04452));

    c.save();
    _rotate(c, tail, 198, 134);
    _fill(
      c,
      'M196,134 C222,132 228,112 218,98 C214,93 208,97 211,102 C217,112 211,124 194,126 Z',
      _tailColor(breed),
    );
    c.restore();

    c.drawOval(const Rect.fromLTRB(126, 98, 202, 146), p..color = breed.fur);
    c.drawOval(const Rect.fromLTRB(140, 108, 174, 142), p..color = breed.muzzle);
    c.drawOval(const Rect.fromLTRB(124, 135, 143, 146), p..color = _pawColor(breed));
    c.drawOval(const Rect.fromLTRB(146, 135, 165, 146), p..color = _pawColor(breed));

    c.save();
    _rotate(c, head, 126, 98);
    c.drawOval(const Rect.fromLTRB(82, 54, 170, 122), p..color = const Color.fromARGB(115, 196, 224, 255));
    c.drawOval(
      const Rect.fromLTRB(82, 54, 170, 122),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color.fromARGB(190, 106, 174, 255),
    );
    c.restore();

    _drawHead(
      c,
      breed: breed,
      pivotX: 126,
      pivotY: 98,
      rot: head,
      pupilX: pupilX,
      pupilY: -0.8,
      closedEyes: blink,
      whiskerColor: const Color.fromARGB(200, 135, 148, 165),
      hasBandage: true,
    );

    c.save();
    _rotate(c, head, 126, 98);
    _fill(
      c,
      'M90,98 C100,122 150,122 160,98 L149,104 C139,116 111,116 101,104 Z',
      const Color.fromARGB(165, 225, 240, 255),
    );
    _stroke(c, 'M90,98 C100,122 150,122 160,98', const Color.fromARGB(210, 96, 168, 255), 1.6);
    c.restore();

    c.save();
    c.translate(172, 52 + heartBob);
    c.scale(heartPulse);
    _fill(
      c,
      'M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z',
      const Color(0xFFF04452),
    );
    c.restore();
  }

  // ---------------- 5. 집 / 캣타워에서 쉬는 고양이 ----------------

  static void _drawHome(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final tail = _pingPong(ms, 2800, -7, 8);
    final pomSwing = _pingPong(ms, 2200, -10, 10);
    final blinkCycle = ms % 3200;
    final blink = blinkCycle >= 2950 && blinkCycle <= 3140;
    final pupilX = _pingPong(ms, 3400, -1.5, 1.5);

    p.color = overlayOnly ? const Color.fromARGB(40, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(90, 142, 236, 152), p);

    // 캣타워 기둥 + 바닥판
    c.drawRRect(RRect.fromLTRBR(94, 134, 234, 148, const Radius.circular(6)), p..color = const Color(0xFFD6A87C));
    c.drawRRect(RRect.fromLTRBR(94, 134, 234, 139, const Radius.circular(4)), p..color = const Color(0xFFF2E6D5));
    c.drawRRect(RRect.fromLTRBR(116, 108, 129, 136, const Radius.circular(3)), p..color = const Color(0xFFC49263));
    c.drawRRect(RRect.fromLTRBR(196, 108, 209, 136, const Radius.circular(3)), p..color = const Color(0xFFC49263));
    // 스크래쳐 로프 줄무늬
    for (var sy = 113.0; sy <= 131.0; sy += 6.0) {
      c.drawLine(Offset(117, sy), Offset(128, sy), Paint()..color = const Color(0xFF9E7047)..strokeWidth = 1.6);
      c.drawLine(Offset(197, sy), Offset(208, sy), Paint()..color = const Color(0xFF9E7047)..strokeWidth = 1.6);
    }

    // 캣타워 상단 선반
    c.drawRRect(RRect.fromLTRBR(98, 99, 234, 111, const Radius.circular(5.5)), p..color = const Color(0xFFD6A87C));
    c.drawRRect(RRect.fromLTRBR(98, 96, 234, 103, const Radius.circular(4)), p..color = const Color(0xFFF5EBDC));

    // 매달린 폼폼 방울 장난감
    c.save();
    _rotate(c, pomSwing, 224, 110);
    c.drawLine(const Offset(224, 110), const Offset(224, 128), Paint()..color = const Color(0xFF9CA3AF)..strokeWidth = 1.4);
    c.drawCircle(const Offset(224, 131), 5.5, p..color = _toy);
    c.restore();

    // 선반 위 느긋한 꼬리
    c.save();
    _rotate(c, tail, 206, 94);
    _fill(
      c,
      'M204,94 C228,96 234,116 226,128 C223,133 217,129 219,124 C224,114 218,103 202,102 Z',
      _tailColor(breed),
    );
    c.restore();

    // 캣타워 위 식빵 자세 몸통 (발이 선반 윗면 y≈96 위에 포근히 올라가도록)
    c.save();
    c.translate(0, -37);
    c.drawOval(const Rect.fromLTRB(126, 95, 214, 139), p..color = breed.fur);
    if (breed.fur.computeLuminance() > 0.85) {
      c.drawOval(
        const Rect.fromLTRB(126, 95, 214, 139),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFD0D7E2),
      );
    }
    _drawTorsoMarkings(c, breed, compact: true);
    c.drawOval(const Rect.fromLTRB(133, 127, 152, 139), p..color = _pawColor(breed));
    c.drawOval(const Rect.fromLTRB(154, 127, 173, 139), p..color = _pawColor(breed));
    c.restore();

    // 머리 (y: 23..77)
    c.save();
    c.translate(2, -35);
    _drawHead(
      c,
      breed: breed,
      pivotX: 122,
      pivotY: 98,
      rot: _pingPong(ms, 3400, -2.5, 2.5),
      pupilX: pupilX,
      pupilY: 0,
      closedEyes: blink,
      whiskerColor: overlayOnly ? const Color.fromARGB(210, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );
    c.restore();
  }

  // ---------------- 6. 목욕 / 샤워하는 고양이 ----------------

  static void _drawBath(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final headBob = _pingPong(ms, 1600, -2.0, 2.0);
    final headTilt = _pingPong(ms, 1800, -4.0, 4.0);
    final duckBob = _pingPong(ms, 1400, -1.8, 1.8);
    final pupilX = _pingPong(ms, 2200, -1.4, 1.4);

    p.color = overlayOnly ? const Color.fromARGB(40, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(94, 141, 232, 152), p);

    // 왼쪽 위 샤워기 & 물줄기
    _stroke(c, 'M62,38 L78,38 L88,48', const Color(0xFF94A3B8), 4.0);
    c.save();
    c.translate(90, 50);
    c.rotate(_rad(-32));
    c.drawRRect(RRect.fromLTRBR(-9, -4, 9, 5, const Radius.circular(4)), p..color = const Color(0xFFCBD5E1));
    c.restore();

    for (var i = 0; i < 4; i++) {
      final cyc = ((ms + i * 175) % 700) / 700.0;
      final dx = 94.0 + i * 7.5 + cyc * 14.0;
      final dy = 56.0 + cyc * 44.0;
      final alpha = ((1 - cyc) * 210).round().clamp(40, 210);
      c.drawOval(
        Rect.fromCenter(center: Offset(dx, dy), width: 3.0, height: 5.5),
        p..color = Color.fromARGB(alpha, 96, 185, 255),
      );
    }

    // 욕조 뒤쪽 어두운 안쪽 테
    c.drawRRect(RRect.fromLTRBR(104, 98, 224, 126, const Radius.circular(14)), p..color = const Color(0xFF5FA8F5));

    // 욕조 안에 앉은 고양이 상체 + 머리 (욕조 림 위로 코·입·볼이 모두 보이게 배치)
    c.drawOval(const Rect.fromLTRB(126, 76, 198, 122), p..color = breed.fur);
    c.save();
    c.translate(4, -12 + headBob);
    _drawHead(
      c,
      breed: breed,
      pivotX: 124,
      pivotY: 96,
      rot: headTilt,
      pupilX: pupilX,
      pupilY: -0.6,
      closedEyes: (ms % 2600) > 2400,
      whiskerColor: overlayOnly ? const Color.fromARGB(210, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );
    // 머리 위 보글보글 샴푸 거품 모자 (하얀 고양이 위에서도 보이게 옅은 하늘색 테두리)
    final foamStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF93C5FD);
    c.save();
    _rotate(c, headTilt, 124, 96);
    for (final b in const [Offset(116, 62), Offset(124, 58), Offset(132, 62)]) {
      c.drawCircle(b, 6.2, p..color = const Color(0xFFFFFFFF));
      c.drawCircle(b, 6.2, foamStroke);
    }
    c.restore();
    c.restore();

    // 앞쪽 미니 욕조
    c.drawRRect(RRect.fromLTRBR(100, 104, 228, 146, const Radius.circular(18)), p..color = const Color(0xFF8CC4FF));
    c.drawRRect(RRect.fromLTRBR(96, 99, 232, 110, const Radius.circular(6)), p..color = const Color(0xFFF8FAFC));
    c.drawRRect(
      RRect.fromLTRBR(96, 99, 232, 110, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFBFDBFE),
    );

    // 림 위 풍성한 비누 거품 & 둥둥 노란 오리
    for (final foam in const [
      Offset(112, 101),
      Offset(126, 99),
      Offset(142, 101),
      Offset(158, 98),
      Offset(172, 101),
      Offset(186, 99),
    ]) {
      c.drawCircle(foam, 7.2, p..color = const Color(0xFFFFFFFF));
      c.drawCircle(foam, 7.2, foamStroke);
    }
    c.save();
    c.translate(206, 95 + duckBob);
    c.drawOval(const Rect.fromLTRB(-8, -3, 8, 6), p..color = const Color(0xFFFFD43B));
    c.drawCircle(const Offset(-4, -5), 4.5, p..color = const Color(0xFFFFD43B));
    _fill(c, 'M-8,-5 l-4,1.5 l4,1.5 z', const Color(0xFFFF8811));
    c.drawCircle(const Offset(-5.5, -5.8), 1.0, p..color = _ink);
    c.restore();

    // 떠오르는 비눗방울 2개
    final bPhase = (ms % 2000) / 2000.0;
    c.drawCircle(
      Offset(192 + math.sin(bPhase * math.pi * 2) * 4, 78 - bPhase * 24),
      4.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Color.fromARGB(((1 - bPhase) * 200).round().clamp(30, 200), 147, 197, 253),
    );
  }

  // ---------------- 7. 밥·간식 먹는 고양이 ----------------

  static void _drawEat(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final nod = _pingPong(ms, 700, -4.0, 4.5);
    final tail = _pingPong(ms, 1300, -8, 16);
    final bob = _pingPong(ms, 700, 0, 1.8);

    p.color = overlayOnly ? const Color.fromARGB(40, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(118, 141, 224, 150), p);
    c.drawOval(const Rect.fromLTRB(66, 141, 118, 149), p);

    // 물그릇(뒤) + 사료그릇(앞)
    c.drawRRect(RRect.fromLTRBR(66, 128, 90, 140, const Radius.circular(5)), p..color = const Color(0xFFE2E8F0));
    c.drawOval(const Rect.fromLTRB(69, 127, 87, 133), p..color = const Color(0xFF93C5FD));
    c.drawOval(const Rect.fromLTRB(86, 128, 112, 137), p..color = const Color(0xFFD98A3C)); // 사료 알갱이
    c.drawRRect(RRect.fromLTRBR(82, 133, 116, 146, const Radius.circular(6)), p..color = _toy);
    c.drawRRect(RRect.fromLTRBR(84, 132, 114, 137, const Radius.circular(3)), p..color = const Color(0xFF93C5FD));

    // 흔드는 꼬리
    c.save();
    _rotate(c, tail, 206, 128);
    _fill(
      c,
      'M204,128 C234,124 242,96 230,78 C226,72 220,76 224,82 C232,96 224,114 202,118 Z',
      _tailColor(breed),
    );
    c.restore();

    // 몸통 + 발
    c.drawOval(Rect.fromLTRB(128, 98 + bob, 214, 145), p..color = breed.fur);
    _drawTorsoMarkings(c, breed, compact: true);
    c.drawOval(const Rect.fromLTRB(132, 134, 154, 146), p..color = _pawColor(breed));
    c.drawOval(const Rect.fromLTRB(180, 134, 206, 146), p..color = _pawColor(breed));

    // 밥그릇 쪽으로 숙여 냠냠 먹는 머리
    c.save();
    c.translate(-6, 14 + nod * 0.4);
    _drawHead(
      c,
      breed: breed,
      pivotX: 122,
      pivotY: 100,
      rot: -12 + nod,
      pupilX: -1.5,
      pupilY: 1.5,
      closedEyes: true,
      whiskerColor: overlayOnly ? const Color.fromARGB(210, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );
    c.restore();

    // 기분 좋은 하트
    final hY = 62.0 - ((ms % 1600) / 1600.0) * 14.0;
    c.save();
    c.translate(154, hY);
    c.scale(0.8);
    _fill(
      c,
      'M0,4 C-2,-2 -10,-2 -10,4 C-10,9 0,14 0,16 C0,14 10,9 10,4 C10,-2 2,-2 0,4 Z',
      const Color(0xFFFF7A90),
    );
    c.restore();
  }

  // ---------------- 8. 햇살 아래 그루밍·세수하는 고양이 ----------------

  static void _drawGroom(Canvas c, int ms, {required CatBreedSpec breed, required bool overlayOnly}) {
    final p = Paint()..isAntiAlias = true;
    final headRot = _pingPong(ms, 1200, -9, -1);
    final pawRub = _pingPong(ms, 1200, 108, 130);
    final tail = _pingPong(ms, 2600, -10, 8);

    p.color = overlayOnly ? const Color.fromARGB(40, 25, 31, 40) : const Color.fromARGB(64, 0, 0, 0);
    c.drawOval(const Rect.fromLTRB(98, 140, 228, 152), p);
    // 포근한 살구빛 햇살 방석
    c.drawOval(const Rect.fromLTRB(104, 130, 224, 150), p..color = const Color(0xFFFFE4C4));
    c.drawOval(const Rect.fromLTRB(112, 128, 216, 145), p..color = const Color(0xFFFFF3E4));

    // 꼬리
    c.save();
    _rotate(c, tail, 198, 132);
    _fill(
      c,
      'M196,132 C222,128 228,108 218,95 C214,90 208,94 211,99 C217,108 211,120 194,124 Z',
      _tailColor(breed),
    );
    c.restore();

    // 앉아 있는 몸통
    c.drawOval(const Rect.fromLTRB(126, 94, 204, 143), p..color = breed.fur);
    _drawTorsoMarkings(c, breed, compact: true);
    c.drawOval(const Rect.fromLTRB(144, 132, 166, 143), p..color = _pawColor(breed));
    c.drawOval(const Rect.fromLTRB(176, 132, 200, 143), p..color = _pawColor(breed));

    // 살짝 갸웃하며 눈 감고 세수하는 머리
    c.save();
    c.translate(4, 2);
    _drawHead(
      c,
      breed: breed,
      pivotX: 124,
      pivotY: 98,
      rot: headRot,
      pupilX: -1,
      pupilY: 0,
      closedEyes: true,
      whiskerColor: overlayOnly ? const Color.fromARGB(210, 120, 130, 145) : const Color.fromARGB(204, 255, 250, 243),
    );
    c.restore();

    // 볼 앞으로 들어올려 세수하는 앞발 (머리 앞 레이어에 그려 볼·턱에 닿는 모습 강조)
    c.save();
    _rotate(c, pawRub, 122, 118);
    final armCol = breed.pattern == CatCoatPattern.pointMask ? breed.furSecondary : breed.fur;
    c.drawRRect(RRect.fromLTRBR(116, 114, 128, 144, const Radius.circular(6)), p..color = armCol);
    c.drawOval(const Rect.fromLTRB(114.5, 138, 129.5, 148), p..color = _pawColor(breed));
    if (breed.fur.computeLuminance() > 0.72) {
      c.drawOval(
        const Rect.fromLTRB(114.5, 138, 129.5, 148),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = const Color(0xFFD0D7E2),
      );
    }
    c.restore();
  }

  // ---------------- 공통 얼굴 (귀 모양 · 체형 · 무늬 · 눈색 모두 반영) ----------------

  static void _drawHead(
    Canvas c, {
    required CatBreedSpec breed,
    required double pivotX,
    required double pivotY,
    required double rot,
    required double pupilX,
    required double pupilY,
    required bool closedEyes,
    required Color whiskerColor,
    bool hasBandage = false,
  }) {
    final p = Paint()..isAntiAlias = true;
    final leftEarOuter = switch (breed.pattern) {
      CatCoatPattern.calico => breed.furSecondary,
      CatCoatPattern.pointMask => breed.furSecondary,
      _ => breed.fur,
    };
    final rightEarOuter = breed.altRightEarColor ??
        (breed.pattern == CatCoatPattern.pointMask ? breed.furSecondary : breed.fur);

    c.save();
    _rotate(c, rot, pivotX, pivotY);

    // 1) 귀 (5종 형태 분기)
    switch (breed.earStyle) {
      case CatEarStyle.folded:
        // 스코티시 폴드: 동그랗게 앞으로 접힌 귀
        _fill(c, 'M96,80 C94,64 106,62 118,71 Z', leftEarOuter);
        _fill(c, 'M130,71 C142,62 154,64 152,80 Z', rightEarOuter);
      case CatEarStyle.large:
        // 샴/스핑크스: 크고 뾰족한 귀
        _fill(c, 'M97,79 L98,46 L120,69 Z', leftEarOuter);
        _fill(c, 'M102,73 L103,53 L114,68 Z', breed.earInner);
        _fill(c, 'M128,69 L150,46 L151,79 Z', rightEarOuter);
        _fill(c, 'M134,68 L145,53 L146,73 Z', breed.earInner);
      case CatEarStyle.tufted:
        // 메인쿤: 뾰족 귀 + 스라소니 귀털
        _fill(c, 'M100,78 L102,48 L120,70 Z', leftEarOuter);
        _fill(c, 'M104,72 L105,56 L114,68 Z', breed.earInner);
        _stroke(c, 'M102,48 l-3,-5 M102,48 l2,-6', leftEarOuter, 2.0);
        _fill(c, 'M128,70 L146,48 L148,78 Z', rightEarOuter);
        _fill(c, 'M134,68 L143,56 L144,72 Z', breed.earInner);
        _stroke(c, 'M146,48 l3,-5 M146,48 l-2,-6', rightEarOuter, 2.0);
      case CatEarStyle.round:
        // 브리티시/페르시안: 둥글게 선 곰돌이 귀
        _fill(c, 'M100,77 C99,57 107,51 119,69 Z', leftEarOuter);
        _fill(c, 'M104,72 C104,61 109,58 115,69 Z', breed.earInner);
        _fill(c, 'M129,69 C141,51 149,57 148,77 Z', rightEarOuter);
        _fill(c, 'M133,69 C139,58 144,61 144,72 Z', breed.earInner);
      case CatEarStyle.normal:
        _fill(c, 'M100,78 L104,52 L120,70 Z', leftEarOuter);
        _fill(c, 'M104,72 L106,59 L114,68 Z', breed.earInner);
        _fill(c, 'M134,70 L148,52 L148,78 Z', rightEarOuter);
        _fill(c, 'M138,68 L146,59 L145,72 Z', breed.earInner);
    }

    // 2) 얼굴형 (체형별 폭·볼살)
    final headRect = switch (breed.bodyStyle) {
      CatBodyStyle.chubby => const Rect.fromLTRB(90, 64, 158, 117),
      CatBodyStyle.fluffy => const Rect.fromLTRB(91, 65, 157, 117),
      CatBodyStyle.sleek => const Rect.fromLTRB(96, 66, 152, 114),
      CatBodyStyle.normal => const Rect.fromLTRB(94, 65, 154, 115),
    };
    c.drawOval(headRect, p..color = breed.fur);
    if (breed.fur.computeLuminance() > 0.85) {
      c.drawOval(
        headRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFD0D7E2),
      );
    }

    // 페르시안/랙돌 턱 아래 풍성한 볼 갈기
    if (breed.hasRuff) {
      final ruffColor =
          (breed.pattern == CatCoatPattern.pointMask && breed.muzzle == breed.furSecondary)
              ? const Color(0xFFFFF8EE)
              : breed.muzzle;
      c.drawOval(const Rect.fromLTRB(96, 98, 152, 120), p..color = ruffColor);
    }

    // 3) 얼굴 무늬
    switch (breed.pattern) {
      case CatCoatPattern.tabby:
      case CatCoatPattern.classicSwirl:
        _stroke(c, 'M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10', breed.furSecondary, 2.8);
      case CatCoatPattern.calico:
        c.drawOval(const Rect.fromLTRB(97, 67, 122, 87), p..color = breed.furSecondary);
        c.drawOval(const Rect.fromLTRB(127, 67, 150, 86), p..color = breed.muzzle);
      case CatCoatPattern.cow:
        c.drawOval(const Rect.fromLTRB(124, 66, 151, 88), p..color = breed.furSecondary);
      case CatCoatPattern.tortie:
        c.drawOval(const Rect.fromLTRB(103, 70, 122, 83), p..color = breed.furSecondary);
        c.drawCircle(const Offset(138, 76), 5, p..color = breed.muzzle);
      case CatCoatPattern.rosette:
        _stroke(c, 'M114,68 q3,5 0,9 M124,67 v9 M134,68 q-3,5 0,9', breed.furSecondary, 2.5);
        c.drawCircle(const Offset(104, 78), 3, p..color = breed.furSecondary);
        c.drawCircle(const Offset(144, 78), 3, p..color = breed.furSecondary);
      case CatCoatPattern.pointMask:
        c.drawOval(const Rect.fromLTRB(101, 76, 147, 108), p..color = breed.furSecondary);
        if (breed.hasVBlaze) {
          _fill(c, 'M124,78 L107,108 L141,108 Z', breed.muzzle);
        }
      case CatCoatPattern.sphynx:
        _stroke(c, 'M116,71 q8,3 16,0 M114,75 q10,3 20,0', breed.furSecondary.withValues(alpha: 0.6), 1.4);
      case CatCoatPattern.tuxedo:
      case CatCoatPattern.solid:
        if (breed.id == 'persian') {
          _stroke(c, 'M114,68 q3,4 0,7 M124,67 v7 M134,68 q-3,4 0,7', breed.furSecondary, 2.2);
        }
    }

    // 병원 반창고
    if (hasBandage) {
      c.save();
      _rotate(c, 14, 139, 73);
      c.drawRRect(RRect.fromLTRBR(132, 70, 146, 76, const Radius.circular(3)), p..color = const Color(0xFFFFFAF5));
      c.drawCircle(const Offset(139, 73), 1.4, p..color = const Color(0xFFF04452));
      c.restore();
    }

    // 입 주변 머즐
    final muzzleColor = breed.pattern == CatCoatPattern.calico ? const Color(0xFFFFFFFF) : breed.muzzle;
    c.drawOval(const Rect.fromLTRB(111, 92, 137, 110), p..color = muzzleColor);

    // 4) 눈 (좌·우 별도 홍채 지원 → 오드아이 포함)
    if (closedEyes) {
      final lineCol = breed.fur.computeLuminance() < 0.12 ? const Color(0xFFE5E8EB) : _ink;
      _stroke(c, 'M106,88 q6,5 12,0 M130,88 q6,5 12,0', lineCol, 2.2);
    } else {
      _drawSingleEye(c, const Rect.fromLTRB(106, 81, 118, 95), breed.eyeLeft, pupilX, pupilY);
      _drawSingleEye(c, const Rect.fromLTRB(130, 81, 142, 95), breed.eyeRight, pupilX, pupilY);
    }

    // 5) 코 & 입 & 볼 & 수염
    _fill(c, 'M121,97 h6 l-3,3 z', breed.nose);
    final mouthCol = (breed.pattern == CatCoatPattern.pointMask && !breed.hasVBlaze && breed.furSecondary.computeLuminance() < 0.18)
        ? const Color(0xFFFDF2E9)
        : _ink;
    _stroke(c, 'M124,100 q-3,5 -7,3 M124,100 q3,5 7,3', mouthCol, 1.4);
    c.drawOval(const Rect.fromLTRB(98, 95, 108, 101), p..color = breed.cheek.withValues(alpha: 0.55));
    c.drawOval(const Rect.fromLTRB(140, 95, 150, 101), p..color = breed.cheek.withValues(alpha: 0.55));
    _stroke(c, 'M96,96 h-11 M96,100 l-10,3 M152,96 h11 M152,100 l10,3', whiskerColor, 1.1);
    c.restore();
  }

  static void _drawSingleEye(Canvas c, Rect r, Color irisColor, double pupilX, double pupilY) {
    final p = Paint()..isAntiAlias = true;
    final darkClassic = irisColor.toARGB32() == _ink.toARGB32();
    c.drawOval(r, p..color = irisColor);
    if (!darkClassic) {
      // 홍채 테두리 + 까만 동공으로 눈색(그린·블루·골드·오드아이)이 선명하게 보이도록
      c.drawOval(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _ink,
      );
      c.drawOval(
        Rect.fromCenter(center: r.center + Offset(pupilX * 0.35, pupilY * 0.35), width: 5.4, height: 8.6),
        p..color = _ink,
      );
    }
    p.color = const Color(0xFFFFFFFF);
    c.drawCircle(Offset(r.left + 4 + pupilX, r.top + 4 + pupilY), 2.1, p);
  }

  static double _rad(double deg) => deg * math.pi / 180;

  static void _rotate(Canvas c, double deg, double px, double py) {
    c.translate(px, py);
    c.rotate(_rad(deg));
    c.translate(-px, -py);
  }

  static double _pingPong(int ms, int period, double from, double to) {
    final half = period / 2;
    final cycle = ms % period;
    final frac = cycle < half ? cycle / half : (period - cycle) / half;
    return from + (to - from) * _smooth(frac);
  }

  static double _keyframes(int ms, int period, List<int> times, List<double> values) {
    final t = ms % period;
    for (var i = 0; i < times.length - 1; i++) {
      final t0 = times[i], t1 = times[i + 1];
      if (t >= t0 && t <= t1) {
        final frac = t1 == t0 ? 0.0 : (t - t0) / (t1 - t0);
        return values[i] + (values[i + 1] - values[i]) * _smooth(frac);
      }
    }
    return values.last;
  }

  static double _smooth(double x) {
    final c = x.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  static void _fill(Canvas c, String d, Color color) => c.drawPath(_path(d), Paint()..color = color);

  static void _stroke(Canvas c, String d, Color color, double width) => c.drawPath(
        _path(d),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );

  static void _oval(Canvas c, double cx, double cy, double rx, double ry, Color color, [double rot = 0]) {
    c.save();
    c.rotate(_rad(rot));
    c.drawOval(Rect.fromLTRB(cx - rx, cy - ry, cx + rx, cy + ry), Paint()..color = color);
    c.restore();
  }

  static void _ovalAt(Canvas c, double cx, double cy, double rx, double ry, Color color, [double rot = 0]) {
    c.save();
    c.translate(cx, cy);
    c.rotate(_rad(rot));
    c.drawOval(Rect.fromLTRB(-rx, -ry, rx, ry), Paint()..color = color);
    c.restore();
  }
}
