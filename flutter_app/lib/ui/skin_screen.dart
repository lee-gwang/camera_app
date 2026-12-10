import 'package:material_ui/material_ui.dart';

import '../native/native_bridge.dart';
import '../pairing/pairing_store.dart';
import 'cat_scene.dart';
import 'toss_design.dart';

/// 스킨 탭: 원래 코드 고양이(classic)와 나노바나나 파츠 리깅(nanobanana) 스킨을
/// 실시간으로 비교하고 갈아끼우는 화면.
class SkinScreen extends StatefulWidget {
  const SkinScreen({super.key});

  @override
  State<SkinScreen> createState() => _SkinScreenState();
}

class _SkinScreenState extends State<SkinScreen> {
  CatAnimMode _previewMode = CatAnimMode.play;

  void _selectSkin(String skin) {
    PairingStore.instance.setCatSkin(skin);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          skin == 'nanobanana'
              ? '나노바나나 파츠 리깅 스킨을 적용했어요.'
              : '오리지널 치즈 벡터 스킨을 적용했어요.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _setPreviewMode(CatAnimMode mode) {
    setState(() => _previewMode = mode);
    NativeBridge.setAnimMode(mode.key);
  }

  @override
  Widget build(BuildContext context) {
    final store = PairingStore.instance;
    return Scaffold(
      backgroundColor: TossColors.white,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final currentSkin = store.catSkin;
            return ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              children: [
                const Text(
                  '고양이 스킨',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: TossColors.ink900,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '원래 코드 버전과 나노바나나 관절 리깅 버전을 갈아끼우며 앱·위젯·잠금화면에 바로 적용해 보세요.',
                  style: TextStyle(fontSize: 13.5, color: TossColors.ink500, height: 1.45),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: TossColors.tileGray,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      for (final m in CatAnimMode.values)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _setPreviewMode(m),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: _previewMode == m ? TossColors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: _previewMode == m
                                    ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 6, offset: Offset(0, 2))]
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                m.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: _previewMode == m ? FontWeight.w700 : FontWeight.w500,
                                  color: _previewMode == m ? TossColors.ink900 : TossColors.ink500,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _SkinCompareCard(
                  title: '나노바나나 리깅 (파츠 관절)',
                  subtitle: '머리·몸통·앞다리·뒷다리·꼬리·소품을 따로 리깅해서 움직이는 나노바나나 버전',
                  skinKey: 'nanobanana',
                  selected: currentSkin == 'nanobanana',
                  mode: _previewMode,
                  onSelect: () => _selectSkin('nanobanana'),
                ),
                const SizedBox(height: 14),
                _SkinCompareCard(
                  title: '오리지널 치즈 (코드 벡터)',
                  subtitle: '처음 만든 깔끔한 플랫 코드 벡터 고양이 버전',
                  skinKey: 'classic',
                  selected: currentSkin == 'classic',
                  mode: _previewMode,
                  onSelect: () => _selectSkin('classic'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SkinCompareCard extends StatelessWidget {
  const _SkinCompareCard({
    required this.title,
    required this.subtitle,
    required this.skinKey,
    required this.selected,
    required this.mode,
    required this.onSelect,
  });

  final String title;
  final String subtitle;
  final String skinKey;
  final bool selected;
  final CatAnimMode mode;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: TossColors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onSelect,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? TossColors.blue : TossColors.border,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: TossColors.ink900,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: selected ? TossColors.blueSoft : TossColors.tileGray,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      selected ? '적용 중' : '이 스킨 쓰기',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? TossColors.blue : TossColors.ink600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12.5, color: TossColors.ink500, height: 1.4),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        height: 108,
                        child: AnimatedCatScene(mode: mode, skin: skinKey, cameraLabel: '미리보기'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: Container(
                      height: 108,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: TossColors.tileGray,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: AnimatedCatScene(mode: mode, skin: skinKey, characterOnly: true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
