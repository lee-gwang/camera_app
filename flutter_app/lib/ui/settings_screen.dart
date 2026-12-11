import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_config.dart';
import '../home/home_store.dart';
import '../native/native_bridge.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import 'common.dart';
import 'feature_settings_screen.dart';
import 'live_view_card.dart';
import 'toss_design.dart';

/// 설정 탭: 가족·기능 켜기/끄기 진입·카메라·기기 역할 전환을 깔끔한 리스트로 보여준다.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onChangeRole});

  final VoidCallback onChangeRole;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  final home = HomeStore.instance;
  final pairing = PairingStore.instance;

  bool _androidFloating = false;
  bool _androidLiveUpdate = true;
  bool _iosLiveRunning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) {
      NativeBridge.requestNotificationPermission();
    }
    _refreshSummary();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshSummary();
  }

  Future<void> _refreshSummary() async {
    if (Platform.isAndroid) {
      final s = await NativeBridge.status();
      final f = await NativeBridge.floatingCatRunning();
      if (!mounted) return;
      setState(() {
        _androidLiveUpdate = s.liveUpdateEnabled;
        _androidFloating = f;
      });
    } else {
      final r = await NativeBridge.liveActivityRunning();
      if (!mounted) return;
      setState(() => _iosLiveRunning = r);
    }
  }

  int get _activeFeatureCount {
    var count = (pairing.aiEnabled ? 1 : 0) + (pairing.behaviorNotifEnabled ? 1 : 0);
    if (Platform.isAndroid) {
      if (_androidFloating) count++;
      if (_androidLiveUpdate) count++;
    } else {
      if (_iosLiveRunning) count++;
    }
    return count;
  }

  Future<void> _openFeatureSettings() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const FeatureSettingsScreen()),
    );
    _refreshSummary();
  }

  Future<void> _editMyName() async {
    final v = await showNameDialog(
      context,
      title: '내 별명',
      initial: pairing.myName,
      hint: '예: 엄마, 아빠',
    );
    if (v != null) pairing.setMyName(v);
  }

  Future<void> _openWebUri(Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) showToast(context, '페이지를 열지 못했어요');
    } catch (_) {
      if (mounted) showToast(context, '페이지를 열지 못했어요');
    }
  }

  Future<void> _confirmChangeRole() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('기기 역할을 바꿀까요?'),
        content: const Text('역할 선택 화면으로 돌아가서 이 폰을 촬영용 카메라 기기로 전환할 수 있어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('바꾸기', style: TextStyle(color: TossColors.blueText, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok == true) widget.onChangeRole();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TossColors.white,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([home, pairing]),
            builder: (context, _) => ListView(
              padding: const EdgeInsets.only(top: 18, bottom: 32),
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    '설정',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: TossColors.ink900,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 대기 중인 카카오톡 가족 참여 요청
                if (home.available && home.ready && home.isOwner && home.requests.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                    child: Column(
                      children: [
                        for (final r in home.requests)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: TossColors.blueSoft,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                const TossGraphic(TossGraphicKind.kakaoTalk, size: 32),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "'${r.name}'님의 가족 참여 요청",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                          color: TossColors.ink900,
                                        ),
                                      ),
                                      const Text(
                                        '수락하면 카메라와 기록을 함께 봐요',
                                        style: TextStyle(fontSize: 12.5, color: TossColors.ink600),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(onPressed: () => home.reject(r), child: const Text('거절')),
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
                      ],
                    ),
                  ),

                // 1. 가족 및 내 정보
                const _SectionHeader('가족 및 내 정보'),
                _SettingRow(
                  graphic: TossGraphicKind.personAvatar,
                  title: '내 별명',
                  subtitle: '가족 기록과 카메라 화면에 표시되는 이름',
                  trailingText: pairing.myName,
                  onTap: _editMyName,
                ),
                if (home.available) ...[
                  if (home.ready && home.isOwner && home.hasDeviceSlot)
                    _SettingRow(
                      graphic: TossGraphicKind.kakaoTalk,
                      title: '가족 초대하기',
                      subtitle: '카카오톡 링크나 초대 코드로 가족을 불러요',
                      onTap: () => _showInviteChoiceSheet(context),
                    ),
                  _SettingRow(
                    graphic: TossGraphicKind.familyGroup,
                    title: '가족 구성원 관리',
                    subtitle: home.pendingHome != null
                        ? '주인의 참여 수락을 기다리는 중이에요'
                        : home.ready
                            ? (home.isOwner ? '함께 보는 가족 확인 및 관리' : '주인의 집에 가족으로 참여 중')
                            : (home.error ?? '가족 정보를 불러오는 중…'),
                    trailingText: home.ready ? '${home.registeredDeviceCount}/${HomeStore.maxRegisteredDevices}대' : null,
                    onTap: home.ready || home.pendingHome != null ? () => _showFamilyManageSheet(context) : null,
                  ),
                ],

                const _SectionGap(),

                // 2. 기능 켜기 · 끄기 (들어가면 하나하나 켜고 끄고 + (i) 플로팅 설명 확인)
                const _SectionHeader('기능 설정'),
                _SettingRow(
                  graphic: TossGraphicKind.previewSpark,
                  title: '기능 켜기 · 끄기',
                  subtitle: Platform.isAndroid
                      ? 'AI 인식 · 행동 알림 · 떠다니는 치즈 · 위젯'
                      : 'AI 인식 · 행동 알림 · 잠금화면 현황',
                  trailingText: '$_activeFeatureCount개 켜짐',
                  highlightTrailing: _activeFeatureCount > 0,
                  onTap: _openFeatureSettings,
                ),

                const _SectionGap(),

                // 3. 카메라 · 기기
                const _SectionHeader('카메라 · 기기'),
                if (home.available)
                  _SettingRow(
                    graphic: TossGraphicKind.qrCode,
                    title: 'PC 바탕화면 연결하기',
                    subtitle: 'PC 화면의 QR을 찍어 고양이를 바탕화면에 띄워요',
                    trailingText: home.pcViewers.isNotEmpty ? '${home.pcViewers.length}대 연결' : null,
                    highlightTrailing: home.pcViewers.isNotEmpty,
                    onTap: () => _showPcConnectSheet(context),
                  ),
                _SettingRow(
                  graphic: TossGraphicKind.cameraDevice,
                  title: '연동된 카메라 관리',
                  subtitle: canManageCameras ? '카메라 추가·별명 수정·연동 해제' : '주인이 연동한 카메라를 함께 보고 있어요',
                  trailingText: '${pairing.cameras.length}대',
                  onTap: () => _showCamerasManageSheet(context),
                ),
                _SettingRow(
                  graphic: TossGraphicKind.roleSwitch,
                  title: '기기 역할 바꾸기',
                  subtitle: '이 폰을 촬영용 카메라 기기로 전환해요',
                  onTap: _confirmChangeRole,
                ),

                const _SectionGap(),

                // 4. 앱 정보 · 약관
                const _SectionHeader('앱 정보'),
                _IconSettingRow(
                  icon: Icons.privacy_tip_outlined,
                  title: '개인정보처리방침',
                  subtitle: '영상·음성은 서버에 저장되지 않아요',
                  onTap: () => _openWebUri(AppConfig.privacyPolicyUri),
                ),
                _IconSettingRow(
                  icon: Icons.description_outlined,
                  title: '이용약관',
                  onTap: () => _openWebUri(AppConfig.termsUri),
                ),
                _IconSettingRow(
                  icon: Icons.help_outline_rounded,
                  title: '고객 지원 · 문의',
                  onTap: () => _openWebUri(AppConfig.supportUri),
                ),
              ],
            ),
          ),
        ),
      );

  // ---------------- 가족 초대 / 관리 하단 시트 ----------------

  Future<void> _showInviteChoiceSheet(BuildContext context) async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const TossGraphic(TossGraphicKind.kakaoTalk, size: 36),
                title: const Text('카카오톡으로 초대', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('링크를 보내고 내가 수락하면 가족으로 들어와요'),
                onTap: () => Navigator.pop(ctx, 'link'),
              ),
              ListTile(
                leading: const TossGraphic(TossGraphicKind.qrCode, size: 36),
                title: const Text('초대 코드 그림으로 초대', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('옆에 있는 가족이 카메라로 찍으면 바로 들어와요'),
                onTap: () => Navigator.pop(ctx, 'qr'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (how == 'link') {
      await _shareInviteLink(context);
    } else if (how == 'qr') {
      await _showInviteQrDialog(context);
    }
  }

  Future<void> _shareInviteLink(BuildContext context) async {
    final String link;
    try {
      link = await home.createInvite(link: true);
    } catch (e) {
      if (context.mounted) showToast(context, '초대 링크를 못 만들었어요 ($e)');
      return;
    }
    await SharePlus.instance.share(ShareParams(
      text: '냥캠 가족 초대예요. 눌러서 들어와 주세요 (10분 동안만 쓸 수 있어요)\n$link',
      subject: '냥캠 가족 초대',
    ));
    if (context.mounted) showToast(context, '상대가 링크를 누르면 수락 버튼이 표시돼요');
  }

  Future<void> _showInviteQrDialog(BuildContext context) async {
    final String link;
    try {
      link = await home.createInvite();
    } catch (e) {
      if (context.mounted) showToast(context, '초대 코드를 못 만들었어요 ($e)');
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(context: context, builder: (_) => _InviteQrDialog(link));
  }

  Future<void> _showFamilyManageSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: home,
        builder: (ctx, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '가족 구성원',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: TossColors.ink900),
                      ),
                    ),
                    Text(
                      '${home.members.length}/${HomeStore.maxMembers}명',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: TossColors.blue),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final m in home.members)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: TossGraphic(
                      m.isOwner ? TossGraphicKind.ownerCrown : TossGraphicKind.personAvatar,
                      size: 36,
                    ),
                    title: Text(
                      '${m.name}${m.uid == home.uid ? ' (나)' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: TossColors.ink900),
                    ),
                    subtitle: Text(
                      m.isOwner ? '주인 · 카메라 연동 및 가족 초대' : '가족 구성원',
                      style: const TextStyle(fontSize: 13, color: TossColors.ink500),
                    ),
                    trailing: home.isOwner && !m.isOwner
                        ? TextButton(
                            onPressed: () => _confirmRemoveMember(ctx, m.uid, m.name),
                            child: const Text('내보내기', style: TextStyle(color: TossColors.red)),
                          )
                        : null,
                  ),
                if (home.pendingHome != null)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: TossColors.tileGray, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('주인의 수락을 기다리는 중이에요', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        TextButton(onPressed: home.cancelRequest, child: const Text('요청 취소')),
                      ],
                    ),
                  ),
                if (home.joinNotice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(home.joinNotice!, style: const TextStyle(color: TossColors.red, fontSize: 13)),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (home.isOwner && home.members.length == 1)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            final err = await scanAndAddCamera(context, title: '주인 폰의 가족 초대 코드를 찍어주세요');
                            if (err != null && context.mounted) showToast(context, err);
                          },
                          child: const Text('다른 가족에 들어가기'),
                        ),
                      ),
                    if (home.isOwner && home.members.length == 1 && home.hasDeviceSlot)
                      const SizedBox(width: 10),
                    if (home.isOwner && home.hasDeviceSlot)
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showInviteChoiceSheet(context);
                          },
                          child: const Text('가족 초대하기'),
                        ),
                      ),
                    if (!home.isOwner)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _confirmLeaveFamily(context);
                          },
                          child: const Text('가족 나가기', style: TextStyle(color: TossColors.red)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRemoveMember(BuildContext context, String uid, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("'$name'님을 가족에서 내보낼까요?"),
        content: const Text('이 사람 화면에서 카메라와 기록이 사라져요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('내보내기', style: TextStyle(color: TossColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await home.removeMember(uid);
  }

  Future<void> _confirmLeaveFamily(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('가족에서 나갈까요?'),
        content: const Text('주인의 카메라·기록·달성이 이 폰에서 사라져요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('나가기', style: TextStyle(color: TossColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) await home.leave();
  }

  // ---------------- 연동된 카메라 관리 시트 ----------------

  Future<void> _showCamerasManageSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: Listenable.merge([pairing, home]),
        builder: (ctx, _) {
          final canManage = canManageCameras;
          final cams = pairing.cameras;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '연동된 카메라',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: TossColors.ink900),
                        ),
                      ),
                      Text(
                        '${cams.length}/${PairingStore.maxCameras}대',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: TossColors.blue),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (cams.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('아직 연동된 카메라가 없어요.', style: TextStyle(color: TossColors.ink500)),
                    ),
                  for (final c in cams)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const TossGraphic(TossGraphicKind.cameraDevice, size: 32),
                      title: Text(c.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: c.alias != null && c.alias != c.info.name
                          ? Text('원래 이름: ${c.info.name}', style: const TextStyle(fontSize: 12.5))
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () async {
                              final v = await showNameDialog(
                                ctx,
                                title: '카메라 별명',
                                initial: c.displayName,
                                hint: c.info.name,
                              );
                              if (v != null) pairing.renameCamera(c.id, v);
                            },
                            child: const Text('별명'),
                          ),
                          if (canManage && !home.ready)
                            TextButton(
                              onPressed: () => _showCameraShareDialog(ctx, c),
                              child: const Text('공유'),
                            ),
                          if (canManage)
                            TextButton(
                              onPressed: () => _confirmUnpairCamera(ctx, c),
                              child: const Text('해제', style: TextStyle(color: TossColors.red)),
                            ),
                        ],
                      ),
                    ),
                  if (canManage && cams.length < PairingStore.maxCameras) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          final err = await scanAndAddCamera(context);
                          if (err != null && context.mounted) showToast(context, err);
                        },
                        child: const Text('새 카메라 추가하기'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showCameraShareDialog(BuildContext context, SavedCamera saved) {
    final info = saved.info;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('카메라 공유 코드'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("가족 폰의 냥캠 앱으로 찍으면 '${info.name}'을 함께 볼 수 있어요."),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: info.toUri(), size: 220),
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기'))],
      ),
    );
  }

  Future<void> _confirmUnpairCamera(BuildContext context, SavedCamera saved) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("'${saved.displayName}' 연동을 해제할까요?"),
        content: const Text('다시 보려면 카메라 화면의 코드를 새로 찍어야 해요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('해제', style: TextStyle(color: TossColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) pairing.removeCamera(saved.id);
  }

  void _showPcConnectSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: home,
        builder: (ctx, _) {
          final pcs = home.pcViewers;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PC 바탕화면 연결',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: TossColors.ink900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pcs.isEmpty
                        ? '윈도우 냥캠 앱에 뜬 QR 코드를 이 폰으로 찍으면 내 고양이와 카메라가 PC에 연결돼요. (가족·PC 합계 최대 ${HomeStore.maxRegisteredDevices}대, 현재 ${home.registeredDeviceCount}대)'
                        : '가족과 PC를 합쳐 최대 ${HomeStore.maxRegisteredDevices}대까지 등록할 수 있어요 (현재 ${home.registeredDeviceCount}/${HomeStore.maxRegisteredDevices}대).',
                    style: const TextStyle(fontSize: 13, color: TossColors.ink500),
                  ),
                  const SizedBox(height: 12),
                  for (final pc in pcs)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: TossColors.tileGray,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const TossGraphic(TossGraphicKind.qrCode, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(pc.name, style: const TextStyle(fontWeight: FontWeight.w700, color: TossColors.ink900)),
                                const Text('읽기 전용 · 바탕화면 동기화 중', style: TextStyle(fontSize: 12, color: TossColors.ink500)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await home.removePcViewer(pc.uid);
                              if (context.mounted) showToast(context, "'${pc.name}' 연결을 끊었어요");
                            },
                            child: const Text('해제', style: TextStyle(color: TossColors.red)),
                          ),
                        ],
                      ),
                    ),
                  if (home.hasDeviceSlot) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: TossColors.blue,
                          foregroundColor: TossColors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          final res = await scanAndConnectPc(context);
                          if (res != null && context.mounted) showToast(context, res.message);
                        },
                        child: const Text('PC 화면 QR 찍기', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------- 리스트 구성 위젯 ----------------

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: TossColors.ink500,
            letterSpacing: -0.2,
          ),
        ),
      );
}

class _SectionGap extends StatelessWidget {
  const _SectionGap();

  @override
  Widget build(BuildContext context) => Container(
        height: 10,
        margin: const EdgeInsets.symmetric(vertical: 10),
        color: TossColors.pageBg,
      );
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.graphic,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.highlightTrailing = false,
    this.onTap,
  });

  final TossGraphicKind graphic;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final bool highlightTrailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TossColors.tileGray,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: TossGraphic(graphic, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TossColors.ink900,
                        letterSpacing: -0.25,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(fontSize: 12.5, color: TossColors.ink500, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Text(
                  trailingText!,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: highlightTrailing ? FontWeight.w700 : FontWeight.w600,
                    color: highlightTrailing ? TossColors.blue : TossColors.ink500,
                  ),
                ),
              ],
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded, color: TossColors.ink300, size: 22),
              ],
            ],
          ),
        ),
      );
}

class _IconSettingRow extends StatelessWidget {
  const _IconSettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TossColors.tileGray,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 21, color: TossColors.ink600),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: TossColors.ink900,
                        letterSpacing: -0.25,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: const TextStyle(fontSize: 12.5, color: TossColors.ink500, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded, color: TossColors.ink300, size: 22),
              ],
            ],
          ),
        ),
      );
}

class _InviteQrDialog extends StatefulWidget {
  const _InviteQrDialog(this.link);
  final String link;

  @override
  State<_InviteQrDialog> createState() => _InviteQrDialogState();
}

class _InviteQrDialogState extends State<_InviteQrDialog> {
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
      title: const Text('가족 초대 코드'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('가족 폰의 냥캠 앱(보는 폰)에서 찍으면 내 카메라·기록·달성을 함께 봐요.'),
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
