import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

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
  const Pill(this.text, this.background, {super.key});

  final String text;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(50)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      );
}

/// 카메라 폰 QR 스캔 화면. 찍은 QR 원문을 돌려준다 (취소하면 null).
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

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
        appBar: AppBar(title: const Text('카메라 폰의 QR을 찍어주세요')),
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

/// QR을 찍어 카메라를 추가한다. 실패하면 사람이 읽을 문구, 성공·취소면 null.
Future<String?> scanAndAddCamera(BuildContext context) async {
  final raw = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const QrScanScreen()));
  if (raw == null) return null;
  final info = PairInfo.parse(raw);
  if (info == null) return '냥캠 카메라 QR이 아니에요';
  if (PairingStore.instance.addCamera(info) == AddResult.full) {
    return '카메라는 ${PairingStore.maxCameras}대까지 연동할 수 있어요. 하나를 연동 해제한 뒤 추가해 주세요.';
  }
  return null;
}

void showToast(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
