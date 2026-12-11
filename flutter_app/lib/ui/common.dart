import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../home/home_store.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';
import 'toss_design.dart';

/// 이름·별명 입력 창 (카메라 이름, 카메라 별명, 내 별명). 저장하면 입력값, 취소하면 null.
Future<String?> showNameDialog(BuildContext context, {required String title, required String initial, String? hint}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: PairingStore.nameMax,
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        decoration: InputDecoration(hintText: hint, counterText: ''),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('저장')),
      ],
    ),
  );
}

/// 카메라 화면 위에 띄우는 둥근 글씨 표시.
class Pill extends StatelessWidget {
  const Pill(this.text, this.background, {super.key, this.leading});

  final String text;
  final Color background;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(50)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      );
}

/// QR 스캔 화면 (카메라 연동 QR·가족 초대 QR). 찍은 QR 원문을 돌려준다 (취소하면 null).
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key, this.title = '카메라 폰의 QR을 찍어주세요'});

  final String title;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: Text(widget.title)),
        body: MobileScanner(
          controller: _controller,
          onDetect: (capture) {
            final raw = capture.barcodes.firstOrNull?.rawValue;
            if (raw == null || _done) return;
            _done = true;
            Navigator.pop(context, raw);
          },
        ),
      );
}

/// QR 스캔 전 카메라 권한을 확인한다. 영구 거절(또는 iOS 거절) 상태면 바로 앱 설정 창으로 보낸다.
Future<bool> _ensureCameraPermissionForQr(BuildContext context) async {
  var status = await Permission.camera.status;
  if (!status.isGranted) {
    status = await Permission.camera.request();
  }
  if (status.isGranted) return true;
  if (!context.mounted) return false;
  if (status.isPermanentlyDenied || status.isRestricted) {
    showToast(context, '카메라 권한이 꺼져 있어요. 설정에서 허용해 주세요');
    unawaited(openAppSettings());
  } else {
    showToast(context, 'QR 코드를 찍으려면 카메라 권한이 필요해요');
  }
  return false;
}

/// QR을 찍어 카메라를 추가하거나(카메라 연동 QR) 가족에 들어간다(가족 초대 QR).
/// 실패하면 사람이 읽을 문구, 성공·취소면 null.
Future<String?> scanAndAddCamera(BuildContext context, {String title = '카메라 폰의 QR을 찍어주세요'}) async {
  if (!await _ensureCameraPermissionForQr(context) || !context.mounted) return null;
  final raw = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => QrScanScreen(title: title)));
  if (raw == null || !context.mounted) return null;
  return handleScannedLink(raw, context: context);
}

/// PC 화면에 뜬 QR(catcam://pc?...)을 찍고 확인 팝업 후 읽기 전용 뷰어로 연결한다.
Future<({bool ok, String message})?> scanAndConnectPc(BuildContext context) async {
  if (!await _ensureCameraPermissionForQr(context) || !context.mounted) return null;
  final raw = await Navigator.push<String>(
    context,
    MaterialPageRoute(builder: (_) => const QrScanScreen(title: 'PC 화면의 QR을 찍어주세요')),
  );
  if (raw == null || !context.mounted) return null;
  final pc = HomeStore.parsePcPairing(raw);
  if (pc == null) {
    return (ok: false, message: 'PC에 띄운 냥캠 연결 QR이 아니에요');
  }
  final ok = await confirmPcConnectDialog(context, pc.pcName);
  if (!ok) return null;
  final err = await HomeStore.instance.approvePcPairing(
    sid: pc.sid,
    sec: pc.sec,
    pcUid: pc.pcUid,
    pcName: pc.pcName,
  );
  if (err != null) return (ok: false, message: err);
  return (ok: true, message: "'${pc.pcName}' 바탕화면에 내 고양이를 띄웠어요");
}

Future<bool> confirmPcConnectDialog(BuildContext context, String pcName) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text("'$pcName'와 연결할까요?"),
      content: const Text(
        '허용하면 이 PC가 가족 기기로 함께 연결되어 바탕화면에 고양이 상태가 뜨고, 집에 연동된 카메라도 바로 연결돼요.\n(가족·PC 합계 최대 3대까지 등록할 수 있어요.)',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: TossColors.blue, foregroundColor: TossColors.white),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('연결 허용'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// 찍은 QR·딥링크 처리 (스캔 화면과 폰 기본 카메라 링크가 같이 쓴다).
Future<String?> handleScannedLink(String raw, {BuildContext? context}) async {
  final home = HomeStore.instance;
  final pc = HomeStore.parsePcPairing(raw);
  if (pc != null) {
    if (context == null || !context.mounted) return '앱 설정 → PC 바탕화면 연결하기에서 QR을 찍어 주세요';
    final ok = await confirmPcConnectDialog(context, pc.pcName);
    if (!ok) return 'PC 연결을 취소했어요';
    return await home.approvePcPairing(sid: pc.sid, sec: pc.sec, pcUid: pc.pcUid, pcName: pc.pcName) ??
        "'${pc.pcName}'에 고양이를 연결했어요";
  }
  final invite = HomeStore.parseInvite(raw);
  if (invite != null) {
    if (!home.isOwner && home.ready) return '이미 다른 가족이에요. 가족 나가기를 한 뒤 다시 찍어 주세요.';
    if (home.isOwner && home.members.length > 1) return '내 가족이 있어서 다른 가족에 들어갈 수 없어요.';
    if (invite.$3) {
      // 카톡 링크: 바로 들어가지 않고 주인에게 요청 → 주인이 수락하면 자동으로 들어간다.
      return await home.requestJoin(invite.$1, invite.$2) ?? '주인에게 들어가기 요청을 보냈어요. 주인이 수락하면 바로 들어가요.';
    }
    return home.join(invite.$1, invite.$2);
  }
  final info = PairInfo.parse(raw);
  if (info == null) return '냥캠 QR이 아니에요';
  // 집(가족) 기능이 켜져 있으면 카메라 연동은 주인만. 가족은 주인 카메라를 자동으로 받는다.
  if (home.ready && !home.isOwner) return '카메라 연동은 주인만 할 수 있어요. 주인이 연동하면 자동으로 보여요.';
  if (PairingStore.instance.addCamera(info) == AddResult.full) {
    return '카메라는 ${PairingStore.maxCameras}대까지 연동할 수 있어요. 하나를 연동 해제한 뒤 추가해 주세요.';
  }
  return null;
}

void showToast(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
