#!/usr/bin/env python3
"""
Four-board cross-device comparison for AD9361 Rx LVDS delay scan.

Boards:
  - 314A(2501009)  : scan_rx_20261103_174546.csv
  - 314A(2602004)  : scan_rx_20261104_162622.csv
  - 314B(2601005)  : scan_rx_314B_2601005.csv
  - 314B(2601007)  : scan_rx_314B_2601007.csv

@author Collus Wang, WorkBuddy-GLM-4.7
"""
import csv, sys, math
from collections import defaultdict

BASE = r"F:\CodeWorkAI\Xilinx\F_STD_TX_1053A02_01_V1.07_delay_tune\reports"

BOARDS = [
    ("314A", "2501009", f"{BASE}/scan_rx_20261103_174546.csv"),
    ("314A", "2602004", f"{BASE}/scan_rx_20261104_162622.csv"),
    ("314B", "2601005", f"{BASE}/scan_rx_314B_2601005.csv"),
    ("314B", "2601007", f"{BASE}/scan_rx_314B_2601007.csv"),
]

def load_csv(path):
    rows = {}
    with open(path, newline='') as f:
        for r in csv.DictReader(f):
            c, d = int(r['clk_dly']), int(r['dat_dly'])
            rows[(c,d)] = {
                'pass': int(r['pass']),
                'err': int(r['err_cnt']),
                'status': int(r['status'], 16),
            }
    return rows

def compute_margin(grid, c, d):
    """Chebyshev distance from (c,d) to nearest FAIL point in 16x16 torus."""
    if not grid[(c,d)]['pass']:
        return 0
    best = 999
    for c2 in range(16):
        for d2 in range(16):
            if grid[(c2,d2)]['pass']:
                continue
            dc = min(abs(c-c2), 16-abs(c-c2))
            dd = min(abs(d-d2), 16-abs(d-d2))
            best = min(best, max(dc, dd))
    return best

def pass_set(grid):
    return {(c,d) for (c,d),v in grid.items() if v['pass']}

def jaccard(s1, s2):
    if not s1 and not s2: return 1.0
    return len(s1 & s2) / len(s1 | s2)

# Load all boards
data = {}
for model, sn, path in BOARDS:
    key = f"{model}({sn})"
    data[key] = load_csv(path)
    print(f"  {key}: {len(pass_set(data[key]))} pass points")

# --- 1. Per-board summary ---
print("\n" + "="*70)
print("  PER-BOARD SUMMARY")
print("="*70)
for key, grid in data.items():
    ps = pass_set(grid)
    margins = {}
    for (c,d) in ps:
        margins[(c,d)] = compute_margin(grid, c, d)
    max_m = max(margins.values()) if margins else 0
    best = [k for k,v in margins.items() if v == max_m]
    n_ge2 = sum(1 for v in margins.values() if v >= 2)
    # check specific values
    p40 = grid[(4,0)]['pass']
    p94 = grid[(9,4)]['pass']
    m40 = margins.get((4,0), 0)
    m94 = margins.get((9,4), 0)
    print(f"\n  {key}:")
    print(f"    Pass points: {len(ps)}, margin>=2: {n_ge2}")
    print(f"    Best margin: {max_m} LSB at: {['0x%02X' % (c*16+d) for c,d in best]}")
    print(f"    0x40 (COE default): {'PASS' if p40 else 'FAIL'}, margin={m40}")
    print(f"    0x94 (prev recomm): {'PASS' if p94 else 'FAIL'}, margin={m94}")

# --- 2. Cross-board Jaccard similarity ---
print("\n" + "="*70)
print("  CROSS-BOARD JACCARD SIMILARITY")
print("="*70)
keys = list(data.keys())
for i in range(len(keys)):
    for j in range(i+1, len(keys)):
        si = pass_set(data[keys[i]])
        sj = pass_set(data[keys[j]])
        jacc = jaccard(si, sj)
        only_i = si - sj
        only_j = sj - si
        print(f"\n  {keys[i]} vs {keys[j]}: Jaccard = {jacc:.4f}")
        if only_i:
            print(f"    Only in {keys[i]}: {sorted(['0x%02X'%(c*16+d) for c,d in only_i])}")
        if only_j:
            print(f"    Only in {keys[j]}: {sorted(['0x%02X'%(c*16+d) for c,d in only_j])}")

# --- 3. 314A vs 314B model-level comparison ---
print("\n" + "="*70)
print("  MODEL-LEVEL COMPARISON: 314A vs 314B")
print("="*70)
a_keys = [k for k in keys if k.startswith("314A")]
b_keys = [k for k in keys if k.startswith("314B")]
a_union = set()
for k in a_keys:
    a_union |= pass_set(data[k])
b_union = set()
for k in b_keys:
    b_union |= pass_set(data[k])
a_inter = set.intersection(*[pass_set(data[k]) for k in a_keys])
b_inter = set.intersection(*[pass_set(data[k]) for k in b_keys])
print(f"  314A common (both A boards pass): {len(a_inter)} points")
print(f"  314B common (both B boards pass): {len(b_inter)} points")
print(f"  314A∪B intersection: {len(a_inter & b_inter)} points")
print(f"  314A-only common: {sorted(['0x%02X'%(c*16+d) for c,d in a_inter - b_inter])}")
print(f"  314B-only common: {sorted(['0x%02X'%(c*16+d) for c,d in b_inter - a_inter])}")

# --- 4. Key parameter robustness ---
print("\n" + "="*70)
print("  KEY PARAMETER ROBUSTNESS ACROSS ALL 4 BOARDS")
print("="*70)
test_params = {
    '0x40': (4, 0),   # COE default
    '0x73': (7, 3),   # 314B recommended
    '0x94': (9, 4),   # 314A recommended
    '0x84': (8, 4),   # alternative
}
for name, (c, d) in sorted(test_params.items()):
    results = []
    for key, grid in data.items():
        p = grid[(c,d)]['pass']
        m = compute_margin(grid, c, d) if p else 0
        results.append((key, p, m))
    all_pass = all(p for _,p,_ in results)
    min_margin = min(m for _,p,m in results if p)
    print(f"\n  {name} (CLK={c:X} DATA={d:X}):")
    for key, p, m in results:
        print(f"    {key}: {'PASS' if p else 'FAIL'}, margin={m}")
    if all_pass:
        print(f"    >> ROBUST across all 4 boards, min margin = {min_margin} LSB")
    else:
        n_pass = sum(1 for _,p,_ in results if p)
        print(f"    >> NOT robust: {n_pass}/4 boards pass")

# --- 5. Universal recommendation ---
print("\n" + "="*70)
print("  UNIVERSAL RECOMMENDATION (pass on all 4 boards)")
print("="*70)
all_pass_set = set.intersection(*[pass_set(data[k]) for k in keys])
if all_pass_set:
    # compute margin in each board and take the minimum
    cand = []
    for (c,d) in all_pass_set:
        min_m = min(compute_margin(data[k], c, d) for k in keys)
        cand.append((min_m, c, d))
    cand.sort(reverse=True)
    print(f"  Points passing on all 4 boards: {len(all_pass_set)}")
    print(f"  Top 15 by min-margin across boards:")
    for m, c, d in cand[:15]:
        reg = (c << 4) | d
        print(f"    0x{reg:02X} (CLK={c:X} DATA={d:X})  min-margin={m} LSB")
else:
    print("  No point passes on all 4 boards simultaneously!")

# --- 6. Visual matrix diff (314A vs 314B pattern) ---
print("\n" + "="*70)
print("  VISUAL: PASS/FAIL MATRIX COMPARISON")
print("="*70)
for key in keys:
    ps = pass_set(data[key])
    print(f"\n  {key}:")
    print("         DATA delay")
    print("       0  1  2  3  4  5  6  7  8  9  A  B  C  D  E  F")
    for c in range(16):
        line = f"  CLK{c:X} : "
        for d in range(16):
            line += " o " if (c,d) in ps else " . "
        print(line)
