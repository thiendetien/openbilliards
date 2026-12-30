# Copyright (c) 2026 Bida Sim fork authors.
#
# ui_sfx.py — the sounds beside those of the balls: buttons, fouls, a drill done and a
# cup won. Recordings and jingles that are CC0 (assets/sfx/CREDITS.md says whose), cut to where they
# start and brought to one loudness.
#
#   python tools/ui_sfx.py packs              -> assets/sfx/ui-*.wav, as PICK says
#   python tools/ui_sfx.py packs page.html    -> a page to listen to all of them and choose
#
# `packs`: a folder with the unpacked archives anywhere below it.
import base64
import json
import os
import subprocess
import sys
import wave
from concurrent.futures import ThreadPoolExecutor

import numpy as np

RATE, OUT = 44100, os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')

# sound: what it is for, how loud (of 1.0), what there is to choose from
SOUNDS = {
    'tap': ('Nút bấm', 'mọi nút thường', 0.30, ['click1.wav', 'click2.wav', 'switch10.wav', 'click_001.ogg', 'chip-lay-3.ogg', 'wooden_01.ogg', 'rollover4.wav']),
    'step': ('Đổi lựa chọn', 'mũi tên, thẻ, công cụ trong trận', 0.24, ['switch17.wav', 'switch30.wav', 'click4.wav', 'tick_002.ogg', 'switch8.wav', 'chips-stack-4.ogg', 'rollover2.wav']),
    'back': ('Quay lại', 'Quay lại, Hủy, Xong', 0.28, ['rollover2.wav', 'click2.wav', 'switch11.wav', 'back_002.ogg', 'bookPlace1.ogg', 'switch_02.ogg']),
    'go': ('Nút vàng', 'Vào bàn, Đồng ý', 0.38, ['switch38.wav', 'switch15.wav', 'bookPlace2.ogg', 'metalLatch.ogg', 'chips-stack-3.ogg', 'wooded_box_open.ogg', 'switch32.wav']),
    'no': ('Không được', 'bấm vào đồ còn khóa', 0.30, ['error_008.ogg', 'dum.wav', 'error_006.ogg', 'error_004.ogg', 'jingles_HIT13.ogg']),
    'set': ('Đặt bi cái', 'thả bi xuống bàn', 0.26, ['bookPlace1.ogg', 'rollover6.wav', 'chip-lay-3.ogg', 'bookPlace3.ogg', 'click2.wav']),
    'tick': ('5 giây cuối', 'chơi mạng, sắp hết giờ', 0.26, ['tick_002.ogg', 'switch17.wav', 'click_001.ogg', 'wooden_03.ogg', 'click4.wav']),
    'foul': ('Phạm lỗi', 'cú đánh bị lỗi', 0.40, ['negative_sound2.wav', 'jingles_HIT13.ogg', 'jingles_HIT14.ogg', 'error_008.ogg', 'dum.wav', 'jingles_HIT00.ogg']),
    'good': ('Đạt bài tập', 'Luyện tập, có điểm', 0.30, ['confirmation_001.ogg', 'jingles_PIZZA10.ogg', 'jingles_SAX00.ogg', 'question_004.ogg', 'jingles_HIT08.ogg']),
    'cup': ('Vô địch giải', '', 0.50, ['WinBrass.wav', 'WinStrings.wav', 'WinFantasia.wav', 'WinGrandPiano.wav', 'jingles_HIT16.ogg']),
}
# the letter chosen for each (by ear, by the owner), A when it is not here, '' for none
PICK = {'tap': 'C', 'step': 'C', 'back': 'B', 'set': 'C', 'tick': 'B', 'foul': 'D', 'cup': 'B'}


def decoded(path):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-ac', '1', '-ar', str(RATE), '-f', 's16le', '-'], capture_output=True, check=True).stdout
    return np.frombuffer(raw, '<i2') / 32768.0


def ready(name, loud):
    x = decoded(WHERE[name.lower()])
    on = np.flatnonzero(np.abs(x) > np.abs(x).max() * 0.02)
    x = x[max(on[0] - 40, 0):min(on[-1] + 2200, len(x))].copy()
    n = min(len(x) // 3, 600)
    x[:30] *= np.linspace(0, 1, 30)
    x[-n:] *= np.linspace(1, 0, n)
    # as loud as its loudest 30 ms, so that a click and a tune sit side by side
    w = min(int(0.030 * RATE), len(x))
    power = np.sqrt(np.convolve(x * x, np.ones(w) / int(0.030 * RATE), 'valid').max())
    return x * min(loud * 0.42 / power, 1.2 * loud / np.abs(x).max())


def written(path, x):
    with wave.open(path, 'wb') as w:
        w.setparams((1, 2, RATE, len(x), 'NONE', ''))
        w.writeframes(np.round(x * 32767).astype('<i2').tobytes())


def mp3(x):
    raw = np.round(x * 32767).astype('<i2').tobytes()
    r = subprocess.run(['ffmpeg', '-v', 'error', '-f', 's16le', '-ar', str(RATE), '-ac', '1', '-i', '-', '-b:a', '96k', '-f', 'mp3', '-'], input=raw, capture_output=True, check=True)
    return 'data:audio/mpeg;base64,' + base64.b64encode(r.stdout).decode()


WHERE = {f.lower(): os.path.join(d, f) for d, _, fs in os.walk(sys.argv[1]) for f in fs}
if len(sys.argv) > 2:
    jobs = [(k, n, v[2]) for k, v in SOUNDS.items() for n in v[3]]
    with ThreadPoolExecutor(8) as pool:
        clips = list(pool.map(lambda j: mp3(ready(j[1], j[2])), jobs))
    data = [{'id': k, 'name': v[0], 'note': v[1], 'clips': [c for j, c in zip(jobs, clips) if j[0] == k]} for k, v in SOUNDS.items()]
    page = open(os.path.join(os.path.dirname(__file__), 'ui_sfx.html'), encoding='utf8').read()
    open(sys.argv[2], 'w', encoding='utf8', newline='').write(page.replace('"SOUNDS"', json.dumps(data, ensure_ascii=False)))
else:
    for k, v in SOUNDS.items():
        letter = PICK.get(k, 'A')
        path = os.path.join(OUT, 'ui-%s.wav' % k)
        x = ready(v[3]['ABCDEFGH'.index(letter)], v[2]) if letter else np.zeros(100)
        written(path, x)
        print('ui-%-6s %s %-22s %.2f s  peak %.2f' % (k, letter, v[3]['ABCDEFGH'.index(letter)] if letter else '-', len(x) / RATE, np.abs(x).max()))
