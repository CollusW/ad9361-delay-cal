# -*- coding: utf-8 -*-
"""plot_cal_matrix.py -- draw the four 16x16 AD9361 LVDS delay-calibration
matrices (2 chips x RX/TX) as PASS/FAIL heat maps, and mark the recommended
point on each.

Data source: reports/331B_delay_cal_20261207/scan_{rx,tx}_AD9361_{1,2}_<ts>.csv
    columns: clk_dly,dat_dly,reg_0x00X,err_cnt,status,pass

Output: reports/331B_delay_cal_20261207/cal_matrix_331B.png
    (2x2: rows=RX/TX, cols=AD9361_1/_2)

@author Collus Wang, TRAE-Kimi-K3.1-Pro
@date   2026-12-07
"""
import csv
import os
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import ListedColormap
from matplotlib.patches import Rectangle

# project root = parent of this script's directory
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
REPORTS = os.path.join(ROOT, "reports", "331B_delay_cal_20261207")

# (chip, kind, csv filename, recommended register value)
PANELS = [
    ("AD9361_1", "RX (0x006)", "scan_rx_AD9361_1_20261207_173548.csv", 0x73),
    ("AD9361_2", "RX (0x006)", "scan_rx_AD9361_2_20261207_173955.csv", 0x96),
    ("AD9361_1", "TX (0x007)", "scan_tx_AD9361_1_20261207_174337.csv", 0x49),
    ("AD9361_2", "TX (0x007)", "scan_tx_AD9361_2_20261207_174723.csv", 0x38),
]

HEX = "0123456789abcdef"
CMAP = ListedColormap(["#e8e8e8", "#2ecc71"])  # 0=FAIL grey, 1=PASS green


def load_matrix(path):
    m = [[0] * 16 for _ in range(16)]
    with open(path, newline="") as fh:
        for row in csv.DictReader(fh):
            c = int(row["clk_dly"])
            d = int(row["dat_dly"])
            m[c][d] = int(row["pass"])
    return m


def main():
    fig, axes = plt.subplots(2, 2, figsize=(13, 11))
    for idx, (chip, kind, fname, best) in enumerate(PANELS):
        ax = axes[idx // 2][idx % 2]
        m = load_matrix(os.path.join(REPORTS, fname))
        npass = sum(sum(r) for r in m)
        ax.imshow(m, cmap=CMAP, vmin=0, vmax=1, origin="upper")

        bc = (best >> 4) & 0xF  # clk row
        bd = best & 0xF         # data col
        # red box around the recommended cell + star
        ax.add_patch(Rectangle((bd - 0.5, bc - 0.5), 1, 1,
                               fill=False, edgecolor="red", lw=2.4))
        ax.plot(bd, bc, marker="*", color="red", markersize=17,
                markeredgecolor="black", markeredgewidth=0.6, linestyle="None")
        ax.annotate("best=0x%02X" % best, xy=(bd, bc),
                    xytext=(bd + 1.4, bc - 1.0), color="red",
                    fontsize=11, fontweight="bold")

        ax.set_title("%s  %s    best=0x%02X  (CLK=%X DATA=%X)   PASS=%d/256"
                     % (chip, kind, best, bc, bd, npass), fontsize=11)
        ax.set_xticks(range(16))
        ax.set_yticks(range(16))
        ax.set_xticklabels(list(HEX))
        ax.set_yticklabels(list(HEX))
        ax.set_xlabel("DATA delay  (reg low nibble)")
        ax.set_ylabel("CLK / FB_CLK delay  (reg high nibble)")
        ax.set_xticks([x - 0.5 for x in range(1, 16)], minor=True)
        ax.set_yticks([y - 0.5 for y in range(1, 16)], minor=True)
        ax.grid(which="minor", color="white", linewidth=0.4)
        ax.tick_params(which="minor", length=0)

    fig.suptitle("331B AD9361 LVDS delay calibration  (green=PASS, grey=FAIL, red star=recommended)",
                 fontsize=13, fontweight="bold")
    fig.tight_layout(rect=[0, 0, 1, 0.97])
    out = os.path.join(REPORTS, "cal_matrix_331B.png")
    fig.savefig(out, dpi=150)
    print("saved:", out)


if __name__ == "__main__":
    main()
