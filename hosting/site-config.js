// 냥캠 웹(hosting/) 공통 설정 — 여기 한 곳만 수정하면 개인정보처리방침·이용약관·고객지원·초대 페이지에 모두 반영된다.
// Flutter 앱 쪽 동일 설정: flutter_app/lib/app_config.dart
window.CATCAM_SITE_CONFIG = {
  appName: '냥캠',
  appNameEn: 'Cat Cam',
  hostingOrigin: 'https://catcam-f6d62.web.app',
  supportEmail: 'support@nyangcam.app',
  androidPackage: 'com.example.cat_cam',
  policyEffectiveDate: '2026년 12월 11일',
};

document.addEventListener('DOMContentLoaded', function () {
  var cfg = window.CATCAM_SITE_CONFIG;
  if (!cfg) return;

  document.querySelectorAll('[data-cfg]').forEach(function (el) {
    var key = el.getAttribute('data-cfg');
    if (key && cfg[key] != null) el.textContent = cfg[key];
  });

  document.querySelectorAll('[data-cfg-mailto]').forEach(function (el) {
    var subject = el.getAttribute('data-cfg-subject') || '';
    var href = 'mailto:' + cfg.supportEmail + (subject ? '?subject=' + encodeURIComponent(subject) : '');
    el.setAttribute('href', href);
    if (el.getAttribute('data-cfg-label') === 'email') {
      el.textContent = cfg.supportEmail;
    } else if (el.getAttribute('data-cfg-label') === 'button') {
      el.textContent = '이메일로 문의하기 (' + cfg.supportEmail + ')';
    }
  });

  document.querySelectorAll('[data-cfg-url]').forEach(function (el) {
    var path = el.getAttribute('data-cfg-url') || '';
    var full = cfg.hostingOrigin.replace(/\/$/, '') + path;
    el.setAttribute('href', path || '/');
    el.textContent = full;
  });
});
