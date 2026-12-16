"""Render REFIT's original, captioned public-source QA previews with FFmpeg."""

import json
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


CLIPS = [
    {
        'id': 'dart-00414850', 'name': '효성ITX', 'color': 'A8C1F5',
        'background': '182C46', 'panel': '3D577A',
        'work': ('컨택센터 위탁 운영', '기업 고객 상담 업무'),
        'scope': ('운영과 구축을 함께 지원', '인프라 구축 · 운영 진단 · 상담 교육'),
        'source': '효성ITX 공식 홈페이지 · Contact Center Service',
        'url': 'https://www.hyosungitx.com/ko/business/contactCenterService.do',
    },
    {
        'id': 'dart-00372873', 'name': 'KT is', 'color': '9DDAC7',
        'background': '153630', 'panel': '365E53',
        'work': ('KT 고객센터 운영', '유·무선 상품과 서비스 상담'),
        'scope': ('컨택센터 운영과 품질관리', '운영 진단 · 상담 품질관리 · 후속 교육'),
        'source': 'KT is 공식 홈페이지 · 고객센터와 BPO 서비스',
        'url': 'https://www.ktis.co.kr/BPOService',
        'supportingUrl': 'https://www.ktis.co.kr/customerCenterTask',
    },
    {
        'id': 'dart-00372882', 'name': 'KT CS', 'color': 'F1BD99',
        'background': '301A2A', 'panel': '60364E',
        'work': ('기업·기관 고객센터 운영', '고객센터 위탁 운영'),
        'scope': ('시스템과 운영을 함께 지원', '시스템 구축 · 상담 인력 양성 · 컨설팅'),
        'source': 'KT CS 공식 홈페이지 · AICC 사업 소개',
        'url': 'https://www.ktcs.co.kr/bizContactIntroduce.do',
    },
]

FRAME = '''[Script Info]
ScriptType: v4.00+
PlayResX: 1280
PlayResY: 720
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Body,Malgun Gothic,31,&H00E8E0E8,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1
Style: Heading,Malgun Gothic,75,&H00F8F2F7,&H00FFFFFF,&H00000000,&H00000000,-1,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1
Style: Label,Malgun Gothic,24,&H00D6BBCF,&H00FFFFFF,&H00000000,&H00000000,-1,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1
Style: Shape,Malgun Gothic,20,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
'''


def stamp(second):
    return f'0:00:{second:02d}.00'


def line(start, stop, style, text, layer=1):
    return f'Dialogue: {layer},{stamp(start)},{stamp(stop)},{style},,0,0,0,,{text}\n'


def words(start, stop, style, x, y, body, attrs=''):
    return line(start, stop, style, rf'{{\pos({x},{y}){attrs}}}{body}')


def block(x, y, width, height, color, stop=10):
    bgr = color[4:6] + color[2:4] + color[:2]
    return line(0, stop, 'Shape', rf'{{\pos({x},{y})\1c&H{bgr}&\p1}}m 0 0 l {width} 0 {width} {height} 0 {height}', 0)


def mix(start, end, amount):
    return ''.join(f'{round(int(start[i:i + 2], 16) * (1 - amount) + int(end[i:i + 2], 16) * amount):02X}'
                   for i in (0, 2, 4))


def render(out, clip):
    scenes = [
        (0, 2, '컨택센터 운영 소개', clip['name'], '공개자료로 보는 서비스 범위'),
        (2, 5, '제공 업무', *clip['work']),
        (5, 8, '공개자료로 확인한 범위', *clip['scope']),
        (8, 10, '출처', '공식 자료', clip['source']),
    ]
    background, panel, accent = clip['background'], clip['panel'], clip['color']
    rule = mix(background, accent, 0.43)
    design = FRAME + block(44, 44, 1192, 2, rule) + block(44, 610, 1192, 2, rule)
    design += block(1012, 94, 224, 80, panel)
    design += block(1054, 185, 182, 65, mix(panel, background, 0.30))
    design += block(1105, 261, 131, 46, mix(panel, background, 0.61)) + block(44, 566, 164, 4, accent)
    design += words(0, 10, 'Label', 56, 640, '리핏 제작 · 공개자료 기반 샘플')
    design += words(0, 10, 'Label', 1071, 640, 'REFIT')
    cues = ['WEBVTT', '']
    for start, stop, title, heading, body in scenes:
        design += words(start, stop, 'Label', 58, 129, title, r'\fad(220,160)')
        design += words(start, stop, 'Heading', 54, 231, heading, r'\fad(220,160)' if start == 0 else r'\fs61\fad(220,160)')
        design += words(start, stop, 'Body', 58, 410, body, r'\fad(220,160)')
        cues.extend([f'00:00:{start:02d}.000 --> 00:00:{stop:02d}.000', f'{heading} — {body}', ''])

    path = out / clip['id']
    path.mkdir(exist_ok=True)
    (path / 'captions.vtt').write_text('\n'.join(cues), encoding='utf-8')
    with TemporaryDirectory() as tmp:
        Path(tmp, 'scenes.ass').write_text(design, encoding='utf-8')
        subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-f', 'lavfi',
                        '-i', f'color=c=0x{background}:s=1280x720:r=24:d=10', '-vf', 'ass=scenes.ass',
                        '-c:v', 'libx264', '-threads', '2', '-crf', '19', '-pix_fmt', 'yuv420p',
                        '-movflags', '+faststart', str(path / 'intro.mp4')], cwd=tmp, check=True)
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-ss', '1', '-i',
                    str(path / 'intro.mp4'), '-frames:v', '1', '-q:v', '2', str(path / 'poster.jpg')], check=True)


if __name__ == '__main__':
    output = Path(__file__).resolve().parent
    for company in CLIPS:
        render(output, company)
    (output / 'sources.json').write_text(json.dumps(CLIPS, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
