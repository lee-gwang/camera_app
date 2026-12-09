import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../home/home_store.dart';
import '../pairing/pair_info.dart';
import '../pairing/pairing_store.dart';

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

/// QR을 찍어 카메라를 추가하거나(카메라 연동 QR) 가족에 들어간다(가족 초대 QR).
/// 실패하면 사람이 읽을 문구, 성공·취소면 null.
Future<String?> scanAndAddCamera(BuildContext context, {String title = '카메라 폰의 QR을 찍어주세요'}) async {
  final raw = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => QrScanScreen(title: title)));
  if (raw == null) return null;
  return handleScannedLink(raw);
}

/// 찍은 QR·딥링크 처리 (스캔 화면과 폰 기본 카메라 링크가 같이 쓴다).
Future<String?> handleScannedLink(String raw) async {
  final home = HomeStore.instance;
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
