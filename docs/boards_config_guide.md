# Board Configuration Guide

## Background

This repository is the merged home of two AD9361 delay-calibration projects
that used to live in separate trees:

- **Board 133** -- K7-325T + 2x AD9361 (chips T / TR), LVDS delay matrix scan
  and the high/low-temperature (HT) verification framework.
- **Board 314** -- Artix-7 100T single AD9361 (F_STD_TX_1053A02), tone-chain
  and single-chip scan scripts.

After the merge, every board-specific difference (probing scheme, register
defaults, firmware names, sampling/tone frequencies, HT sensors) lives in a
board profile under `boards/`:

- `boards/133.cfg`
- `boards/314.cfg`

The format is `KEY = VALUE` with `#` comments (see `boards/README.md` for the
full key reference). Both the cmd entry scripts (`scripts/run_*.bat`) and the
Tcl layer (`scripts/boards_load.tcl`) parse the same files, so a value is
defined exactly once.

## The `BOARD` environment variable

Board selection is a single environment variable:

```bat
set BOARD=133      :: or
set BOARD=314
```

Defaults when `BOARD` is not set:

| Entry | Default | Reason |
|---|---|---|
| `run_*.bat` scan/verify entries (`run_scan_rx`, `run_scan_tx`, `run_selfcheck`, `run_p2`, `run_spi_alive`, `run_tx_handcheck`, `run_read_delay`, `run_final_verify`, `run_all_scan`) | `314` | Backward compatible: the original 314 scripts run unchanged |
| `run_ht_test.bat` (one-key HT entry) | `133` | The HT framework is currently deployed on the 133 board only |
| `make_ht_package.bat` (deliverable packager) | `133` (or pass board as first argument) | Same reason as above |

Every entry script echoes the resolved board, e.g. `[cfg] BOARD=314 BOARD_ID=314`.
`BOARD` is inherited by the Vivado child process automatically (no extra
plumbing needed), and `scripts/ad9361_spi.tcl` picks it up when sourced.

## Usage examples (cmd)

Scan chain -- board 314 (default, explicit here for clarity):

```cmd
set BOARD=314
scripts\run_spi_alive.bat
scripts\run_selfcheck.bat 225S01077
scripts\run_scan_rx.bat T 100 30 report
scripts\run_scan_tx.bat T 0x94 100 30 report
scripts\run_all_scan.bat 225S01077
```

Note: `run_all_scan.bat` takes its TX-freeze RX value (`RXFIX`) default from
`RX_DEFAULT` in `boards/%BOARD%.cfg` (314: `0x94`, 133: `0x77`); pass a second
argument to override after reviewing the RX scan result.

Dual-chip board 133:

```cmd
set BOARD=133
scripts\run_scan_rx.bat T 100 30 apply
scripts\run_scan_tx.bat TR 0x77 100 30 report 0x92 0x96
scripts\run_final_verify.bat
```

High/low-temperature test (board 133, interactive):

```cmd
set BOARD=133          :: optional, 133 is already the HT default
scripts\run_ht_test.bat
```

Building the tester deliverable package:

```cmd
scripts\make_ht_package.bat          :: board 133 (default)
scripts\make_ht_package.bat 314      :: explicit board
```

Output goes to `00_Output\ht_test_package_<BOARD_ID>\` (e.g.
`ht_test_package_133`) and contains `run_ht_test.bat`, `tcl\`, `boards\`,
`firmware\` (newest bit matching `FIRMWARE_GLOB` + paired ltx), `docs\` and a
`manifest.txt` that records the board id/description.

## Onboarding a new board

1. Copy the closest existing profile: `copy boards\314.cfg boards\<NNN>.cfg`
   (use `314.cfg` for single-chip boards, `133.cfg` for multi-chip).
2. Edit the values: `BOARD_ID`, `BOARD_DESC`, `FPGA_PART`, `TOP_NAME`,
   `FIRMWARE_GLOB`, `FIRMWARE_LTX_FALLBACK`, `AD9361_CHIPS`,
   `CHIP_PREFIX_FMT`, `ORIG_006/007`, `RX_DEFAULT`, `SANITY_CANDIDATES`,
   `SAMPLE_RATE_MHZ`, `TONE_FREQ_MHZ`, ... Delete keys that do not apply.
3. Required keys (fail-fast in `boards_cfg_load`): `BOARD_ID`, `BOARD_DESC`,
   `FPGA_PART`, `TOP_NAME`, `FIRMWARE_GLOB`, `AD9361_CHIPS`, `ORIG_006`,
   `SAMPLE_RATE_MHZ`.
4. Smoke test from cmd:

   ```cmd
   set BOARD=<NNN>
   scripts\run_spi_alive.bat
   ```

   The `[cfg]` banner must print your `BOARD_ID`; the Tcl side prints
   `[cfg] board=<NNN> (...)` when the profile loads.

No script changes are needed -- selection, firmware lookup and package naming
all key off the profile.

## ASCII policy (Vivado batch echo constraint)

Vivado batch mode echoes every sourced Tcl line back to the console
(journal-style `##` prefix). On a cmd console (GBK codepage) any non-ASCII
comment in a sourced script garbles the output, and cmd may choke on
non-ASCII bytes inside `.bat` files themselves. Policy:

- **`.bat` files are pure ASCII, always** (both dev and package copies).
  Comments and echoes inside bats are written in English.
- **Dev Tcl scripts may contain full comments (including Chinese)** for
  maintainability, except that they are stripped before delivery.
- **Packaged Tcl must be pure ASCII**: `make_ht_package.bat` runs
  `scripts/strip_tcl_ascii.py` on the package `tcl\` directory, removing
  comments entirely and verifying ASCII byte-for-byte.
- **CI/gate check**: `python scripts/strip_tcl_ascii.py --check <file-or-dir>`
  is the dry-run mode -- it scans and reports non-ASCII lines without
  modifying anything. Exit code equals the number of actionable non-ASCII
  lines (0 = clean), usable as a merge/commit gate. `@author` signature lines
  containing `WorkBuddy-` are waived as a sanctioned exception.

  ```cmd
  python scripts\strip_tcl_ascii.py --check scripts\scan_rx.tcl
  python scripts\strip_tcl_ascii.py --check scripts\tcl_package_dir
  ```
