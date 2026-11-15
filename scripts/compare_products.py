# -*- coding: utf-8 -*-
"""
对比两个产品（同一设计）的 AD9361 LVDS 延迟扫描结果

用法:
    python scripts/compare_products.py 225S01077 25S01046

数据约定: reports/products/<SN>/scan_{rx,tx}_{T,TR}.csv
输出: 控制台对比表 + reports/products/compare_<A>_vs_<B>.md
      + 00_Output/figs/对比_<A>_vs_<B>.png

@author Collus Wang, WorkBuddy-GLM-5.2
"""
import csv
import os
import sys
from collections import deque

from PIL import Image, ImageDraw, ImageFont

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REP = os.path.join(BASE, 'reports', 'products')
FIG = os.path.join(BASE, '00_Output', 'figs')
os.makedirs(FIG, exist_ok=True)

FONT_PATH = r'C:\Windows\Fonts\msyh.ttc'
FONT_BD = r'C:\Windows\Fonts\msyhbd.ttc'

ITEMS = [('rx', 'T', 'RX · 0x006 · T 片'),
         ('rx', 'TR', 'RX · 0x006 · TR 片'),
         ('tx', 'T', 'TX · 0x007 · T 片'),
         ('tx', 'TR', 'TX · 0x007 · TR 片')]

CELL = 18
GRID = 16 * CELL
LBL = 46

C_P = (214, 238, 224)
C_F = (247, 211, 207)
C_DIFF = (30, 30, 30)
C_TXT = (38, 38, 36)
C_TXT2 = (110, 110, 104)


def font(sz, bold=False):
    return ImageFont.truetype(FONT_BD if bold else FONT_PATH, sz)


def load(sn, kind, chip):
    p = os.path.join(REP, sn, 'scan_%s_%s.csv' % (kind, chip))
    if not os.path.exists(p):
        return None
    rows = list(csv.DictReader(open(p, encoding='utf-8')))
    return {(int(r['clk_dly']), int(r['dat_dly'])): int(r['pass']) for r in rows}


def bfs_margin(g):
    dist, q = {}, deque()
    for p, v in g.items():
        if not v:
            dist[p] = 0
            q.append(p)
    while q:
        p = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (p[0] + dx, p[1] + dy)
            if n in g and n not in dist:
                dist[n] = dist[p] + 1
                q.append(n)
    m = {}
    for p, v in g.items():
        if not v:
            m[p] = 0
        else:
            m[p] = min(dist.get(p, 99), min(p[0], p[1], 15 - p[0], 15 - p[1]))
    return m


REPORT_BEST = {('rx', 'T'): 0x77, ('rx', 'TR'): 0x77,
               ('tx', 'T'): 0x4A, ('tx', 'TR'): 0x4A}


def margin_at(g, reg):
    """报告采用值在该产品矩阵下的余量（与 scan 脚本同口径：BFS 距离被边缘封顶）"""
    m = bfs_margin(g)
    p = ((reg >> 4) & 0xF, reg & 0xF)
    return m.get(p, 0)


def compare(a, b):
    both_pos = both_neg = a_only = b_only = 0
    for clk in range(16):
        for dat in range(16):
            va, vb = a.get((clk, dat), 0), b.get((clk, dat), 0)
            if va and vb:
                both_pos += 1
            elif not va and not vb:
                both_neg += 1
            elif va:
                a_only += 1
            else:
                b_only += 1
    return both_pos, both_neg, a_only, b_only


def draw_grid(d, x0, y0, g, ref=None):
    for clk in range(16):
        for dat in range(16):
            ok = g.get((clk, dat), 0)
            cx, cy = x0 + dat * CELL, y0 + clk * CELL
            d.rectangle([cx, cy, cx + CELL, cy + CELL],
                        fill=C_P if ok else C_F)
            if ref is not None and ref.get((clk, dat), 0) != ok:
                d.rectangle([cx + 5, cy + 5, cx + CELL - 5, cy + CELL - 5],
                            fill=C_DIFF)


def main():
    if len(sys.argv) < 3:
        print('用法: python compare_products.py <SN_A> <SN_B>')
        return 2
    sn_a, sn_b = sys.argv[1], sys.argv[2]

    data = {it: (load(sn_a, it[0], it[1]), load(sn_b, it[0], it[1])) for it in ITEMS}
    missing = [it[2] for it in ITEMS if data[it][0] is None or data[it][1] is None]
    if len(missing) == len(ITEMS):
        print('两份产品均无可用数据')
        return 1
    if missing:
        print('注意: 以下项数据缺失, 不参与对比 -> %s' % ' / '.join(missing))

    lines = ['# 产品延迟扫描对比：%s vs %s' % (sn_a, sn_b), '']
    if missing:
        lines += ['> 数据缺失项（不参与对比）：%s' % ' / '.join(missing), '']
    lines += ['| 项 | %s 通过 | %s 通过 | 完全相同 | 仅 A 通过 | 仅 B 通过 | 判定 |' % (sn_a, sn_b),
              '|---|---|---|---|---|---|---|']
    print('\n%-18s %8s %8s %8s %8s %8s' % ('项', sn_a, sn_b, '同', '仅A', '仅B'))
    for it in ITEMS:
        (ga, gb), label = data[it], it[2]
        if ga is None or gb is None:
            print('%-18s %8s %8s  -- 数据缺失' % (label, 'N/A', 'N/A'))
            lines.append('| %s | N/A | N/A | - | - | - | 数据缺失 |' % label)
            continue
        pa = sum(ga.values())
        pb = sum(gb.values())
        bp, bn, ao, bo = compare(ga, gb)
        verdict = '一致' if (ao + bo) <= 4 else ('轻微差异' if (ao + bo) <= 16 else '显著差异')
        print('%-18s %8d %8d %8d %8d %8d  %s' % (label, pa, pb, bp, ao, bo, verdict))
        lines.append('| %s | %d | %d | %d | %d | %d | %s |'
                     % (label, pa, pb, bp, ao, bo, verdict))

    lines += ['', '## 报告采用值在两产品下的余量', '',
              '| 项 | 采用值 | %s 余量 | %s 余量 |' % (sn_a, sn_b), '|---|---|---|---|']
    for it in ITEMS:
        (ga, gb), label = data[it], it[2]
        if ga is None or gb is None:
            lines.append('| %s | - | - | - |' % label)
            continue
        reg = REPORT_BEST[(it[0], it[1])]
        ma, mb = margin_at(ga, reg), margin_at(gb, reg)
        lines.append('| %s | 0x%02X | %d | %d |' % (label, reg, ma, mb))
        print('%-18s 采用 0x%02X : A margin=%d  B margin=%d' % (label, reg, ma, mb))

    out_md = os.path.join(REP, 'compare_%s_vs_%s.md' % (sn_a, sn_b))
    open(out_md, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    print('\n已保存', out_md)

    w = LBL * 2 + GRID * 2 + 60
    rowh = 34 + GRID + 26
    h = 96 + rowh * 4 + 40
    img = Image.new('RGB', (w, h), (255, 255, 255))
    d = ImageDraw.Draw(img)
    d.text((24, 26), '延迟扫描对比：%s  vs  %s' % (sn_a, sn_b), font=font(22, True), fill=C_TXT, anchor='lm')
    d.text((24, 54), '绿 = Pass，红 = Fail，黑点 = 两产品结果不同的格子', font=font(13), fill=C_TXT2, anchor='lm')
    d.text((24, 76), sn_a, font=font(14, True), fill=C_TXT, anchor='lm')
    d.text((LBL + GRID + 48, 76), sn_b, font=font(14, True), fill=C_TXT, anchor='lm')

    for i, it in enumerate(ITEMS):
        (ga, gb), label = data[it], it[2]
        y0 = 96 + i * rowh
        d.text((24, y0 - 4), label, font=font(13), fill=C_TXT2, anchor='lm')
        if ga is None or gb is None:
            d.text((24, y0 + 12 + GRID // 2), '数据缺失，未扫描', font=font(14), fill=(150, 60, 50), anchor='lm')
            continue
        draw_grid(d, 24, y0 + 12, ga)
        draw_grid(d, LBL + GRID + 48, y0 + 12, gb, ref=ga)

    out_png = os.path.join(FIG, '对比_%s_vs_%s.png' % (sn_a, sn_b))
    img.save(out_png)
    print('已保存', out_png)
    return 0


if __name__ == '__main__':
    sys.exit(main())
