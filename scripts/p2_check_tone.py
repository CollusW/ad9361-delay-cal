# -*- coding: utf-8 -*-
"""p2_check_tone.py - STEP2 单音离线判据 (K7 双片板: 4MHz 正弦 @ 64MSPS, 周期16采样)

用法: python p2_check_tone.py <ila_tone.csv> [fs_mhz]
  默认 fs=64.0; BIST 单音 0x3F4=0x5B = Fs/16 = 4MHz, 周期 16 采样 (与 314 @50MSPS 同构)

@author Collus Wang, WorkBuddy-均衡  @date 2026-11-11
@remark 基于 314 v1.2.0 p2_check_tone.py (WorkBuddy-GLM) 采样率参数化
"""
import csv
import math
import sys

if len(sys.argv) < 2:
    sys.exit("用法: python p2_check_tone.py <ila_tone.csv> [fs_mhz]")
path = sys.argv[1]
fs = float(sys.argv[2]) if len(sys.argv) > 2 else 64.0
expect_mhz = fs / 16.0

rows = list(csv.DictReader(open(path)))
print("rows:", len(rows))
print("cols:", list(rows[0].keys())[:8], "...")

col = [c for c in rows[0] if "ch1_adc_i" in c.lower()]
print("ch1 col:", col)
if not col:
    sys.exit("no ch1_adc_i column")
c = col[0]
vals = [r[c] for r in rows if r[c] != ""]


def toint(s):
    s = s.strip()
    try:
        return int(s, 16) if not s.lstrip("-").isdigit() else int(s)
    except ValueError:
        return None


x = [toint(v) for v in vals]
x = [v for v in x if v is not None]
n = len(x)
x = [v - 4096 if v >= 2048 else v for v in x]  # 12bit signed
mean = sum(x) / n
ac = [v - mean for v in x]
p0 = sum(v * v for v in ac) / n
zc = sum(1 for i in range(1, n) if ac[i - 1] * ac[i] < 0)
est_f = zc / 2 * fs / n
best_l, best_v = 0, -1e9
for L in range(2, 64):
    v = sum(ac[i] * ac[i + L] for i in range(n - L)) / (n - L)
    if v > best_v:
        best_v, best_l = v, L
print(f"n={n} mean={mean:.1f} rms={math.sqrt(p0):.1f}")
print(f"zero-cross freq ~ {est_f:.3f} MHz (expect {expect_mhz:.3f})")
print(f"autocorr period = {best_l} samples (expect 16), ratio={best_v/p0:.3f}")
print("first 16:", x[:16])
