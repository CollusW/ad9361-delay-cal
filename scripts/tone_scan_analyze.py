#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
tone_scan_analyze.py - AD9361 单音 delay 全矩阵扫描离线分析 (零第三方依赖)

输入: tone_scan.tcl 产生的扫描目录 (256 个 c{CLK}_d{DATA}.csv ILA 原始数据)
处理: 12bit 有符号 IQ 解析 -> 纯 Python FFT -> 单音 SNR/频点 -> 通过判据
输出: 16x16 通过/失败矩阵 (控制台 + CSV)、SNR 热图、PRBS 矩阵对比、
      关键点频谱 SVG、余量评估与推荐 0x006、HTML 报告

判据 (per point):
  PASS = 数据活性 OK (RMS>5 LSB 且 >=8 个不同取值)
      AND SNR >= 30 dB (可调 --snr-min)
      AND 峰值频点在预期单音频点 +-2 bin 内

用法:
  python scripts/tone_scan_analyze.py                # 自动找最新 reports/tone_scan_*/
  python scripts/tone_scan_analyze.py --dir <dir>    # 指定目录
  python scripts/tone_scan_analyze.py --snr-min 35   # 调整判据

@author Collus Wang, WorkBuddy-GLM-5.3   @date 2026-11-04
"""

import argparse
import csv
import glob
import math
import os
import sys
import time

N_ILA = 1024          # ILA 深度
FS_DEFAULT = 50.0e6   # Rx 采样率
TONE_DEFAULT = 3.125e6  # BIST 单音 Fs/16
SNR_MIN_DEFAULT = 30.0
RMS_MIN = 5.0         # 活性门限 (LSB)
DIST_MIN = 8          # 活性门限 (不同取值数)
BIN_TOL = 2           # 频点容差 (bin)


# ----------------------------------------------------------------------------
# FFT (迭代 radix-2, 纯 Python)
# ----------------------------------------------------------------------------
def fft_pow2(re, im):
    """原位迭代 Cooley-Tukey, len 必须为 2 的幂"""
    n = len(re)
    levels = n.bit_length() - 1
    # 位反转置换
    for i in range(n):
        j = int(format(i, "0%db" % levels)[::-1], 2)
        if j > i:
            re[i], re[j] = re[j], re[i]
            im[i], im[j] = im[j], im[i]
    # 蝶形
    size = 2
    while size <= n:
        half = size // 2
        step = n // size
        for i in range(0, n, size):
            k = 0
            for j in range(i, i + half):
                wr = math.cos(-2.0 * math.pi * k / n)
                wi = math.sin(-2.0 * math.pi * k / n)
                tr = re[j + half] * wr - im[j + half] * wi
                ti = re[j + half] * wi + im[j + half] * wr
                re[j + half] = re[j] - tr
                im[j + half] = im[j] - ti
                re[j] += tr
                im[j] += ti
                k += step
        size *= 2


# ----------------------------------------------------------------------------
# ILA CSV 解析
# ----------------------------------------------------------------------------
def parse_ila_csv(path, col_key="ch1_adc_i"):
    """返回该列的整数列表 (12bit 有符号); 找不到列返回 None"""
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            rows = list(csv.reader(f))
    except OSError:
        return None
    if len(rows) < 3:
        return None
    header = rows[0]
    idx = -1
    for i, name in enumerate(header):
        if col_key in name:
            idx = i
            break
    if idx < 0:
        return None
    out = []
    for r in rows[2:]:  # 跳过 radix 行
        if len(r) <= idx:
            continue
        v = r[idx].strip()
        if v == "":
            continue
        try:
            x = int(v, 16)
        except ValueError:
            try:
                x = int(v)
            except ValueError:
                continue
        if x >= 2048:
            x -= 4096
        out.append(x)
    return out


# ----------------------------------------------------------------------------
# 单点分析
# ----------------------------------------------------------------------------
def analyze_point(i_data, q_data, fs, tone_freq, snr_min):
    """返回指标 dict; i/q 为有符号采样列表"""
    n = min(len(i_data), len(q_data))
    if n < N_ILA // 2:
        return {"ok": False, "reason": "no-data"}
    i_data, q_data = i_data[:N_ILA], q_data[:N_ILA]

    # --- 活性 ---
    distinct = len(set(i_data))
    mean_i = sum(i_data) / N_ILA
    rms_i = math.sqrt(sum((v - mean_i) ** 2 for v in i_data) / N_ILA)
    mean_q = sum(q_data) / N_ILA
    rms_q = math.sqrt(sum((v - mean_q) ** 2 for v in q_data) / N_ILA)
    alive = (rms_i > RMS_MIN or rms_q > RMS_MIN) and distinct >= DIST_MIN

    # --- FFT (去直流) ---
    re = [v - mean_i for v in i_data]
    im = [v - mean_q for v in q_data]
    fft_pow2(re, im)
    p = [re[k] * re[k] + im[k] * im[k] for k in range(N_ILA)]

    # --- 峰值与 SNR ---
    half = N_ILA // 2
    peak_bin, peak_p = 0, -1.0
    for k in range(1, half):  # 正频率段找主峰
        if p[k] > peak_p:
            peak_p, peak_bin = p[k], k
    total_ac = sum(p[1:])                     # 去直流总功率
    noise = total_ac - peak_p                  # 其余全部算噪声+失真
    snr_db = 10.0 * math.log10(peak_p / noise) if noise > 0 and peak_p > 0 else float("-inf")
    image_ratio = (p[N_ILA - peak_bin] / peak_p) if peak_p > 0 else float("inf")
    tone_bin_exp = int(round(tone_freq / (fs / N_ILA)))
    bin_ok = abs(peak_bin - tone_bin_exp) <= BIN_TOL
    peak_freq_mhz = peak_bin * (fs / N_ILA) / 1e6

    passed = alive and bin_ok and snr_db >= snr_min
    return {
        "ok": True, "pass": passed, "alive": alive, "bin_ok": bin_ok,
        "rms_i": rms_i, "rms_q": rms_q, "distinct": distinct,
        "peak_bin": peak_bin, "peak_freq_mhz": peak_freq_mhz,
        "snr_db": snr_db, "image_ratio": image_ratio,
        "spec_db": [10.0 * math.log10(p[k] / peak_p) if p[k] > 0 else -120.0
                    for k in range(1, half)],  # 归一化谱 (dB)
        "i0": i_data[:32], "q0": q_data[:32],
    }


# ----------------------------------------------------------------------------
# 矩阵余量: 多源 BFS (同 scan_rx.tcl 算法)
# ----------------------------------------------------------------------------
def margin_matrix(passm):
    INF = 999
    dist = {}
    for c in range(16):
        for d in range(16):
            dist[(c, d)] = 0 if not passm.get((c, d)) else INF
    queue = [k for k, v in dist.items() if v == 0]
    while queue:
        nq = []
        for (c, d) in queue:
            for (dc, dd) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nc, nd = c + dc, d + dd
                if 0 <= nc <= 15 and 0 <= nd <= 15 and dist[(nc, nd)] > dist[(c, d)] + 1:
                    dist[(nc, nd)] = dist[(c, d)] + 1
                    nq.append((nc, nd))
        queue = nq
    marg = {}
    for c in range(16):
        for d in range(16):
            if passm.get((c, d)):
                marg[(c, d)] = min(dist[(c, d)], c, 15 - c, d, 15 - d)
    return marg


# ----------------------------------------------------------------------------
# PRBS 对比矩阵 (可选)
# ----------------------------------------------------------------------------
def load_prbs_csv(path):
    m = {}
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for row in csv.DictReader(f):
                try:
                    m[(int(row["clk_dly"]), int(row["dat_dly"]))] = int(row["pass"])
                except (KeyError, ValueError):
                    return None
    except OSError:
        return None
    return m if len(m) == 256 else None


# ----------------------------------------------------------------------------
# HTML/SVG 生成
# ----------------------------------------------------------------------------
def svg_spectrum(spec_db, title, sub, fs):
    half = len(spec_db)                       # 511 bins (1..511)
    W, H, L, B, T, R = 760, 300, 55, 36, 16, 12
    pw, ph = W - L - R, H - T - B
    ymin, ymax = -100.0, 2.0
    n = len(spec_db)
    pts = []
    for i, db in enumerate(spec_db):
        x = L + pw * (i + 1) / (n + 1)
        y = T + ph * (ymax - max(db, ymin)) / (ymax - ymin)
        pts.append("%.1f,%.1f" % (x, y))
    grid_db = [-100, -80, -60, -40, -20, 0]
    rows = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" '
            'style="background:#fff;border:1px solid #ddd;font-family:Consolas,monospace">' % (W, H)]
    rows.append('<text x="%d" y="%d" font-size="14" font-weight="bold" fill="#222">%s</text>'
                % (L, T + 4, title))
    rows.append('<text x="%d" y="%d" font-size="11" fill="#666">%s</text>'
                % (L, T + 20, sub))
    for gdb in grid_db:
        y = T + ph * (ymax - gdb) / (ymax - ymin)
        rows.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#e0e0e0"/>'
                    % (L, y, W - R, y))
        rows.append('<text x="%d" y="%.1f" font-size="10" fill="#888" text-anchor="end">%d</text>'
                    % (L - 6, y + 3, gdb))
    for fmhz in (0, 5, 10, 15, 20, 25):
        # 按整数 bin 计算刻度位置, 避免浮点歧义
        bin_no = int(round(fmhz * 1e6 / (fs / N_ILA)))
        x = L + pw * bin_no / (n + 1)
        rows.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" stroke="#e0e0e0"/>'
                    % (x, T + 24, x, H - B))
        rows.append('<text x="%.1f" y="%d" font-size="10" fill="#888" text-anchor="middle">%dM</text>'
                    % (x, H - B + 14, fmhz))
    rows.append('<polyline points="%s" fill="none" stroke="#1565c0" stroke-width="1.2"/>'
                % " ".join(pts))
    rows.append('<text x="%d" y="%d" font-size="11" fill="#555" text-anchor="middle" '
                'transform="rotate(-90 %d %d)">dB (归一化)</text>'
                % (14, T + ph / 2, 14, T + ph / 2))
    rows.append('<text x="%d" y="%d" font-size="11" fill="#555" text-anchor="middle">频率 (MHz)</text>'
                % (L + pw / 2, H - 6))
    rows.append("</svg>")
    return "\n".join(rows)


def html_matrix(cells, cellfmt):
    """cells: 16x16 的值矩阵; cellfmt(v,c,d)->(text, bgcolor, fgcolor)"""
    h = ['<table class="mtx" style="border-collapse:collapse">']
    h.append("<tr><td></td>" + "".join(
        '<td style="font-size:11px;color:#666">%X</td>' % d for d in range(16)) + "</tr>")
    for c in range(16):
        h.append('<tr><td style="font-size:11px;color:#666">CLK %X</td>' % c)
        for d in range(16):
            txt, bg, fg = cellfmt(cells[c][d], c, d)
            h.append('<td style="background:%s;color:%s;font-size:12px;padding:5px 8px;'
                     'text-align:center;border:1px solid #fff">%s</td>' % (bg, fg, txt))
        h.append("</tr>")
    h.append("</table>")
    return "\n".join(h)


def snr_color(snr):
    if snr is None:
        return "#9e9e9e"
    if snr >= 40:
        return "#1b5e20"
    if snr >= 35:
        return "#2e7d32"
    if snr >= 30:
        return "#66bb6a"
    if snr >= 20:
        return "#ffb74d"
    if snr >= 10:
        return "#f57c00"
    return "#c62828"


# ----------------------------------------------------------------------------
# 主流程
# ----------------------------------------------------------------------------
def find_latest(pattern, base):
    cands = sorted(glob.glob(os.path.join(base, pattern)), key=os.path.getmtime)
    return cands[-1] if cands else None


def main():
    ap = argparse.ArgumentParser(description="AD9361 tone scan analyzer")
    ap.add_argument("--dir", help="扫描目录 (默认自动找最新 reports/tone_scan_*)")
    ap.add_argument("--fs", type=float, default=FS_DEFAULT)
    ap.add_argument("--tone-freq", type=float, default=TONE_DEFAULT)
    ap.add_argument("--snr-min", type=float, default=SNR_MIN_DEFAULT)
    ap.add_argument("--no-prbs", action="store_true", help="跳过 PRBS 矩阵对比")
    args = ap.parse_args()

    proj = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    rep = os.path.join(proj, "reports")
    scan_dir = args.dir
    if not scan_dir:
        scan_dir = find_latest("tone_scan_*", rep)
        if not scan_dir:
            print("ERROR: no scan dir found under %s" % rep)
            return 1
    scan_dir = os.path.abspath(scan_dir)
    if not os.path.isdir(scan_dir):
        print("ERROR: not a dir: %s" % scan_dir)
        return 1

    # meta 覆盖默认参数
    meta = {}
    mf = os.path.join(scan_dir, "scan_meta.txt")
    if os.path.isfile(mf):
        for line in open(mf, "r", encoding="utf-8", errors="replace"):
            kv = line.strip().split(None, 1)
            if len(kv) == 2:
                meta[kv[0]] = kv[1].strip()
    fs = float(meta.get("fs_hz", args.fs))
    tone = float(meta.get("tone_freq_hz", args.tone_freq))
    tone_bin_exp = int(round(tone / (fs / N_ILA)))

    print("=" * 64)
    print(" tone_scan_analyze: %s" % scan_dir)
    print(" fs=%.0f MHz tone=%.3f MHz (bin %d) snr_min=%.0f dB"
          % (fs / 1e6, tone / 1e6, tone_bin_exp, args.snr_min))
    print("=" * 64)

    # --- 逐点分析 ---
    pts = {}
    t0 = time.time()
    for c in range(16):
        for d in range(16):
            f = os.path.join(scan_dir, "c%X_d%X.csv" % (c, d))
            if not os.path.isfile(f):
                pts[(c, d)] = {"ok": False, "reason": "no-file"}
                continue
            iv = parse_ila_csv(f, "ch1_adc_i")
            qv = parse_ila_csv(f, "ch1_adc_q")
            if not iv or not qv:
                pts[(c, d)] = {"ok": False, "reason": "no-data"}
                continue
            pts[(c, d)] = analyze_point(iv, qv, fs, tone, args.snr_min)
    print("parsed 256 points in %.1f s" % (time.time() - t0))

    ok_pts = {k: v for k, v in pts.items() if v.get("ok")}
    if not ok_pts:
        print("ERROR: no valid data points; abort")
        return 1
    passm = {k: v.get("pass", False) for k, v in ok_pts.items()}
    n_pass = sum(1 for v in passm.values() if v)
    n_ok = len(ok_pts)

    # --- 控制台矩阵 ---
    print("")
    print("=========== Tone Delay Matrix (o=PASS .=FAIL x=no-data) ==========")
    print("          DATA delay (0x006[3:0])")
    print("        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f")
    for c in range(16):
        line = "CLK %X : " % c
        for d in range(16):
            v = pts.get((c, d))
            if v is None or not v.get("ok"):
                line += " x "
            elif v["pass"]:
                line += " o "
            else:
                line += " . "
        print(line)
    print("=" * 66)
    print(" PASS %d / valid %d / total 256" % (n_pass, n_ok))

    # --- 指标 CSV ---
    out_csv = os.path.join(scan_dir, "tone_matrix.csv")
    with open(out_csv, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["clk_dly", "dat_dly", "reg_0x006", "rms_i", "rms_q",
                    "distinct", "peak_bin", "peak_freq_mhz", "snr_db",
                    "image_ratio", "pass"])
        for c in range(16):
            for d in range(16):
                v = pts.get((c, d), {})
                if v.get("ok"):
                    w.writerow([c, d, "0x%02X" % ((c << 4) | d),
                                "%.1f" % v["rms_i"], "%.1f" % v["rms_q"],
                                v["distinct"], v["peak_bin"],
                                "%.3f" % v["peak_freq_mhz"], "%.1f" % v["snr_db"],
                                "%.3f" % v["image_ratio"], 1 if v["pass"] else 0])
                else:
                    w.writerow([c, d, "0x%02X" % ((c << 4) | d)] + [""] * 8 + [-1])
    print("metrics CSV : %s" % out_csv)

    # --- 余量与推荐 ---
    marg = margin_matrix(passm)
    cand = sorted(((m, c, d) for (c, d), m in marg.items()),
                  key=lambda t: (-t[0], t[1], t[2]))
    best = cand[0] if cand else None
    if best:
        bm, bc, bd = best
        best_reg = (bc << 4) | bd
        print("recommended 0x006 = 0x%02X (CLK=%X DATA=%X) margin=%d LSB (~%.1f ns)"
              % (best_reg, bc, bd, bm, bm * 0.3))
    else:
        print("WARNING: no pass point")

    # --- PRBS 对比 ---
    prbs_m = None
    prbs_file = None
    if not args.no_prbs:
        prbs_file = find_latest("scan_rx_*.csv", rep)
        if prbs_file:
            prbs_m = load_prbs_csv(prbs_file)
    agree = dis = 0
    if prbs_m:
        for k in passm:
            if passm[k] == bool(prbs_m.get(k)):
                agree += 1
            else:
                dis += 1

    # --- 关键点频谱 ---
    key_specs = []

    def add_spec(c, d, tag):
        v = pts.get((c, d))
        if v and v.get("ok"):
            key_specs.append((c, d, tag, v))

    add_spec(0x94 >> 4, 0x94 & 0xF, "0x94 PRBS推荐点")
    add_spec(0x40 >> 4, 0x40 & 0xF, "0x40 COE原值")
    add_spec(0x73 >> 4, 0x73 & 0xF, "0x73 已知坏点")
    if best:
        add_spec(bc, bd, "0x%02X 本次推荐" % best_reg)
    worst = sorted((v for v in ok_pts.values() if v["pass"]),
                   key=lambda v: v["snr_db"])[:1]
    for c, d in [k for k, v in ok_pts.items() if v in worst]:
        add_spec(c, d, "最差通过点")
    seen = set()
    uniq_specs = []
    for c, d, tag, v in key_specs:
        if (c, d) in seen:
            continue
        seen.add((c, d))
        uniq_specs.append((c, d, tag, v))

    # --- HTML 报告 ---
    m = []
    m.append("<!DOCTYPE html><html><head><meta charset='utf-8'>")
    m.append("<title>AD9361 单音 Delay 全矩阵测试报告</title>")
    m.append("<style>body{font-family:'Microsoft YaHei',sans-serif;background:#fafafa;"
             "color:#222;margin:24px;max-width:1000px}"
             "h1{font-size:22px}h2{font-size:17px;border-left:4px solid #1565c0;"
             "padding-left:8px;margin-top:32px}.meta{background:#fff;border:1px solid #ddd;"
             "padding:12px;font-size:13px;line-height:1.7}"
             ".verdict{background:#e8f5e9;border:1px solid #a5d6a7;padding:12px;"
             "font-size:15px}.warn{background:#fff3e0;border:1px solid #ffcc80;padding:12px}"
             ".mtx{margin:8px 0}svg{margin:12px 0}</style></head><body>")
    m.append("<h1>AD9361 单音 Delay 全矩阵测试报告</h1>")
    m.append("<div class='meta'><b>扫描目录</b>: %s<br>" % scan_dir)
    if meta:
        for k in ("start_time", "end_time", "board_tag", "bit", "settle_ms", "bist_reg"):
            if k in meta:
                m.append("<b>%s</b>: %s<br>" % (k, meta[k]))
    m.append("<b>分析时间</b>: %s<br>" % time.strftime("%Y-%m-%d %H:%M:%S"))
    m.append("<b>参数</b>: Fs=%.0f MHz, 单音=%.3f MHz (bin %d), 判据 SNR&gt;=%.0f dB + 频点±%d bin + 活性<br>"
             % (fs / 1e6, tone / 1e6, tone_bin_exp, args.snr_min, BIN_TOL))
    m.append("<b>数据来源</b>: ILA 1024 点真实采集 (ch1_adc_i/q, 12bit)</div>")

    if best:
        m.append("<div class='verdict'><b>结论</b>: PASS %d/%d 点。推荐 <b>0x006 = 0x%02X</b> "
                 "(CLK=%X, DATA=%X), 余量 %d LSB (~%.1f ns)</div>"
                 % (n_pass, n_ok, best_reg, bc, bd, bm, bm * 0.3))
    else:
        m.append("<div class='warn'><b>警告</b>: 无任何通过点, 请检查链路/判据</div>")

    m.append("<h2>通过/失败矩阵 (o=PASS)</h2>")
    m.append(html_matrix([[pts.get((c, d), {}).get("pass") for d in range(16)]
                          for c in range(16)],
                         lambda v, c, d: ("PASS" if v else ("—" if v is None else "FAIL"),
                                          "#43a047" if v else ("#9e9e9e" if v is None else "#e53935"),
                                          "#fff")))

    m.append("<h2>SNR 热图 (dB)</h2>")
    snrc = [[pts.get((c, d), {}).get("snr_db") if pts.get((c, d), {}).get("ok") else None
             for d in range(16)] for c in range(16)]
    m.append(html_matrix(snrc, lambda v, c, d: ("%.0f" % v if v is not None else "x",
                                                snr_color(v), "#fff")))

    if prbs_m:
        m.append("<h2>与 PRBS 矩阵对比</h2>")
        m.append("<p>PRBS 数据: <code>%s</code>; 一致 %d 点, 不一致 %d 点。"
                 "绿=双通过, 红=双失败, 蓝=仅Tone通过, 橙=仅PRBS通过</p>"
                 % (prbs_file, agree, dis))
        def cmpfmt(v, c, d):
            t, p = passm.get((c, d)), bool(prbs_m.get((c, d)))
            if t and p:
                return ("B", "#43a047", "#fff")
            if not t and not p:
                return ("", "#e53935", "#fff")
            if t:
                return ("T", "#1565c0", "#fff")
            return ("P", "#fb8c00", "#fff")
        m.append(html_matrix([[None] * 16 for _ in range(16)], cmpfmt))

    m.append("<h2>关键点频谱</h2>")
    for c, d, tag, v in uniq_specs:
        reg = (c << 4) | d
        sub = "0x006=0x%02X  SNR=%.1f dB  峰=%.3f MHz  RMS(I)=%.1f  %s" % (
            reg, v["snr_db"], v["peak_freq_mhz"], v["rms_i"],
            "PASS" if v["pass"] else "FAIL")
        m.append(svg_spectrum(v["spec_db"], tag, sub, fs))

    m.append("<h2>说明</h2><ul>"
             "<li>判据: 数据活性 (RMS&gt;%.0f LSB 且 ≥%d 个不同取值) + 峰值频点 ±%d bin + SNR≥%.0f dB。</li>"
             "<li>SNR 定义: 单音频点功率 / 其余全部频点功率(含镜像与杂散), 1024 点相干采样。</li>"
             "<li>数据为 ILA 从硬件真实采集, 非模拟值。</li></ul>" % (RMS_MIN, DIST_MIN, BIN_TOL, args.snr_min))
    m.append("<p style='color:#888;font-size:12px'>tone_scan_analyze.py | Collus Wang, WorkBuddy-GLM-5.3 | %s</p>"
             % time.strftime("%Y-%m-%d"))
    m.append("</body></html>")

    out_html = os.path.join(scan_dir, "report.html")
    with open(out_html, "w", encoding="utf-8") as f:
        f.write("\n".join(m))
    print("HTML report: %s" % out_html)

    # 控制台补充关键点摘要
    print("")
    for c, d, tag, v in uniq_specs:
        print("  %-18s 0x%02X  SNR=%6.1f dB  peak=%.3f MHz  %s"
              % (tag, (c << 4) | d, v["snr_db"], v["peak_freq_mhz"],
                 "PASS" if v["pass"] else "FAIL"))
    if prbs_m:
        print("PRBS agree=%d disagree=%d (%s)" % (agree, dis, os.path.basename(prbs_file)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
