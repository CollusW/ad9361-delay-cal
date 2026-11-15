# -*- coding: utf-8 -*-
"""
把 reports/products/<SN>/scan_{rx,tx}_{T,TR}.csv 转成 gen_scan_matrix.py 用的 JSON。

margin 口径与扫描脚本 scan_rx.tcl / scan_tx.tcl 完全一致：
    m = min(BFS 距离到最近 Fail, c, 15-c, d, 15-d)
其中 BFS 只在 16x16 内部走四邻域；边界封顶项模拟"寄存器档位到头"。

用法:
    python scripts/csv2scanjson.py 225S01077
输出:
    reports/products/<SN>/_scan_all.json

@author Collus Wang, WorkBuddy-均衡
"""
import csv
import json
import os
import sys
from collections import deque

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REP = os.path.join(BASE, 'reports', 'products')

COLS = {
    'clk': ('clk_dly', 'clk_delay', 'clk'),
    'dat': ('dat_dly', 'data_delay', 'data'),
    'err': ('err_cnt', 'err'),
    'sts': ('status',),
}


def pick(row, names):
    for n in names:
        if n in row:
            return row[n]
    raise KeyError('none of %s in %s' % (names, list(row)))


def load(path):
    g = {}
    for row in csv.DictReader(open(path, encoding='utf-8')):
        c = int(pick(row, COLS['clk']))
        d = int(pick(row, COLS['dat']))
        e = int(pick(row, COLS['err']))
        s = int(str(pick(row, COLS['sts'])).strip(), 16)
        ok = 1 if (e == 0 and (s & 0x10) and not (s & 0x40) and not (s & 0x01)) else 0
        g['%d,%d' % (c, d)] = [ok, e, s]
    return g


def margins(g):
    """返回 {(c,d): margin}，只对通过点有意义"""
    fail = {(int(k.split(',')[0]), int(k.split(',')[1]))
            for k, v in g.items() if not v[0]}
    dist = {}
    q = deque()
    for c, d in fail:
        dist[(c, d)] = 0
        q.append((c, d))
    while q:
        c, d = q.popleft()
        for nc, nd in ((c + 1, d), (c - 1, d), (c, d + 1), (c, d - 1)):
            if not (0 <= nc < 16 and 0 <= nd < 16):
                continue
            if dist.get((nc, nd), 99) > dist[(c, d)] + 1:
                dist[(nc, nd)] = dist[(c, d)] + 1
                q.append((nc, nd))
    out = {}
    for k, v in g.items():
        c, d = (int(x) for x in k.split(','))
        if not v[0]:
            out[(c, d)] = -1
            continue
        bfs = dist.get((c, d), 99)
        out[(c, d)] = min(bfs, c, 15 - c, d, 15 - d)
    return out


def main():
    sn = sys.argv[1] if len(sys.argv) > 1 else '225S01077'
    d = os.path.join(REP, sn)
    if not os.path.isdir(d):
        sys.exit('目录不存在: %s' % d)
    data = {}
    for key in ('rx_T', 'rx_TR', 'tx_T', 'tx_TR'):
        kind, chip = key.split('_')
        p = os.path.join(d, 'scan_%s_%s.csv' % (kind, chip))
        if not os.path.exists(p):
            print('  [缺失] %s' % os.path.basename(p))
            data[key] = {'g': {}, 'best': None, 'margin': None,
                         'npass': 0, 'missing': True}
            continue
        g = load(p)
        mg = margins(g)
        pas = [k for k, v in g.items() if v[0]]
        best, bm = None, -99
        for k in pas:
            c, dd = (int(x) for x in k.split(','))
            m = mg[(c, dd)]
            if m > bm:
                bm, best = m, (c << 4) | dd
        npass = len(pas)
        data[key] = {'g': g, 'best': best, 'margin': bm, 'npass': npass,
                     'missing': False}
        print('  %-6s 通过 %3d/256  最优 0x%02X  余量 %d' % (key, npass, best, bm))
    outp = os.path.join(d, '_scan_all.json')
    json.dump(data, open(outp, 'w', encoding='utf-8'), indent=1)
    print('写出 %s' % outp)


if __name__ == '__main__':
    main()
