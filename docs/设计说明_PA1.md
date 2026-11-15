# K7-325T 双 AD9361 延迟校准工程设计说明 PA1

- **日期**：2026-11-11
- **工程**：`F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325\`
- **器件**：XC7K325T-FFG676-2，Vivado 2019.1（本机 D:\Xilinx\Vivado\2019.1）
- **移植基线**：314 v1.2.0（`F:\Workbuddy\2026-11-06-16-41-05\02_Work\repo_clean\`，RX+TX 均三板验证）
- **状态**：PA1（代码完成，待用户构建 + 上板）

---

## 1. 目的与范围

在新板（K7-325T + 2× AD9361，片名 T / TR，FDD / LVDS / 64 MSPS）上复刻 314 已验证的
LVDS delay 校准流程：先扫 **0x006**（RX delay，高 4 位 CLK / 低 4 位 DATA，各 16 档）
得本板最优值，再经 **0x3F5[D0]=1 芯片内部数字回环**扫 **0x007**（TX delay）得 TX 最优值。
判据均为度-17 PRBS 自同步校验器"锁定 + 零误码"，输出 16×16 P/F 矩阵 + BFS 最大余量推荐点。

**本工程是移植，不是新开发**——校准算法、PRBS 码型、扫描流程全部来自 314 v1.2.0。

## 2. 硬件关键假设（P2 上板裁决）

| # | 假设 | 依据 | 裁决步骤 | 兜底 |
|---|---|---|---|---|
| 1 | DATA_CLK = 2×fs = **128 MHz** | 1R1T 12bit 全双工每方向 6 lane DDR，24bit/样点 → 2 周期/样点 | P2 STEP0（MMCM lock + PRBS 比例） | 改 build_cal.tcl `DATA_CLK_MHZ` 重建 |
| 2 | P1=RX / P0=TX（314 同构） | 314 实测可用配置；新板未定 | P2 STEP1.75（PRBS 锁定） | cal_top.v `RX_IS_P0_x` 0→1 重建 |
| 3 | 帧高电平 = 首半字（低 6bit） | 1R1T 帧周期 2×DATA_CLK，50% 占空 | P2 STEP1.75 | `RX/TX_WRD_INV_x` 0→1 重建 |
| 4 | T→1T1A COE，TR→1T2A COE | 任意初始猜测（两 COE 仅 0x002 一位差） | P2 STEP1 读 0x002（0x52/0x92） | 交换 build 变量重建或 SPI 现场写 0x002 |

## 3. 时钟方案

| 时钟 | 来源 | 频率 | 用途 |
|---|---|---|---|
| clk_cfg | CLK_SYS_40M (G22) IBUF+BUFG | 40M | SPI 配置、VIO_AD9361、dbg_hub（常活，不依赖 9361） |
| clk_smp_T/TR | 各片 MMCM | 64M | PRBS 校验器/发生器、vio_tune、ILA |
| clk_data_T/TR | 各片 MMCM | 128M | IDDR/ODDR、LVDS 成帧、FB_CLK 输出 |

- MMCM：clk_dat_gen_T / clk_dat_gen_TR（clk_wiz，差分入，参数化 `DATA_CLK_MHZ`）
- XDC：三域 set_clock_groups 互异步；不写 DATA_CLK 的 create_clock（clk_wiz 自动）
- dbg_hub 挂 clk_cfg（constrs/dbg_hub.xdc）——比 314 挂数据钟更稳，9361 未配好也可访问调试核

## 4. 模块清单与处置

| 文件 | 处置 | 说明 |
|---|---|---|
| src/ad9361_prbs_chk.v | 复用 v1.2.0 | 度-17 自同步校验器（位布局不变：status bit4=lock, bit6=oos） |
| src/ad9361_tx_prbs_gen.v | 复用 v1.2.0 | 度-17 PRBS 发生器（BIST 专有字序，XSim 闭环已验证） |
| src/AD9361CfgSpi.v | 复用 v1.2.0 | SPI 物理层 |
| src/AD9361TxTypeCtrlCal.v | 精简自 TxTypeCtrl | 仅 0（静默）/4（PRBS）两档，删 DDS/QPSK |
| src/AD9361CfgReg.v | 改编自 CfgRegXBand | ROM 外置 2048×24、11bit 地址、终止 2047；**等待点按新 COE 重算** |
| src/ad9361_lvds_1r1t.v | 改编自 Lvds2R2T | 删 ch2；`RX_IS_P0` 方向参数；帧电平做半字选择器 |
| src/ad9361_cal_core.v | 新写（骨架自 ProXBand） | 引脚接管 + SPI 仲裁 + prbs_chk/gen + VIO/ILA；删全部业务 |
| src/cal_top.v | 新写 | 双片例化 u_chip_T / u_chip_TR + 时钟 + ROM |

## 5. 等待点推导（coe_decode.py 产出，两片 COE 一致）

314 基线 {5, 21, 852, 853, 854, 1686, 1692, 1745, 1752, 1764} 经寄存器序列对齐（difflib）
100% 命中映射到新 COE：

```
新等待点 = {5, 20, 873, 874, 875, 1698, 1704, 1757, 1764, 1776}
对应寄存器: 0x009, 0x04D, 0x013, 0x23D, 0x27D, 0x016(校准序列×5)
```

关键寄存器位置（COE 文件行号，供固化参考）：
- 0x006=0x08 @ idx823 / 行826（`800608`）
- 0x007=0x08 @ idx824 / 行827（`800708`）
- 0x002 @ idx43 / 行46（1T1A: `800252`，1T2A: `800292`）
- 0x015=0x04 @ idx871、idx1783（FDD 电平 ENSM）

## 6. VIO 探针表（探针名与 314 脚本通配兼容）

`VIO_AD9361`（clk_cfg 域，双片共享 IP、独立例化）：

| 探针 | 方向 | 宽度 | 网络 | 功能 |
|---|---|---|---|---|
| out0 | out | 1 | vio_rtx_ctrl | 引脚接管总开关 |
| out1 | out | 1 | vio_tx_en | → TXNRX |
| out2 | out | 1 | vio_rx_en | → ENABLE（复活 RX 数据口） |
| out3 | out | 8 | vio_tx_type | 4=PRBS 源 |
| out4 | out | 1 | vio_spi_ctrl | SPI 接管（最高优先） |
| out5 | out | 1 | vio_spi_wdata_valid | 发帧请求 |
| out6 | out | 24 | vio_spi_wdata | 指令字 |
| in0 | in | 8 | spi_rdata | 读回 |
| in1 | in | 1 | cfg_done | 配置完成 |

`vio_tune`（clk_smp 域）：out0 tune_chk_clr / out1 tune_chk_en / in0 tune_err_sum[32] /
in1 tune_status[8]（**bit4=lock、bit6=oos，与 314 完全一致**）。

双片寻址：Tcl 模式 `*u_chip_T/<net>` 与 `*u_chip_TR/<net>` 天然互斥（`/` 终结通配）。

## 7. ENSM 引脚接管

新 COE 0x015=0x04（FDD 电平引脚控制，无 TO_ALERT）。RTL：
`ENABLE = rtx_ctrl ? rx_en : 0`；`TXNRX = rtx_ctrl ? tx_en : 0`。
scan_rx 用 (1,1,0)，scan_tx/回环用 (1,1,1)，复原全零。0x017 读回仅参考（314 教训）。

## 8. 脚本清单

| 脚本 | 用途 |
|---|---|
| scripts/build_cal.tcl | 一键建工程到 bitgen（DATA_CLK_MHZ/COE 映射顶部变量） |
| scripts/ad9361_spi.tcl | VIO→SPI 原语（`ad9361_set_chip T/TR` 芯片前缀化） |
| scripts/scan_rx.tcl | 0x006 全矩阵扫描（chip 参数；sanity 含候选点探测兜底） |
| scripts/scan_tx.tcl | 0x007 全矩阵扫描（数字回环；RX_FIXED 传本片 scan_rx 结果） |
| scripts/tx_handcheck.tcl | TX 回环三步手工验证（scan_tx 前置） |
| scripts/p2_verify.tcl | P2 上板闭环（STEP0/1/1.5/1.75/2/3/4） |
| scripts/coe_decode.py | COE 解码/等待点推导（已运行，结果已固化进 RTL） |
| scripts/p2_check_tone.py | 单音离线判据（fs 参数化，4MHz@64MSPS） |
| scripts/run_*.bat ×5 | 用户 cmd 入口（build/p2/scan_rx/scan_tx/tx_handcheck） |

## 9. 与 314 的差异风险清单

1. **DATA_CLK 128 vs 256 MHz**（假设 1）——STEP0 裁决，参数化重建
2. **P0/P1 方向**（假设 2）——STEP1.75 裁决，参数化重建
3. **LVDS IOSTANDARD**：原板 2020.2 用 "LVDS" 编译通过；2019.1 若 DRC 报错全局换 LVDS_25（314 用法）
4. **dbg_hub 显式连接**（constrs/dbg_hub.xdc）——若报 already connected 删该文件重建
5. **HR bank LVDS 输出**要求 VCCO=2.5V——需原理图确认（板已按 133 原工程跑过，风险低）
6. 64MSPS 单音判据：4MHz / 16 样点每周期，与 314 同构，仅改 fs 参数
7. 等待点推导为寄存器对齐法（100% 命中，置信高）；若 133 工程 AD9361CfgReg.v 原表可取，建议交叉核对

---
@author Collus Wang, WorkBuddy-均衡　@maintainer Collus Wang, WorkBuddy-均衡
