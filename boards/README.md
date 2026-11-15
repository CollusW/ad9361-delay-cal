# Board Profiles (`boards/`)

This directory holds one board profile per hardware variant. All board-specific
differences between the two test boards live here -- the Tcl scripts and the
`run_*.bat` entries in `scripts/` are board-neutral and read their values from
these files.

- `133.cfg` -- K7-325T + 2x AD9361 (chips T / TR)
- `314.cfg` -- Artix-7 100T single AD9361 (F_STD_TX_1053A02)

## Key reference

Format is `KEY = VALUE`, one key per line, `#` starts a comment. Values are
consumed verbatim (no quoting).

| Key | Meaning | 133 value | 314 value |
|---|---|---|---|
| `BOARD_ID` | Short board identifier, used in package/dir naming | `133` | `314` |
| `BOARD_DESC` | Human-readable board description | K7-325T dual-AD9361 calibration board (chips T / TR) | Artix-7 100T single-AD9361 board (F_STD_TX_1053A02) |
| `FPGA_PART` | Xilinx part number for synthesis | `xc7k325t` | `xc7a100t` |
| `TOP_NAME` | Design top module; also firmware file base name | `cal_top` | `AD9361_CFG` |
| `FIRMWARE_GLOB` | Glob (repo-relative, `/`-separated) for the built bitstream | `cal_top.runs/impl_*/cal_top.bit` | `AD9361_CFG.runs/impl_*/AD9361_CFG.bit` |
| `FIRMWARE_LTX_FALLBACK` | Repo-relative probe file used when the bit has no paired `.ltx` | `cal_top.ltx` | `AD9361_CFG.ltx` |
| `AD9361_CHIPS` | Chip instance list; first entry = default chip; `-` = single-chip (no prefix) | `T TR` | `-` |
| `CHIP_PREFIX_FMT` | `sprintf` pattern turning a chip name into its probe path prefix | `*u_chip_%s/` | *(empty)* |
| `LOOPBACK_002` | Digital-loopback reg 0x002 value per chip (Tx and Rx must be on the same channel) | `T:0x52 TR:0x92` | *(absent)* |
| `LOOPBACK_003` | Digital-loopback reg 0x003 value per chip | `T:0x56 TR:0x96` | *(absent)* |
| `EXPECT_002` | Expected 0x002 read-back after loopback set | `T:0x52 TR:0x92` | *(absent)* |
| `ORIG_006` | Factory/original value of RX delay reg 0x006 | `0x08` | `0x40` |
| `ORIG_007` | Factory/original value of TX delay reg 0x007 | `0x08` | `0x04` |
| `RX_DEFAULT` | Known-good/default RX delay (0x006); scan-suite RX fixed value | `0x77` | `0x94` |
| `TX_DEFAULT` | Known-good/default TX delay (0x007) | `0x4B` | *(absent)* |
| `LEGACY_RX` / `LEGACY_TX` | Legacy reference delay values kept for comparison | `0x04` / `0x08` | *(absent)* |
| `BAD_POINT` | A delay value known to fail (negative-control / sanity anchor) | `0x45` | `0x33` |
| `SANITY_CANDIDATES` | Candidate list used by sanity/brief checks | `0x08 0x04 0x40 0x44 0x4A 0x94 0x73 0xB3 0xC9 0xDA 0x4B 0x77` | `0x04 0x40 0x44 0x94 0x73 0xB3 0xC9 0xDA` |
| `SAMPLE_RATE_MHZ` | AD9361 sample rate in MHz | `64.0` | `50.0` |
| `TONE_FREQ_MHZ` | Tone test frequency in MHz | `4.0` | `3.125` |
| `JTAG_FREQ_MHZ` | JTAG clock (MHz) used for reliable VIO access | `5` | `5` |
| `JTAG_FREQ_LOW_MHZ` | Reduced JTAG clock for marginal links | `2.5` | *(absent)* |
| `TEMP_SENSORS` | XADC/temperature sensor probe names for the HT framework | `T_c114 T_c116 TR_c114 TR_c116` | *(absent)* |
| `HT_SOAK_S` | High/low-temp soak duration in seconds | `60` | *(absent)* |

Keys absent on a board mean "not applicable" -- Tcl accessors (`BD <key> <default>`)
fall back to the supplied default, and bat scripts only read keys guaranteed to
exist on every board (`BOARD_ID`, `RX_DEFAULT`, ...).

## Board selection

Selection is driven by the `BOARD` environment variable:

```cmd
set BOARD=133
scripts\run_scan_rx.bat T
```

Defaults when `BOARD` is not set:

- **`run_*.bat` scan/verify entries**: default `314` (backward compatible with
  the original 314 tone-chain scripts).
- **HT entries (`run_ht_test.bat`, `make_ht_package.bat`)**: default `133`
  (the high/low-temperature framework is currently deployed on the 133 board
  only).

Every entry script prints the resolved board, e.g.
`[cfg] BOARD=314 BOARD_ID=314`.

## How the cfg is read

**Bat side** (`scripts/run_*.bat`, key `KEY` into variable `VAR`):

```bat
for /f "eol=# tokens=1,* delims==" %%a in (%~dp0..\boards\%BOARD%.cfg) do if /i "%%a"=="KEY" set VAR=%%b
```

**Tcl side** (`scripts/boards_load.tcl`, loaded automatically when
`scripts/ad9361_spi.tcl` is sourced):

```tcl
source boards_load.tcl   ;# or rely on ad9361_spi.tcl auto-init
boards_cfg_auto          ;# picks $env(BOARD) or default 314, loads the cfg
set ::BD(RX_DEFAULT)     ;# all keys live in the global BD array
BD RX_DEFAULT 0x77       ;# accessor with fallback default
```

See `docs/boards_config_guide.md` for end-to-end usage, cmd examples and the
new-board onboarding checklist.
