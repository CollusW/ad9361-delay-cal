#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#==============================================================================
# analyze_diag2.py —— 离线分析 p2_diag2 三组 ILA 抓取数据
#
#   p2_diag2_prbs.csv  : BIST PRBS 模式
#   p2_diag2_tone.csv  : BIST 单音模式
#   p2_diag2_noise.csv : BIST 关闭基线
#
# 分析内容:
#   1) 各通道基本统计 (取值分布: 均匀=PRBS / 高斯=噪声 / 少数值=单音或卡死)
#   2) 单音正弦判别 (符号翻转率 + 相邻样本平滑度)
#   3) PRBS LFSR 关系检验: 在真实数据上找使校验器可锁定的位映射
#
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================
import csv, sys, os
from collections import Counter

REP = r"F:/CodeWorkAI/Xilinx/F_STD_TX_1053A02_01_V1.07_delay_tune/reports"

def load(name):
    """返回 dict: 列名(短) -> [int,...]"""
    path = os.path.join(REP, name)
    rows = list(csv.reader(open(path)))
    hdr = rows[0]
    data = {h: [] for h in hdr}
    for r in rows[2:]:
        for h, v in zip(hdr, r):
            data[h].append(int(v, 16) if v.strip() and v.strip() != 'X' else 0)
    # 短名映射
    out = {}
    for h in hdr:
        short = h.split('/')[-1].replace('[11:0]', '')
        out[short] = data[h]
    return out

def stats(tag, xs):
    n = len(xs)
    uniq = len(set(xs))
    mean = sum(xs) / n
    # 分布形态: 唯一值数量与极差
    print(f"  {tag:12s}: n={n} uniq={uniq:4d} min=0x{min(xs):03X} max=0x{max(xs):03X} mean={mean:7.1f}")
    return uniq

def sign_changes(xs):
    # 转有符号判符号翻转 (12bit 补码)
    sg = [1 if (x & 0x800) == 0 else -1 for x in xs]
    return sum(1 for i in range(1, len(sg)) if sg[i] != sg[i-1])

def smoothness(xs):
    # 相邻样本平均跳变幅度 / 满量程
    sg = [x - 4096 if x & 0x800 else x for x in xs]
    d = [abs(sg[i+1] - sg[i]) for i in range(len(sg)-1)]
    return sum(d) / len(d)

print("=" * 70)
print("CAP3: BIST off (噪声基线)")
c3 = load("p2_diag2_noise.csv")
for k in ("ch1_adc_i", "ch1_adc_q", "o_adc_i", "o_adc_q"):
    stats(k, c3[k])
print(f"  ch1_i 符号翻转 {sign_changes(c3['ch1_adc_i'])}/1023, 平滑度 {smoothness(c3['ch1_adc_i']):.1f} LSB/样本")

print("=" * 70)
print("CAP2: BIST tone (单音)")
c2 = load("p2_diag2_tone.csv")
for k in ("ch1_adc_i", "ch1_adc_q", "o_adc_i", "o_adc_q"):
    stats(k, c2[k])
print(f"  ch1_i 符号翻转 {sign_changes(c2['ch1_adc_i'])}/1023, 平滑度 {smoothness(c2['ch1_adc_i']):.1f} LSB/样本")

print("=" * 70)
print("CAP1: BIST PRBS")
c1 = load("p2_diag2_prbs.csv")
for k in ("ch1_adc_i", "ch1_adc_q", "o_adc_i", "o_adc_q"):
    stats(k, c1[k])
print(f"  ch1_i 符号翻转 {sign_changes(c1['ch1_adc_i'])}/1023, 平滑度 {smoothness(c1['ch1_adc_i']):.1f} LSB/样本")

print("=" * 70)
print("PRBS 位映射搜索: 检验 LFSR-16 线性关系")

def rev12(x):
    return int(f"{x:012b}"[::-1], 2)

def pn_next(w):
    """ADI pn0fn: 下一状态 = 滑1位 + 校验位"""
    par = bin((w >> 4) & 0xFFF).count('1') & 1
    par ^= bin((w >> 1) & 0x3).count('1') & 1
    return ((w << 1) & 0xFFFF) | par

def test_consecutive(words):
    """直接检验: words[n+1] == pn_next(words[n]) ?"""
    ok = sum(1 for n in range(len(words)-1) if words[n+1] == pn_next(words[n]))
    return ok, len(words) - 1

def test_parity_stream(bits):
    """滑窗检验: bit[j+16] == par(window[j..j+15])"""
    ok = 0; tot = 0
    for j in range(len(bits) - 16):
        w = 0
        for k in range(16):
            w = (w << 1) | bits[j + k]
        par = bin((w >> 4) & 0xFFF).count('1') & 1
        par ^= bin((w >> 1) & 0x3).count('1') & 1
        tot += 1
        if bits[j + 16] == par:
            ok += 1
    return ok, tot

# ---- 假设 1: 我 RTL 的拼字方式 {I, revQ[3:0]}, 逐样本 16bit 字直接推进 ----
for tag, di, dq in (("ch1", c1['ch1_adc_i'], c1['ch1_adc_q']),
                    ("ch2", c1['o_adc_i'], c1['o_adc_q'])):
    words = [((di[n] & 0xFFF) << 4) | (rev12(dq[n]) & 0xF) for n in range(len(di))]
    ok, tot = test_consecutive(words)
    print(f"  假设1 {tag}: {{I,revQ[3:0]}} 逐样本推进 -> {ok}/{tot} ({100*ok/max(tot,1):.1f}%)")

# ---- 假设 2: 串行比特流滑窗检验 (I 通道 12bit 连续序列) ----
for tag, di in (("ch1_i", c1['ch1_adc_i']), ("ch2_i", c1['o_adc_i'])):
    for msb in (True, False):
        bits = []
        for x in di:
            b = f"{x:012b}"
            if not msb:
                b = b[::-1]
            bits += [int(c) for c in b]
        ok, tot = test_parity_stream(bits)
        print(f"  假设2 {tag} {'MSB' if msb else 'LSB'}-first 串行滑窗 -> {ok}/{tot} ({100*ok/max(tot,1):.1f}%)")

# ---- 假设 3: I/Q 交织串行流 (I1,Q1,I2,Q2 每样本 12bit 顺序拼接) ----
order = [('I1','MSB'), ('I1','LSB')]
i1, q1, i2, q2 = c1['ch1_adc_i'], c1['ch1_adc_q'], c1['o_adc_i'], c1['o_adc_q']
for msb in (True, False):
    bits = []
    for n in range(len(i1)):
        for x in (i1[n], q1[n], i2[n], q2[n]):
            b = f"{x & 0xFFF:012b}"
            if not msb:
                b = b[::-1]
            bits += [int(c) for c in b]
    ok, tot = test_parity_stream(bits)
    print(f"  假设3 I1Q1I2Q2 交织 {'MSB' if msb else 'LSB'}-first 滑窗 -> {ok}/{tot} ({100*ok/max(tot,1):.1f}%)")

# ---- 假设 4: 每样本仅取 I 的 12bit, 但窗口逐样本推进 (ADI 12bit 说法) ----
# (已在假设2覆盖滑窗; 这里测: 相邻样本 I 字之间是否差恒定 12 步 LFSR)
def pn_adv(w, k):
    for _ in range(k):
        w = pn_next(w)
    return w
for tag, di in (("ch1_i", c1['ch1_adc_i']), ("ch2_i", c1['o_adc_i'])):
    for k in (12, 16, 24, 48):
        ok = sum(1 for n in range(len(di)-1)
                 if ((di[n+1] & 0xFFF) << 4) == (pn_adv(((di[n] & 0xFFF) << 4), k) & 0xFFF0))
        print(f"  假设4 {tag} 样本间推进 {k} 步 -> {ok}/{len(di)-1}")

# ---- 附: I/Q 交叉关系检验 (iqm 观测值恒 1 的印证) ----
for tag, di, dq in (("ch1", c1['ch1_adc_i'], c1['ch1_adc_q']),
                    ("ch2", c1['o_adc_i'], c1['o_adc_q'])):
    ok = sum(1 for n in range(len(di)) if (di[n] & 0xFF) == ((rev12(dq[n]) >> 4) & 0xFF))
    print(f"  I/Q 交叉 I[7:0]==revQ[11:4] {tag}: {ok}/{len(di)}")
