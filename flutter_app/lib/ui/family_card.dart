import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../home/home_store.dart';
import 'common.dart';
import 'toss_design.dart';

/// 홈 탭의 가족 카드: 구성원, 주인은 초대(카톡 링크·QR)·요청 수락·내보내기, 가족은 나가기.
class FamilyCard extends StatelessWidget {
  const FamilyCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: HomeStore.instance,
        builder: (context, _) {
          final store = HomeStore.instance;
          final theme = Theme.of(context);
          if (!store.available) return const SizedBox.shrink();
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const TossGraphic(TossGraphicKind.familyGroup, size: 24),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          '가족',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                            color: TossColors.ink900,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: TossColors.tileGray,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${store.members.length}/${HomeStore.maxMembers}명',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: TossColors.ink600),
                        ),
                      ),
                    ],
                  ),
                  if (!store.ready)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        store.error ?? '불러오는 중…',
                        style: TextStyle(color: store.error != null ? theme.colorScheme.error : TossColors.ink500),
                      ),
                    )
                  else ...[
                    const SizedBox(height: 8),
                    for (final m in store.members)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: TossGraphic(
                          m.isOwner ? TossGraphicKind.ownerCrown : TossGraphicKind.personAvatar,
                          size: 34,
                        ),
                        title: Text(
                          '${m.name}${m.uid == store.uid ? ' (나)' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: TossColors.ink900),
                        ),
                        subtitle: Text(
                          m.isOwner ? '주인 · 카메라 연동·가족 초대' : '가족',
                          style: const TextStyle(fontSize: 12.5, color: TossColors.ink500),
                        ),
                        trailing: store.isOwner && !m.isOwner
                            ? IconButton(
                                tooltip: '내보내기',
                                icon: const Icon(Icons.person_remove_rounded, color: TossColors.ink500, size: 20),
                                onPressed: () => _confirmRemove(context, m.uid, m.name),
                              )
                            : null,
                      ),
                    if (store.isOwner)
                      for (final r in store.requests)
                        Container(
                          margin: const EdgeInsets.only(top: 6, bottom: 6),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: TossColors.blueSoft,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              const TossGraphic(TossGraphicKind.kakaoTalk, size: 30),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "'${r.name}'님이 들어오려고 해요",
                                      style: const TextStyle(fontWeight: FontWeight.w700, color: TossColors.ink900),
                                    ),
                                    const Text(
                                      '카카오톡 초대 링크로 요청',
                                      style: TextStyle(fontSize: 12, color: TossColors.ink600),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(onPressed: () => store.reject(r), child: const Text('거절')),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: TossColors.blue,
                                  foregroundColor: TossColors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                ),
                                onPressed: () async {
                                  final err = await store.approve(r);
                                  if (context.mounted) showToast(context, err ?? "'${r.name}'님이 가족이 됐어요");
                                },
                                child: const Text('수락'),
                              ),
                            ],
                          ),
                        ),
                    if (store.pendingHome != null)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.hourglass_top_rounded, color: TossColors.blue),
                        title: const Text('주인 수락을 기다리는 중', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('수락되면 자동으로 들어가요'),
                        trailing: TextButton(onPressed: store.cancelRequest, child: const Text('취소')),
                      )
                    else if (store.joinNotice != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(store.joinNotice!, style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (store.isOwner && store.members.length < HomeStore.maxMembers)
                          FilledButton(
                            onPressed: () => _chooseInvite(context),
                            child: const Text('가족 초대하기'),
                          ),
                        if (store.isOwner && store.members.length == 1)
                          OutlinedButton(onPressed: () => _scanInvite(context), child: const Text('다른 가족에 들어가기')),
                        if (!store.isOwner)
                          OutlinedButton(onPressed: () => _confirmLeave(context), child: const Text('가족 나가기')),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );

  Future<void> _scanInvite(BuildContext context) async {
    final err = await scanAndAddCamera(context, title: '주인 폰의 가족 초대 QR을 찍어주세요');
    if (err != null && context.mounted) showToast(context, err);
  }

  Future<void> _chooseInvite(BuildContext context) async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const TossGraphic(TossGraphicKind.kakaoTalk, size: 36),
                title: const Text('카카오톡으로 초대', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('링크를 보내요. 상대가 누르면 내가 수락해야 들어와요'),
                onTap: () => Navigator.pop(ctx, 'link'),
              ),
              ListTile(
                leading: const TossGraphic(TossGraphicKind.qrCode, size: 36),
                title: const Text('QR로 초대', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('옆에 있는 가족이 찍으면 바로 들어와요'),
                onTap: () => Navigator.pop(ctx, 'qr'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (how == 'qr') {
      await _showInvite(context);
    } else if (how == 'link') {
      await _shareInvite(context);
    }
  }

  Future<void> _shareInvite(BuildContext context) async {
    final String link;
    try {
      link = await HomeStore.instance.createInvite(link: true);
    } catch (e) {
      if (context.mounted) showToast(context, '초대 링크를 못 만들었어요 ($e)');
      return;
    }
    await SharePlus.instance.share(ShareParams(
      text: '냥캠 가족 초대예요. 눌러서 들어와 주세요 (10분 동안만 쓸 수 있어요)\n$link',
      subject: '냥캠 가족 초대',
    ));
    if (context.mounted) showToast(context, '상대가 링크를 누르면 여기 가족 카드에 수락 버튼이 떠요');
  }

  Future<void> _showInvite(BuildContext context) async {
    final String link;
    try {
      link = await HomeStore.instance.createInvite();
    } catch (e) {
      if (context.mounted) showToast(context, '초대 QR을 못 만들었어요 ($e)');
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => _InviteDialog(link));
  }

  Future<void> _confirmRemove(BuildContext context, String uid, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("'$name'님을 가족에서 내보낼까요?"),
        content: const Text('이 사람 화면에서 카메라·기록이 사라져요. '
            '이미 받아 간 카메라 연결까지 확실히 끊으려면 카메라 폰에서 "새 QR"도 눌러 주세요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('내보내기', style: TextStyle(color: TossColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await HomeStore.instance.removeMember(uid);
  }

  Future<void> _confirmLeave(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가족에서 나갈까요?'),
        content: const Text('주인의 카메라·기록·달성이 이 폰에서 사라져요. 다시 들어오려면 주인에게 초대 QR을 받아야 해요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('나가기', style: TextStyle(color: TossColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await HomeStore.instance.leave();
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog(this.link);
  final String link;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  late final DateTime _until = DateTime.now().add(HomeStore.inviteValid);
  late final Timer _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = _until.difference(DateTime.now());
    final expired = left.isNegative;
    final mm = left.inMinutes, ss = (left.inSeconds % 60).toString().padLeft(2, '0');
    return AlertDialog(
      title: const Text('가족 초대 QR'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('가족 폰의 냥캠 앱(보는 폰)에서 찍으면 내 카메라·기록·달성을 같이 봐요.'),
          const SizedBox(height: 12),
          Opacity(
            opacity: expired ? 0.2 : 1,
            child: Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: widget.link, size: 220),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            expired ? '만료됐어요. 닫고 다시 만들어 주세요.' : '$mm:$ss 뒤 만료',
            style: TextStyle(
              color: expired ? Theme.of(context).colorScheme.error : TossColors.blue,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('닫기'))],
    );
  }
}
