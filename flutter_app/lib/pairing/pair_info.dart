/// 카메라 폰의 QR에 담기는 연동 정보 (docs/PROTOCOL.md "1. 연동 QR").
/// - [id]: 카메라 고유 ID (앱 설치마다 하나)
/// - [key]: 비밀키. 이걸 아는 뷰어만 영상을 볼 수 있다
/// - [host]: 같은 와이파이용 카메라 IP (외부망 모드면 빈 값)
/// - [name]: 카메라 폰에서 정한 카메라 이름
class PairInfo {
  const PairInfo({required this.id, required this.key, this.host = '', required this.name});

  final String id;
  final String key;
  final String host;
  final String name;

  static const scheme = 'catcam';
  static const authority = 'pair';
  static const defaultName = '냥캠 카메라';

  /// 공백은 %20으로 넣는다. 예전 안드로이드(Uri.getQueryParameter)·iOS(URLComponents) 앱은 '+'를 공백으로 안 바꾼다.
  String toUri() {
    String q(String k, String v) => '$k=${Uri.encodeComponent(v)}';
    return '$scheme://$authority?${q('id', id)}&${q('key', key)}&${q('ip', host)}&${q('name', name)}';
  }

  static PairInfo? parse(String? text) {
    if (text == null) return null;
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != scheme || uri.host != authority) return null;
    // queryParameters는 '+'도 공백으로 바꾼다 (예전 안드로이드 뷰어 이름 등).
    final p = uri.queryParameters;
    final id = p['id'] ?? '';
    final key = p['key'] ?? '';
    if (id.trim().isEmpty || key.trim().isEmpty) return null;
    final name = p['name'] ?? '';
    return PairInfo(
      id: id,
      key: key,
      host: p['ip'] ?? '',
      name: name.trim().isEmpty ? defaultName : name,
    );
  }

  PairInfo copyWith({String? key, String? host, String? name}) =>
      PairInfo(id: id, key: key ?? this.key, host: host ?? this.host, name: name ?? this.name);

  @override
  bool operator ==(Object other) =>
      other is PairInfo && other.id == id && other.key == key && other.host == host && other.name == name;

  @override
  int get hashCode => Object.hash(id, key, host, name);
}

/// 뷰어가 연동해 둔 카메라 1대. [alias]는 이 뷰어만 쓰는 별명 (없으면 카메라 이름).
class SavedCamera {
  const SavedCamera(this.info, [this.alias]);

  final PairInfo info;
  final String? alias;

  String get id => info.id;
  String get displayName => (alias != null && alias!.trim().isNotEmpty) ? alias! : info.name;

  SavedCamera copyWith({PairInfo? info, String? alias, bool clearAlias = false}) =>
      SavedCamera(info ?? this.info, clearAlias ? null : (alias ?? this.alias));
}

/// 카메라에 등록된 보는 사람. [device]는 기기 이름 (예전 버전 앱이면 빈 값).
class ViewerMember {
  const ViewerMember(this.id, this.name, [this.device = '']);

  final String id;
  final String name;
  final String device;

  @override
  bool operator ==(Object other) =>
      other is ViewerMember && other.id == id && other.name == name && other.device == device;

  @override
  int get hashCode => Object.hash(id, name, device);
}

/// 카메라가 뷰어 연결 요청을 받았을 때의 판정.
enum Admission { ok, full, removed }

enum AddResult { added, updated, full }

enum DeviceRole { unset, camera, viewer }
