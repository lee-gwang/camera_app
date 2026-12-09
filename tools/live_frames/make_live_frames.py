"""
라이브 액티비티 애니메이션용 프레임 그림을 만든다.

처음 목업(cat_widget_mockup.html)의 SVG + CSS 애니메이션을 시점별로 멈춰서 Chrome headless로
10컷씩 찍고, 위젯 확장의 에셋(ios/CatCamWidgets/Assets.xcassets/Frames)으로 저장한다.
앱이 1초마다 ContentState.frame을 올리면 위젯이 sceneN / faceN / meterN 그림을 갈아 끼운다.

실행: python make_live_frames.py [미리보기 폴더]   (pillow 필요 / Chrome 또는 Edge 필요)
"""
import io
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "ios" / "CatCamWidgets" / "Assets.xcassets" / "Frames"
FRAMES = 10
STEP = 0.48  # 10컷 x 0.48초 = 4.8초 = 앞발·고개(2.4초) 2바퀴, 꼬리(1.6초) 3바퀴 → 9→0 이음매 없음

CHROMES = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "google-chrome",
    "chromium",
]

# 목업과 같은 키프레임. 털실(roll/spin)만 5초 → 4.8초로 맞춰서 반복 이음매를 없앴다.
CSS = """
*{margin:0;padding:0}
html,body{background:transparent;overflow:hidden}
svg{display:block}
.tail{transform-origin:208px 128px;animation:tail 1.6s ease-in-out infinite}
.paw{transform-origin:128px 112px;animation:swipe 2.4s ease-in-out infinite}
.head{transform-origin:122px 100px;animation:look 2.4s ease-in-out infinite}
.wand{transform-origin:70px -6px;animation:swing 2.4s ease-in-out infinite}
.pupil{animation:eyes 2.4s ease-in-out infinite}
.ball{animation:roll 4.8s ease-in-out infinite}
.ballspin{transform-origin:0 0;animation:spin 4.8s ease-in-out infinite}
.rear{transform-origin:170px 140px;animation:wiggle 2.4s ease-in-out infinite}
.bar{animation:eq 1s ease-in-out infinite}
@keyframes tail{0%,100%{transform:rotate(-8deg)}50%{transform:rotate(14deg)}}
@keyframes swipe{0%,30%,100%{transform:rotate(0)}45%{transform:rotate(-62deg)}55%{transform:rotate(-48deg)}65%{transform:rotate(-70deg)}80%{transform:rotate(0)}}
@keyframes look{0%,100%{transform:rotate(0)}45%,65%{transform:rotate(-7deg)}}
@keyframes swing{0%,100%{transform:rotate(-10deg)}50%{transform:rotate(16deg)}}
@keyframes eyes{0%,100%{transform:translate(-1.5px,-1px)}50%{transform:translate(1.5px,-2px)}}
@keyframes roll{0%,100%{transform:translate(262px,146px)}50%{transform:translate(296px,146px)}}
@keyframes spin{0%,100%{transform:rotate(0)}50%{transform:rotate(240deg)}}
@keyframes wiggle{0%,30%,100%{transform:translateY(0)}40%,70%{transform:translateY(-3px)}}
@keyframes eq{0%,100%{height:6px}50%{height:24px}}
"""

ROOM = """
<defs><linearGradient id="room" x1="0" y1="0" x2="0" y2="1">
 <stop offset="0" stop-color="#5a4466"/><stop offset="1" stop-color="#3b2f4a"/></linearGradient></defs>
<rect width="320" height="160" fill="url(#room)"/>
<polygon points="230,0 300,0 260,110 190,110" fill="#ffffff" opacity=".06"/>
<rect x="0" y="138" width="320" height="22" fill="#2a2233"/>
<ellipse cx="165" cy="146" rx="70" ry="6" fill="#000" opacity=".25"/>
<g class="wand">
 <line x1="70" y1="-6" x2="70" y2="52" stroke="#fffaf3" stroke-width="1.2" opacity=".8"/>
 <g transform="translate(70 56)">
  <ellipse cx="-5" cy="6" rx="4" ry="11" fill="#ff8fab" transform="rotate(20)"/>
  <ellipse cx="5" cy="6" rx="4" ry="11" fill="#7cc6fe" transform="rotate(-20)"/>
  <ellipse cx="0" cy="8" rx="3.5" ry="12" fill="#ffd166"/>
  <circle cx="0" cy="-1" r="4" fill="#ffd166"/>
 </g>
</g>
<g class="ball"><g class="ballspin">
 <circle r="9" fill="#7cc6fe" transform="translate(0 -9)"/>
 <path d="M-8,-12 Q0,-4 8,-12 M-9,-7 Q0,0 9,-7 M-4,-17 Q2,-9 -2,-1" stroke="#3d8fc9" stroke-width="1.3" fill="none"/>
</g></g>
"""

BODY = """
<g class="tail"><path d="M206,128 C236,124 244,96 232,78 C228,72 222,76 226,82 C234,96 226,114 204,118 Z" fill="#f4a259"/></g>
<g class="rear">
 <ellipse cx="172" cy="120" rx="44" ry="26" fill="#f4a259"/>
 <path d="M150,104 q8,-6 16,0 M170,100 q8,-6 16,0 M190,104 q6,-5 12,0" stroke="#d9803a" stroke-width="3" fill="none" stroke-linecap="round"/>
 <ellipse cx="196" cy="140" rx="14" ry="6" fill="#f4a259"/>
</g>
<ellipse cx="148" cy="140" rx="11" ry="6" fill="#fff3e4"/>
<g class="paw">
 <rect x="120" y="108" width="15" height="34" rx="7.5" fill="#f4a259"/>
 <ellipse cx="127.5" cy="140" rx="9" ry="6" fill="#fff3e4"/>
</g>
"""

HEAD = """
<g class="head">
 <path d="M100,78 L104,52 L120,70 Z" fill="#f4a259"/><path d="M104,72 L106,59 L114,68 Z" fill="#ff9fb2"/>
 <path d="M134,70 L148,52 L148,78 Z" fill="#f4a259"/><path d="M138,68 L146,59 L145,72 Z" fill="#ff9fb2"/>
 <ellipse cx="124" cy="90" rx="30" ry="25" fill="#f4a259"/>
 <path d="M112,68 q4,6 0,10 M124,66 v10 M136,68 q-4,6 0,10" stroke="#d9803a" stroke-width="3" fill="none" stroke-linecap="round"/>
 <ellipse cx="124" cy="101" rx="13" ry="9" fill="#fff3e4"/>
 <ellipse cx="112" cy="88" rx="6" ry="7" fill="#2a2233"/><ellipse cx="136" cy="88" rx="6" ry="7" fill="#2a2233"/>
 <g class="pupil"><circle cx="110" cy="85" r="2.2" fill="#fff"/><circle cx="134" cy="85" r="2.2" fill="#fff"/></g>
 <path d="M121,97 h6 l-3,3 z" fill="#ff7a90"/>
 <path d="M124,100 q-3,5 -7,3 M124,100 q3,5 7,3" stroke="#2a2233" stroke-width="1.4" fill="none" stroke-linecap="round"/>
 <ellipse cx="103" cy="98" rx="5" ry="3" fill="#ff9fb2" opacity=".55"/><ellipse cx="145" cy="98" rx="5" ry="3" fill="#ff9fb2" opacity=".55"/>
 <path d="M96,96 h-12 M96,100 l-11,3 M152,96 h12 M152,100 l11,3" stroke="#fffaf3" stroke-width="1" opacity=".8"/>
</g>
"""


def paused(t: float) -> str:
    """이 프레임 안의 모든 애니메이션을 t초 시점에 멈춘다."""
    return f"--t:-{t:.3f}s"


def page(frames_html: list[str], w: int, h: int, step: float = STEP) -> str:
    cells = "".join(
        f'<div class="f" style="width:{w}px;height:{h}px;{paused(i * step)}">{f}</div>'
        for i, f in enumerate(frames_html)
    )
    css = CSS + ".f *{animation-delay:var(--t)!important;animation-play-state:paused!important}"
    return f"<!doctype html><meta charset=utf8><style>{css}</style>{cells}"


def scene_svg(w: int, h: int) -> str:
    return f'<svg width="{w}" height="{h}" viewBox="0 0 320 160">{ROOM}{BODY}{HEAD}</svg>'


def face_svg(s: int) -> str:
    # 머리만 (귀 끝~수염까지) 정사각형으로 자른 투명 배경 아이콘
    return f'<svg width="{s}" height="{s}" viewBox="80 46 88 88">{HEAD}</svg>'


def meter_html(w: int, h: int, i: int) -> str:
    # 목업 .meter: 막대 5개(4px, 간격 3px, 높이 6~24px), 서로 다른 지연. 4배 크기로 그린다.
    k = w / 32
    delays = [0, -0.2, -0.5, -0.7, -0.35]
    t = i * 0.37  # 막대는 무작위처럼 보이면 되니 프레임 간격을 엇갈리게
    bars = "".join(
        f'<span class="bar" style="display:block;width:{4 * k}px;border-radius:{2 * k}px;'
        f'background:#ffd166;animation-delay:{d - t:.3f}s!important;animation-play-state:paused;'
        f'transform:scaleY(1);transform-origin:bottom"></span>'
        for d in delays
    )
    return (f'<div style="display:flex;align-items:flex-end;gap:{3 * k}px;height:{h}px;width:{w}px;'
            f'zoom:1">{bars}</div>')


def shoot(html: str, w: int, h: int) -> Image.Image:
    chrome = next((c for c in CHROMES if Path(c).exists() or c in ("google-chrome", "chromium")), None)
    with tempfile.TemporaryDirectory() as d:
        src = Path(d) / "p.html"
        png = Path(d) / "p.png"
        src.write_text(html, encoding="utf-8")
        subprocess.run([
            chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars",
            "--force-device-scale-factor=1", "--default-background-color=00000000",
            f"--window-size={w},{h}", f"--screenshot={png}", src.as_uri(),
        ], check=True, capture_output=True, timeout=120)
        return Image.open(png).convert("RGBA").copy()


def frames_from_column(img: Image.Image, w: int, h: int, count: int = FRAMES) -> list[bytes]:
    out = []
    for i in range(count):
        buf = io.BytesIO()
        img.crop((0, i * h, w, (i + 1) * h)).save(buf, "PNG", optimize=True)
        out.append(buf.getvalue())
    return out


def write_imagesets(prefix: str, frames: list[bytes], out: Path = OUT):
    OUT = out
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}\n')
    for i, data in enumerate(frames):
        d = OUT / f"{prefix}{i}.imageset"
        d.mkdir(exist_ok=True)
        (d / f"{prefix}{i}.png").write_bytes(data)
        (d / "Contents.json").write_text(
            '{"images":[{"idiom":"universal","filename":"%s%d.png"}],"info":{"author":"xcode","version":1}}\n' % (prefix, i))
    print(f"{prefix}0~{len(frames) - 1}: {sum(len(f) for f in frames) // 1024} KB")


def main():
    preview = Path(sys.argv[1]) if len(sys.argv) > 1 else None

    sw, sh = 552, 276  # 잠금화면 92pt x 3배. 화면보다 큰 그림은 라이브 액티비티에서 안 그려질 수 있어 딱 맞춤
    col = shoot(page([scene_svg(sw, sh)] * FRAMES, sw, sh), sw, sh * FRAMES)
    scene = frames_from_column(col, sw, sh)
    write_imagesets("scene", scene)

    fs = 72  # 다이나믹 아일랜드 24pt x 3배
    col = shoot(page([face_svg(fs)] * FRAMES, fs, fs), fs, fs * FRAMES)
    face = frames_from_column(col, fs, fs)
    write_imagesets("face", face)

    mw, mh = 80, 66  # 막대 22pt x 3배
    meters = "".join(f'<div style="width:{mw}px;height:{mh}px">{meter_html(mw, mh, i)}</div>' for i in range(FRAMES))
    lo, hi = 6 * mw // 32, 24 * mw // 32  # 목업 막대 높이 6~24px를 그림 크기에 맞게
    css = CSS.replace("{height:6px}", f"{{height:{lo}px}}", 1).replace("50%{height:24px}", f"50%{{height:{hi}px}}")
    col = shoot(f"<!doctype html><meta charset=utf8><style>{css}</style>{meters}", mw, mh * FRAMES)
    meter = frames_from_column(col, mw, mh)
    write_imagesets("meter", meter)

    # 앱 PIP(다른 앱 위에 떠 있는 작은 창)용: 부드럽게 10fps, 48컷 = 4.8초 한 바퀴 (털실까지 이음매 없음)
    pw, ph, pn = 480, 240, 48
    col = shoot(page([scene_svg(pw, ph)] * pn, pw, ph, step=0.1), pw, ph * pn)
    write_imagesets("pip", frames_from_column(col, pw, ph, pn), ROOT / "ios" / "CatCam" / "Assets.xcassets" / "PipFrames")

    if preview:  # 확인용: 프레임들을 한 장에 이어붙인 그림
        preview.mkdir(parents=True, exist_ok=True)
        for name, frames, w, h in [("scene", scene, sw, sh), ("face", face, fs, fs), ("meter", meter, mw, mh)]:
            sheet = Image.new("RGBA", (w * 5, h * 2), (20, 18, 26, 255))
            for i, data in enumerate(frames):
                im = Image.open(io.BytesIO(data))
                sheet.alpha_composite(im, ((i % 5) * w, (i // 5) * h))
            sheet.save(preview / f"{name}.png")


if __name__ == "__main__":
    main()
