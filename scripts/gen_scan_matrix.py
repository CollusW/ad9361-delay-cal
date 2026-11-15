# -*- coding: utf-8 -*-
"""
生成 AD9361 LVDS 延迟校准矩阵图（AN-1441 表 2 样式）

方向约定（与 AN-1441 表 2 一致）：
    纵轴（行） = 寄存器 [7:4] = CLK / FB_CLK delay
    横轴（列） = 寄存器 [3:0] = DATA / TX DATA delay

标记约定：
    绿色 = PRBS 通过（P）    红色 = PRBS 失败（F）
    橙框 = 本次扫描推荐值    蓝框 = 交付固件实用值

输入: reports/products/<SN>/_scan_all.json（由 csv2scanjson.py 生成）
输出: 00_Output/figs/ 下 <SN> 的 2x2 总览图 + 4 张单图 PNG

用法: python scripts/gen_scan_matrix.py [SN]

@author Collus Wang, WorkBuddy-GLM-5.2, WorkBuddy-均衡
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REP = os.path.join(BASE, 'reports', 'products')
OUT = os.path.join(BASE, '00_Output', 'figs')
os.makedirs(OUT, exist_ok=True)

FONT_PATH = r'C:\Windows\Fonts\msyh.ttc'
FONT_BD = r'C:\Windows\Fonts\msyhbd.ttc'

CELL = 30
GRID = 16 * CELL
LBL_L = 56
LBL_T = 26
PANEL_W = LBL_L + GRID
PANEL_H = LBL_T + GRID + 34 + 42
HEAD_H = 50

PAD = 44
GAP_X = 56
GAP_Y = 62
TOP = 92

C_P_BG = (214, 238, 224)
C_P_FG = (22, 104, 74)
C_F_BG = (247, 211, 207)
C_F_FG = (166, 44, 36)
C_BEST = (196, 116, 22)
C_COE = (38, 94, 168)
C_GRID = (255, 255, 255)
C_TXT = (38, 38, 36)
C_TXT2 = (110, 110, 104)
C_BG = (255, 255, 255)
C_NA = (232, 232, 230)
C_NA_FG = (120, 120, 116)

SN = sys.argv[1] if len(sys.argv) > 1 else '225S01077'

# 交付固件实用值（由用户确认: 接收 0x04 / 发射 0x08），与 COE 现值可能不同
COE_RX = 0x04
COE_TX = 0x08

# (key, 标题, 交付值)
PANELS = [
    ('rx_T',  'T 片 · RX 延迟扫描（0x006）',  COE_RX),
    ('rx_TR', 'TR 片 · RX 延迟扫描（0x006）', COE_RX),
    ('tx_T',  'T 片 · TX 延迟扫描（0x007）',  COE_TX),
    ('tx_TR', 'TR 片 · TX 延迟扫描（0x007）', COE_TX),
]


def font(size, bold=False):
    return ImageFont.truetype(FONT_BD if bold else FONT_PATH, size)


_DATA = None


def scans():
    global _DATA
    if _DATA is None:
        p = os.path.join(REP, SN, '_scan_all.json')
        if not os.path.exists(p):
            sys.exit('缺 %s，先跑 csv2scanjson.py %s' % (p, SN))
        _DATA = json.load(open(p, encoding='utf-8'))
    return _DATA


def load_pass(key):
    g = {}
    for kk, v in scans()[key]['g'].items():
        c, dd = kk.split(',')
        g[(int(c), int(dd))] = v[0]
    return g


def subtitle(key):
    d = scans()[key]
    if d.get('missing') or not d.get('g'):
        return '本次未取得有效数据（见异常记录）', None, None
    return ('最优 0x%02X · 通过 %d/256 · 余量 %d LSB · 交付固件用 0x%02X'
            % (d['best'], d['npass'], d['margin'], COE_RX if 'rx' in key else COE_TX),
            d['best'], None)


def draw_legend(d, x0, y, best_reg, coe_reg):
    items = [
        ('sw', C_P_BG, C_P_FG, 'Pass'),
        ('sw', C_F_BG, C_F_FG, 'Fail'),
    ]
    if best_reg is not None:
        items.append(('bx', C_BEST, C_BEST, '推荐 0x%02X' % best_reg))
    items.append(('bx', C_COE, C_COE, '交付固件 0x%02X' % coe_reg))
    step = PANEL_W // len(items)
    for i, (kind, fill, stroke, label) in enumerate(items):
        xi = x0 + i * step
        if kind == 'sw':
            d.rectangle([xi, y, xi + 15, y + 15], fill=fill, outline=stroke, width=1)
        else:
            d.rectangle([xi + 1, y + 1, xi + 14, y + 14], fill=C_BG, outline=stroke, width=3)
        d.text((xi + 22, y + 8), label, font=font(13), fill=C_TXT2, anchor='lm')


def draw_panel(d, x0, y0, key, title, coe_reg):
    g = load_pass(key)
    sub, best_reg, _ = subtitle(key)
    d.text((x0, y0 + 16), title, font=font(20, True), fill=C_TXT, anchor='lm')
    d.text((x0, y0 + 40), sub, font=font(14), fill=C_TXT2, anchor='lm')

    gy = y0 + HEAD_H + LBL_T
    gx = x0 + LBL_L

    d.text((gx - 8, gy - 9), 'CLK＼DATA', font=font(11), fill=C_TXT2, anchor='rs')

    blank = not g
    for i in range(16):
        d.text((gx + i * CELL + CELL // 2, gy - 9), '%X' % i,
               font=font(13), fill=C_TXT2, anchor='mm')
        d.text((gx - 10, gy + i * CELL + CELL // 2), '%X' % i,
               font=font(13), fill=C_TXT2, anchor='mm')

    for clk in range(16):
        for dat in range(16):
            cx = gx + dat * CELL
            cy = gy + clk * CELL
            if blank:
                d.rectangle([cx, cy, cx + CELL, cy + CELL],
                            fill=C_NA, outline=C_GRID, width=1)
                continue
            ok = g.get((clk, dat), 0)
            d.rectangle([cx, cy, cx + CELL, cy + CELL],
                        fill=C_P_BG if ok else C_F_BG, outline=C_GRID, width=1)
            d.text((cx + CELL // 2, cy + CELL // 2 + 1), 'P' if ok else 'F',
                   font=font(15, ok), fill=C_P_FG if ok else C_F_FG, anchor='mm')

    if blank:
        d.text((gx + GRID // 2, gy + GRID // 2), '无有效数据',
               font=font(22, True), fill=C_NA_FG, anchor='mm')
    else:
        cclk, cdat = (coe_reg >> 4) & 0xF, coe_reg & 0xF
        cx = gx + cdat * CELL
        cy = gy + cclk * CELL
        d.rectangle([cx + 3, cy + 3, cx + CELL - 3, cy + CELL - 3],
                    outline=C_COE, width=2)

        if best_reg is not None:
            bx = gx + (best_reg & 0xF) * CELL
            by = gy + ((best_reg >> 4) & 0xF) * CELL
            d.rectangle([bx - 2, by - 2, bx + CELL + 2, by + CELL + 2],
                        outline=C_BEST, width=3)

    d.text((gx + GRID // 2, gy + GRID + 20),
           'DATA delay（寄存器 [3:0]）→　　纵轴 = CLK delay [7:4]',
           font=font(13), fill=C_TXT2, anchor='mm')

    draw_legend(d, x0, gy + GRID + 44, best_reg, coe_reg)


def main():
    for key, title, coe in PANELS:
        w = PAD * 2 + PANEL_W
        h = PAD * 2 + HEAD_H + PANEL_H
        img = Image.new('RGB', (w, h), C_BG)
        d = ImageDraw.Draw(img)
        draw_panel(d, PAD, PAD, key, title, coe)
        chip = key.split('_')[1]
        kind = key.split('_')[0].upper()
        name = '图_%s_%s_%s.png' % (SN, kind, chip)
        img.save(os.path.join(OUT, name))
        print('saved', name, img.size)

    w = PAD * 2 + PANEL_W * 2 + GAP_X
    h = TOP + (HEAD_H + PANEL_H) * 2 + GAP_Y + PAD
    img = Image.new('RGB', (w, h), C_BG)
    d = ImageDraw.Draw(img)

    d.text((PAD, 34), 'AD9361 LVDS 延迟校准矩阵 · 产品 ' + SN,
           font=font(27, True), fill=C_TXT, anchor='lm')
    d.text((PAD, 66), 'K7-325T + 2×AD9361（T / TR）· FDD · LVDS · 64 MSPS　｜　'
                      '纵轴 = CLK delay [7:4]，横轴 = DATA delay [3:0]　｜　'
                      '绿 = Pass，红 = Fail',
           font=font(14), fill=C_TXT2, anchor='lm')

    pos = [(PAD, TOP), (PAD + PANEL_W + GAP_X, TOP),
           (PAD, TOP + HEAD_H + PANEL_H + GAP_Y),
           (PAD + PANEL_W + GAP_X, TOP + HEAD_H + PANEL_H + GAP_Y)]
    for (key, title, coe), (px, py) in zip(PANELS, pos):
        draw_panel(d, px, py, key, title, coe)

    nm = '图_%s_延迟校准矩阵_全览.png' % SN
    img.save(os.path.join(OUT, nm))
    print('saved', nm, img.size)


if __name__ == '__main__':
    main()
