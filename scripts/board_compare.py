#!/usr/bin/env python3
"""Cross-board scan comparison: board1 (2026-11-03) vs board2 (2026-11-04)."""
import csv, sys

def load_csv(path):
    rows = {}
    with open(path) as f:
        for r in csv.DictReader(f):
            c, d = int(r['clk_dly']), int(r['dat_dly'])
            rows[(c,d)] = {
                'reg': r['reg_0x006'],
                'err': int(r['err_cnt']),
                'sts': r['status'],
                'pass': int(r['pass']),
            }
    return rows

b1 = load_csv(r"F:\CodeWorkAI\Xilinx\F_STD_TX_1053A02_01_V1.07_delay_tune\reports\scan_rx_20261103_174546.csv")
b2 = load_csv(r"F:\CodeWorkAI\Xilinx\F_STD_TX_1053A02_01_V1.07_delay_tune\reports\scan_rx_20261104_162622.csv")

# --- 1. pass/fail diff ---
same_pass = 0
b1_only = []  # pass in b1 but fail in b2
b2_only = []  # pass in b2 but fail in b1
both_fail = 0
both_pass = 0

for c in range(16):
    for d in range(16):
        p1 = b1[(c,d)]['pass']
        p2 = b2[(c,d)]['pass']
        reg = b1[(c,d)]['reg']
        if p1 and p2:
            both_pass += 1; same_pass += 1
        elif not p1 and not p2:
            both_fail += 1
        elif p1 and not p2:
            b1_only.append((c,d,reg))
        else:
            b2_only.append((c,d,reg))

total = 256
print("=" * 68)
print("  CROSS-BOARD COMPARISON: Board1 (11-03) vs Board2 (11-04)")
print("=" * 68)
print(f"\n  Total 16x16 = {total} points")
print(f"  Both PASS : {both_pass}")
print(f"  Both FAIL : {both_fail}")
print(f"  Board1-only PASS (Board2 FAIL): {len(b1_only)} points")
print(f"  Board2-only PASS (Board1 FAIL): {len(b2_only)} points")

# --- diff matrix ---
print("\n--- Diff Matrix (+=B2-only pass, -=B1-only pass, o=both pass, .=both fail) ---")
print("        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f")
for c in range(16):
    line = f"CLK {c:X} : "
    for d in range(16):
        p1 = b1[(c,d)]['pass']
        p2 = b2[(c,d)]['pass']
        if p1 and p2: line += " o "
        elif not p1 and not p2: line += " . "
        elif p1 and not p2: line += " - "
        else: line += " + "
    print(line)

# --- 2. pass-band geometry ---
def band_stats(rows):
    """Analyze the (DATA-CLK) mod 16 distribution for PASS points."""
    diffs = []
    for c in range(16):
        for d in range(16):
            if rows[(c,d)]['pass']:
                diffs.append((d - c) % 16)
    return diffs

d1 = band_stats(b1)
d2 = band_stats(b2)
from collections import Counter
c1 = Counter(d1)
c2 = Counter(d2)

print("\n--- Pass-band (DATA-CLK) mod 16 distribution ---")
print("  diff  Board1  Board2")
for i in range(16):
    print(f"   {i:2d}     {c1.get(i,0):3d}     {c2.get(i,0):3d}")

print(f"\n  Board1 PASS points: {len(d1)}, band width (diff range): {min(d1)}~{max(d1)}")
print(f"  Board2 PASS points: {len(d2)}, band width (diff range): {min(d2)}~{max(d2)}")

# --- 3. specific values: 0x40 and 0x94 ---
print("\n--- Key Parameter Robustness ---")
for reg, c, d in [("0x40", 4, 0), ("0x94", 9, 4)]:
    r1 = b1[(c,d)]
    r2 = b2[(c,d)]
    print(f"\n  0x006 = {reg} (CLK={c}, DATA={d}):")
    print(f"    Board1: pass={r1['pass']}  err={r1['err']}  status={r1['sts']}")
    print(f"    Board2: pass={r2['pass']}  err={r2['err']}  status={r2['sts']}")
    if r1['pass'] and r2['pass']:
        print(f"    --> ROBUST: Both boards PASS (lock + zero error)")
    elif r1['pass'] or r2['pass']:
        print(f"    --> FRAGILE: Pass on one board only")
    else:
        print(f"    --> FAILED: Both boards FAIL")

# --- 4. margin analysis ---
def compute_margins(rows):
    """For each PASS point, margin = min Chebyshev distance to any FAIL point,
    also capped by boundary distance (can't wrap around the 16x16 torus edge)."""
    margins = {}
    fail_set = set()
    pass_set = set()
    for c in range(16):
        for d in range(16):
            if rows[(c,d)]['pass']:
                pass_set.add((c,d))
            else:
                fail_set.add((c,d))
    for (c,d) in pass_set:
        best = 999
        for (c2,d2) in fail_set:
            # Chebyshev distance on torus (cylindrical in both dims)
            dc = min(abs(c-c2), 16-abs(c-c2))
            dd = min(abs(d-d2), 16-abs(d-d2))
            best = min(best, max(dc, dd))
        margins[(c,d)] = best
    for (c,d) in fail_set:
        margins[(c,d)] = 0
    return margins

m1 = compute_margins(b1)
m2 = compute_margins(b2)

print("\n--- Margin Comparison for Top Candidates ---")
candidates = [(9,4,"0x94"), (0xA,5,"0xA5"), (0xB,6,"0xB6"),
              (4,0,"0x40"), (7,3,"0x73"), (8,3,"0x83"), (8,4,"0x84")]
print(f"  {'reg':>5s}  {'B1_margin':>9s}  {'B2_margin':>9s}  {'delta':>5s}  {'B1_pass':>7s}  {'B2_pass':>7s}")
for c,d,reg in candidates:
    p1 = b1[(c,d)]['pass']
    p2 = b2[(c,d)]['pass']
    mg1 = m1[(c,d)] if p1 else 0
    mg2 = m2[(c,d)] if p2 else 0
    delta = mg2 - mg1
    print(f"  {reg:>5s}  {mg1:>9d}  {mg2:>9d}  {delta:>+5d}  {'PASS' if p1 else 'FAIL':>7s}  {'PASS' if p2 else 'FAIL':>7s}")

# --- 5. edge-stability points (pass but margin=1 on either board) ---
print("\n--- Edge Points (margin=1 on either board) ---")
edge = []
for c in range(16):
    for d in range(16):
        if b1[(c,d)]['pass'] or b2[(c,d)]['pass']:
            mg1 = m1[(c,d)] if b1[(c,d)]['pass'] else 0
            mg2 = m2[(c,d)] if b2[(c,d)]['pass'] else 0
            if mg1 == 1 or mg2 == 1:
                edge.append((c, d, f"0x{(c<<4)|d:02X}", mg1, mg2))
if edge:
    print(f"  {'reg':>5s}  {'B1_mg':>5s}  {'B2_mg':>5s}")
    for c,d,reg,mg1,mg2 in edge:
        print(f"  {reg:>5s}  {mg1:>5d}  {mg2:>5d}")
else:
    print("  (none)")

# --- 6. summary ---
print("\n" + "=" * 68)
print("  SUMMARY")
print("=" * 68)
b1_pass_set = set((c,d) for c in range(16) for d in range(16) if b1[(c,d)]['pass'])
b2_pass_set = set((c,d) for c in range(16) for d in range(16) if b2[(c,d)]['pass'])
intersection = b1_pass_set & b2_pass_set
union = b1_pass_set | b2_pass_set
jaccard = len(intersection) / len(union) if union else 0
print(f"  Jaccard similarity (pass sets): {jaccard:.3f}")
print(f"  Board1 unique PASS: {len(b1_pass_set - b2_pass_set)} points")
print(f"  Board2 unique PASS: {len(b2_pass_set - b1_pass_set)} points")
print(f"  Shared PASS: {len(intersection)} points")

r_40_b1 = b1[(4,0)]['pass']
r_40_b2 = b2[(4,0)]['pass']
r_94_b1 = b1[(9,4)]['pass']
r_94_b2 = b2[(9,4)]['pass']
print(f"\n  0x40 robust: {'YES' if r_40_b1 and r_40_b2 else 'NO'} (B1={'PASS' if r_40_b1 else 'FAIL'}, B2={'PASS' if r_40_b2 else 'FAIL'})")
print(f"  0x94 robust: {'YES' if r_94_b1 and r_94_b2 else 'NO'} (B1={'PASS' if r_94_b1 else 'FAIL'}, B2={'PASS' if r_94_b2 else 'FAIL'})")
print(f"  0x94 margin: B1={m1[(9,4)]}, B2={m2[(9,4)]}")
print(f"  0x40 margin: B1={m1[(4,0)]}, B2={m2[(4,0)]}")
