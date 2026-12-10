import 'package:material_ui/material_ui.dart';

import '../native/native_bridge.dart';
import '../pairing/pairing_store.dart';
import 'cat_breeds.dart';
import 'cat_scene.dart';
import 'toss_design.dart';

/// 스킨 탭: 나노바나나 리깅 스킨과 20종 코드 벡터 고양이 품종을
/// 8가지 활동(놀기·잠·산책·병원·캣타워·목욕·식사·그루밍)으로 미리보고 바로 적용한다.
class SkinScreen extends StatefulWidget {
  const SkinScreen({super.key});

  @override
  State<SkinScreen> createState() => _SkinScreenState();
}

class _SkinScreenState extends State<SkinScreen> {
  CatAnimMode _previewMode = CatAnimMode.play;
  CatBreedGroup _selectedGroup = CatBreedGroup.tabby;

  void _selectNanoSkin() {
    PairingStore.instance.setCatSkin('nanobanana');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('나노바나나 파츠 리깅 스킨을 적용했어요.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _selectBreed(CatBreedSpec breed) {
    PairingStore.instance.setCatBreed(breed.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${breed.name} 스킨을 적용했어요.'),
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
            final activeBreed = CatBreeds.byId(store.catBreed);
            final groupBreeds = CatBreeds.inGroup(_selectedGroup);
            return ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              children: [
                const Text(
                  '고양이 스킨 · 20종',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: TossColors.ink900,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  '8가지 활동 동작과 20가지 고양이 품종 · 나노바나나 리깅 버전을 실시간으로 갈아끼워 보세요.',
                  style: TextStyle(fontSize: 13.5, color: TossColors.ink500, height: 1.45),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: TossColors.tileGray,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      for (var r = 0; r < CatAnimMode.values.length; r += 4) ...[
                        if (r > 0) const SizedBox(height: 4),
                        Row(
                          children: [
                            for (var i = r; i < r + 4 && i < CatAnimMode.values.length; i++) ...[
                              if (i > r) const SizedBox(width: 4),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => _setPreviewMode(CatAnimMode.values[i]),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                                    decoration: BoxDecoration(
                                      color: _previewMode == CatAnimMode.values[i]
                                          ? TossColors.white
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: _previewMode == CatAnimMode.values[i]
                                          ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 6, offset: Offset(0, 2))]
                                          : null,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      CatAnimMode.values[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight:
                                            _previewMode == CatAnimMode.values[i] ? FontWeight.w700 : FontWeight.w500,
                                        color: _previewMode == CatAnimMode.values[i]
                                            ? TossColors.ink900
                                            : TossColors.ink500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _SkinCompareCard(
                  title: '나노바나나 리깅 · ${activeBreed.name}',
                  subtitle: '20종 전 품종을 나노바나나 파츠 관절 리깅으로 움직이는 버전',
                  skinKey: 'nanobanana',
                  breed: activeBreed,
                  selected: currentSkin == 'nanobanana',
                  mode: _previewMode,
                  onSelect: _selectNanoSkin,
                ),
                const SizedBox(height: 16),
                _SkinCompareCard(
                  title: '코드 벡터 · ${activeBreed.name}',
                  subtitle: activeBreed.tagline,
                  skinKey: 'classic',
                  breed: activeBreed,
                  selected: currentSkin == 'classic',
                  mode: _previewMode,
                  onSelect: () {
                    PairingStore.instance.setCatSkin('classic');
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('${activeBreed.name} 코드 벡터 스킨을 적용했어요.'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 22),
                Text(
                  currentSkin == 'nanobanana'
                      ? '품종별 나노바나나 고양이 (20종)'
                      : '품종별 코드 고양이 (20종)',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: TossColors.ink900,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final g in CatBreedGroup.values) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(g.label),
                            selected: _selectedGroup == g,
                            onSelected: (_) => setState(() => _selectedGroup = g),
                            selectedColor: TossColors.blueSoft,
                            backgroundColor: TossColors.tileGray,
                            side: BorderSide(color: _selectedGroup == g ? TossColors.blue : Colors.transparent),
                            labelStyle: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _selectedGroup == g ? TossColors.blue : TossColors.ink600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.92,
                  ),
                  itemCount: groupBreeds.length,
                  itemBuilder: (context, idx) {
                    final b = groupBreeds[idx];
                    final picked = activeBreed.id == b.id;
                    return Material(
                      color: TossColors.white,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => _selectBreed(b),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: picked ? TossColors.blue : TossColors.border,
                              width: picked ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: TossColors.tileGray,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.all(4),
                                  child: AnimatedCatScene(
                                    mode: _previewMode,
                                    skin: currentSkin,
                                    breed: b,
                                    characterOnly: true,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      b.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: TossColors.ink900,
                                      ),
                                    ),
                                  ),
                                  if (picked)
                                    const Icon(Icons.check_circle_rounded, color: TossColors.blue, size: 17),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                b.tagline,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: TossColors.ink500, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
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
    this.breed,
  });

  final String title;
  final String subtitle;
  final String skinKey;
  final bool selected;
  final CatAnimMode mode;
  final VoidCallback onSelect;
  final CatBreedSpec? breed;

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
                        child: AnimatedCatScene(mode: mode, skin: skinKey, breed: breed, cameraLabel: '미리보기'),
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
                      child: AnimatedCatScene(mode: mode, skin: skinKey, breed: breed, characterOnly: true),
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
