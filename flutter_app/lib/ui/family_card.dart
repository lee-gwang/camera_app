import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../home/home_store.dart';
import 'common.dart';

/// 홈 탭의 가족 카드: 구성원, 주인은 초대 QR·내보내기, 가족은 나가기, 혼자면 초대 받기.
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
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.family_restroom_rounded),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('가족', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                      Text('${store.members.length}/${HomeStore.maxMembers}명', style: theme.textTheme.bodySmall),
                    ],
                  ),
                  if (!store.ready)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(store.error ?? '불러오는 중…',
                          style: TextStyle(color: store.error != null ? theme.colorScheme.error : null)),
                    )
                  else ...[
                    const SizedBox(height: 4),
                    for (final m in store.members)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(m.isOwner ? Icons.workspace_premium_rounded : Icons.person_rounded,
                            color: m.isOwner ? const Color(0xFFE0A100) : null),
                        title: Text('${m.name}${m.uid == store.uid ? ' (나)' : ''}'),
                        subtitle: Text(m.isOwner ? '주인 · 카메라 연동·가족 초대' : '가족'),
                        trailing: store.isOwner && !m.isOwner
                            ? IconButton(
                                tooltip: '내보내기',
                                icon: const Icon(Icons.person_remove_rounded),
                                onPressed: () => _confirmRemove(context, m.uid, m.name),
                              )
                            : null,
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (store.isOwner && store.members.length < HomeStore.maxMembers)
                          FilledButton.icon(
                            onPressed: () => _showInvite(context),
                            icon: const Icon(Icons.qr_code_rounded),
                            label: const Text('가족 초대 QR'),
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
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('내보내기')),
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
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('나가기')),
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
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: widget.link, size: 220),
            ),
          ),
          const SizedBox(height: 8),
          Text(expired ? '만료됐어요. 닫고 다시 만들어 주세요.' : '$mm:$ss 뒤 만료',
              style: TextStyle(color: expired ? Theme.of(context).colorScheme.error : null)),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('닫기'))],
    );
  }
}
