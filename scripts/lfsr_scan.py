#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#==============================================================================
# lfsr_scan.py —— 在正确重建的串行流上做全阶数 LFSR 扫描
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================
import csv

rows = list(csv.reader(open(r'F:/CodeWorkAI/Xilinx/F_STD_TX_1053A02_01_V1.07_delay_tune/reports/p2_diag2_prbs.csv')))
hdr = rows[0]
idx = {h.split('/')[-1].replace('[11:0]', ''): i for i, h in enumerate(hdr)}
I = [int(r[idx['ch1_adc_i']], 16) for r in rows[2:]]
N = len(I)

# 串行流: I[0] 12bit (MSB=最旧) + 每样本新增 1 bit (LSB=最新)
bits = [int(c) for c in f'{I[0]:012b}']
for n in range(1, N):
    bits.append(I[n] & 1)
L = len(bits)

def solve_and_verify(stream, deg):
    """GF(2) 求解 b[k+deg] = XOR t[j]*b[k+j], 全流验证"""
    Ls = len(stream)
    eqs = []; rhs = []
    for k in range(Ls - deg):
        eqs.append(stream[k:k + deg]); rhs.append(stream[k + deg])
    m = eqs[:2 * deg + 8]; v = rhs[:2 * deg + 8]
    rowsN = len(m); piv = []; r = 0
    for c in range(deg):
        p = None
        for i in range(r, rowsN):
            if m[i][c]: p = i; break
        if p is None: continue
        m[r], m[p] = m[p], m[r]; v[r], v[p] = v[p], v[r]
        for i in range(rowsN):
            if i != r and m[i][c]:
                m[i] = [a ^ b for a, b in zip(m[i], m[r])]; v[i] ^= v[r]
        piv.append(c); r += 1
    if r < deg: return None
    t = [0] * deg
    for i, c in enumerate(piv): t[c] = v[i]
    okv = sum(1 for k in range(Ls - deg)
              if sum(tt & stream[k + j] for j, tt in enumerate(t)) % 2 == stream[k + deg])
    return t, okv, Ls - deg

print(f'串行流: {L} bits')
print('=== 正向流阶数扫描 ===')
for deg in list(range(2, 33)):
    res = solve_and_verify(bits, deg)
    if res:
        t, okv, tot = res
        taps = [j for j, tt in enumerate(t) if tt]
        if okv == tot:
            print(f'  阶 {deg}: 完美! 抽头 b[k+deg] = XOR of b[k+{taps}]  ({okv}/{tot})')
        elif okv > tot * 0.85:
            print(f'  阶 {deg}: {okv}/{tot} ({100*okv/tot:.1f}%)  抽头 {taps}')

print('=== 反向流阶数扫描 ===')
rbits = bits[::-1]
for deg in list(range(2, 33)):
    res = solve_and_verify(rbits, deg)
    if res:
        t, okv, tot = res
        taps = [j for j, tt in enumerate(t) if tt]
        if okv == tot:
            print(f'  阶 {deg}: 完美! 抽头 {taps}  ({okv}/{tot})')
        elif okv > tot * 0.85:
            print(f'  阶 {deg}: {okv}/{tot} ({100*okv/tot:.1f}%)  抽头 {taps}')

# 补充: 双位流 (每样本 2 bit, 从 I 低 2 位)? 或流中混入 Q 的新位?
# 先看正反向有没有完美解, 没有再做
