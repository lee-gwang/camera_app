import 'package:material_ui/material_ui.dart';

import '../home/home_store.dart';
import 'common.dart';
import 'live_view_card.dart';
import 'record_screen.dart';
import 'toss_design.dart';

/// 홈 탭: 지금 반려동물 상태와 실시간 카메라 영상에만 집중하도록 깔끔하게 정돈한 메인 화면.
/// (가족 초대·떠다니는 치즈·잠금화면 알림·위젯·기기 역할 전환은 모두 설정 탭으로 이동)
class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, this.onOpenRecord, this.onOpenSettings});

  final VoidCallback? onOpenRecord;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final home = HomeStore.instance;
    return Scaffold(
      backgroundColor: TossColors.pageBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: TossColors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const TossGraphic(TossGraphicKind.catMascot, size: 30),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '냥캠',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: TossColors.ink900,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 가족 참여 승인 요청이 왔을 때만 홈 상단에도 슬림 알림을 띄워 놓치지 않게 안내
            ListenableBuilder(
              listenable: home,
              builder: (context, _) {
                if (!home.ready || !home.isOwner || home.requests.isEmpty) return const SizedBox.shrink();
                final r = home.requests.first;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    decoration: BoxDecoration(
                      color: TossColors.blueSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        const TossGraphic(TossGraphicKind.kakaoTalk, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: onOpenSettings,
                            child: Text(
                              "'${r.name}'님이 가족 참여를 요청했어요",
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: TossColors.ink900,
                              ),
                            ),
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: TossColors.blue,
                            foregroundColor: TossColors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                          onPressed: () async {
                            final err = await home.approve(r);
                            if (context.mounted) showToast(context, err ?? "'${r.name}'님이 가족이 됐어요");
                          },
                          child: const Text('수락'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            StatusBanner(onTap: onOpenRecord),
            const SizedBox(height: 14),
            const LiveViewCard(),
          ],
        ),
      ),
    );
  }
}
