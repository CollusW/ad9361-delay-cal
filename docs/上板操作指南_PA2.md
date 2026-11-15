# K7-325T 双 AD9361 延迟校准 上板操作指南 PA2

> 配套文档: `docs/设计说明_PA1.md`(架构/假设/风险) · 本文档: 按 Step 顺序上板操作的完整手册
> 现状: **两片校准已完成**，推荐值见 `00_Output\校准总结报告_PA1.md`；本文档用于复现与量产复标
> Vivado 路径: `D:\Xilinx\Vivado\2019.1` · 工程根: `F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325`
> 命令可由 AI 侧直接执行（本轮已全程由 AI 跑通，无需人工敲 cmd）

@date 2026-11-11
@author Collus Wang, WorkBuddy-均衡
@remark PA2 2026-11-12: 补入数字回环通道对齐、抗伪锁判据、上板踩坑附录 C；修正默认 rx_fixed 由 0x94 改为 0x77

---

## 0. 操作总览(顺序不可换)

| 阶段 | 命令 | 产物 | 通过判据 |
|---|---|---|---|
| A 编译 | `run_build.bat` | `*.bit` | VIVADO_BUILD_OK, 无 DRC error |
| B 上板验证 | `run_p2.bat T` / `run_p2.bat TR` | `reports\p2_*.log` | STEP0~4 全 PASS |
| C RX 扫描 | `run_scan_rx.bat T` / `run_scan_rx.bat TR` | `reports\scan_rx_<chip>_*.csv` | 找到连续锁定带 + 推荐值 |
| D TX 预检 | `run_tx_handcheck.bat T <rx_best>` | `reports\tx_hand_*.log` | STEP1/2/3 全 PASS |
| E TX 扫描 | `run_scan_tx.bat T <rx_best>` | `reports\scan_tx_<chip>_*.csv` | 找到连续锁定带 + 推荐值 |
| F 固化 | (人工改 COE / 现场写寄存器) | 新 COE | — |
| **G 验收** | `run_final_verify.bat` | `reports\final_verify_*.csv` | 两片 soak PASS + 邻点 PASS + 界外 FAIL |

`<rx_best>` = 该片 C 阶段扫出的最优 0x006 值（本板实测两片均为 **0x77**），**不要用默认值跑 TX**。

两片 T / TR 相互独立，每阶段都各跑一遍；先把 T 片全流程走通再走 TR 更省事。

> **两条硬约束（本轮踩坑换来的，务必先读）**
> 1. **数字回环要求 Tx 与 Rx 在同一通道**。TR 片 COE(1T2A) 是 Tx2+Rx1 跨通道，直接跑 TX 扫描会得到“256 点全 PASS”的假结果。脚本已自动对齐，但显式传参时不要传错。
> 2. **通过判据必须含 `status[0]=0`（非静止输入）**。旧校验器在常量全 1/全 0 输入下会伪锁，把“回环根本没通”判成 PASS。详见附录 C-1、C-2。

---

## A. 编译(约 9~10 分钟)

```
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
scripts\run_build.bat
```

- 结束看 `reports\build_cal.log` 里出现 `BUILD_OK` 即成功；bit 在 `cal_top.runs\impl_1\` 下由脚本自动选用最新。
- 参考时序：WNS=+1.482 ns（合格），WHS=−0.454 ns（已知非阻断，见附录 B）。
- **若出现 DRC error**（最可能：LVDS → LVDS_25 电平不匹配）：把 `build_cal.log` 里 ERROR 附近内容发阿布，改 `constrs/cal_io.xdc` 的 IOSTANDARD 后重跑。

## B. P2 上板验证(每片 3~5 分钟)

**前提**：板卡上电 + JTAG 已连 + A 阶段 bit 已生成。

```
scripts\run_p2.bat T
scripts\run_p2.bat TR
```

脚本依次执行 STEP0(调试核/时钟) → STEP1(SPI 控制环 + COE 分配) → STEP1.5(ENSM 引脚接管) → STEP1.75(BIST PRBS 通道映射) → STEP2(BIST 单音 + ILA) → STEP3(基线零误码) → STEP4(反证)，全部 PASS 则链路健康。

### B 失败决策树(按失败点处理)

**STEP0 FAIL**(refresh 反复失败)：
- 检查 JTAG 线/驱动；确认板上电；换 USB 口。

**STEP1 FAIL**(读 0x006 ≠ 0x08)：
- SPI 四线连接/上电时序问题，或 COE 配置状态机没跑完（上电后等 5 s 再跑脚本）。
- **读 0x002 可判断 COE 分配**：`0x52`=1T1A、`0x92`=1T2A（两份 COE 唯一差异）。若两片读反，交换 `scripts/build_cal.tcl` 顶部 `COE_T / COE_TR` 变量重建。

**STEP1.75 FAIL**(PRBS 不锁定)—— **核心裁决点**，脚本会自动探测 9 个候选 0x006 值；全部失败时按优先级翻参数重建：
1. **假设 1 时钟频率反了**：`build_cal.tcl` 顶部 `DATA_CLK_MHZ` 128→256 重建。
2. **假设 2 P0/P1 方向反了**：`src/cal_top.v` 里 `RX_IS_P0_T`/`RX_IS_P0_TR` 0→1 重建。
3. **假设 3 帧极性反了**：`RX_WRD_INV_*` 0→1 重建（TX 的 `TX_WRD_INV_*` 在 D/E 阶段再定）。
4. 以上都不行 → 抓 ILA `ch1_adc_i/q` 原始数据离线分析。

> 312 经验：三块板全部落在默认参数上。本板实测额外发现 **`0x011` 必须置 `0x04`（Rx 帧反相）**，见附录 C-4。

## C. RX delay 扫描(每片约 2 分钟)

```
scripts\run_scan_rx.bat T
scripts\run_scan_rx.bat TR
```
可选参数：`run_scan_rx.bat <chip> <dwell_ms> <soak_s> <mode>`，例 `run_scan_rx.bat T 100 30 apply`。
- 激励为 **BIST 注入 Rx 数据口**（`0x3F4=0x09`），不经 RF、**不依赖数字回环**，所以两片结果天然可信。
- 默认 `report` 模式：扫 0x006 全矩阵，找连续锁定带，结束**还原原值 0x08**，只出报告。
- `apply` 模式：结束把推荐值写进 0x006（掉电丢失，不回写 COE）。
- 产物：`reports\scan_rx_<chip>_<时间戳>.csv` + 控制台矩阵/推荐值。
- **本板实测两片均为 `0x006 = 0x77`（CLK=7, DATA=7），余量 7 LSB。**

## D. TX 回环手工预检(每片 2~3 分钟，必须先于 E)

```
scripts\run_tx_handcheck.bat T <rx_best_T>
scripts\run_tx_handcheck.bat TR <rx_best_TR>
```
例：`run_tx_handcheck.bat T 0x77`。
- STEP1 链路活性：数字回环(`0x3F5[D0]=1`) + FPGA 发 PRBS(`tx_type=4`) + RX 固化最优值，候选 0x007 点上应锁定。
- STEP2 好坏可辨：坏点(`0x007=0x00`)应失锁 —— 证明测试有效，不是“永远锁定”的假象。
- STEP3 交叉验证：TX delay 变化不影响 RX。
- FAIL 处置：若 STEP1 全候选点不锁定，**先确认回环通道是否同通道**，再确认 `rx_best` 传对，最后才怀疑 `TX_WRD_INV` 极性。

## E. TX delay 扫描(每片约 2 分钟)

```
scripts\run_scan_tx.bat T  <rx_best_T>
scripts\run_scan_tx.bat TR <rx_best_TR>
```
可选参数：`<dwell_ms> <soak_s> <mode> [ch_002] [ch_003]`。

- 原理：RX 0x006 固化到该片最优值，扫 0x007（高 4 bit = FB_CLK delay，低 4 bit = TX DATA delay），出错归因 TX 侧。
- **通道对齐（脚本自动完成，无需传参）**：回环要求 Tx/Rx 同通道。T 片取 `0x002=0x52`+`0x003=0x56`（与 COE 一致）；TR 片取 `0x002=0x92`+`0x003=0x96`（保留产品真实发射通道 Tx2，借用未用的 Rx2 闭合回环）。
  - `0x006`/`0x007` 是**数据口级**延迟，与通道无关，故借用 Rx2 不影响校准结果。
  - **量产 COE 不要改成 `0x96`**，那会让产品多开一路 Rx2。
  - 手工验证通道影响：`run_scan_tx.bat TR 0x77 100 30 report 0x92 0x56`（故意跨通道）→ 新版应报 **sanity FAIL 并退出**，不再是全 PASS。
- 通过判据：`err==0 && lock(bit4)==1 && oos(bit6)==0 && static(bit0)==0`。
- 本板实测：通过区为右上三角带，下边界 `DATA delay ≥ CLK delay + 2`；**两片推荐 `0x007 = 0x4A`**（余量 4 LSB）。

## F. 结果固化(扫描全部完成后)

### F.1 本板实测推荐值

| 芯片 | `0x006` | `0x007` |
|---|---|---|
| T（1T1A） | `0x77` | `0x4A` |
| TR（1T2A） | `0x77` | `0x4A` |

### F.2 COE 需要改的寄存器

| 寄存器 | 现值 | 建议值 | 原因 |
|---|---|---|---|
| `0x006` | `0x08` | `0x77` | RX 校准结果 |
| `0x007` | `0x08` | `0x4A` | TX 校准结果 |
| `0x011` | `0x00` | `0x04` | Rx Frame 反相，修正半字顺序（附录 C-4） |
| `0x015` | `0x04` | `0x07` | 补 Synth Ready Mask D1:D0=11，否则 ENSM 卡 ALERT1（附录 C-5） |
| `0x009` | `0x17` | 需确认落地 | COE 已含该值但实测曾读回 `0x10`（附录 C-6） |
| `0x002`/`0x003` | 见 COE | **保持不变** | 产品通道配置，不要为回环便利改动 |
| `0x3F4`/`0x3F5` | — | **不要固化** | BIST/回环仅校准期用，量产必须关闭 |

COE 指令字格式（24 bit）：`[23]`=1 写 / 0 读，`[17:8]`=寄存器地址，`[7:0]`=数据。
例：`0x006 ← 0x77` → `800677` → 行内容 `800677`。

> 按命名规范，COE 属实质修改需**另存新版本**（如 `..._PA2.coe`），保留原文件。

### F.3 两种固化方式
1. **改 COE 重新生成**（推荐，长期方案）：改 `data/coe/` 下两份 COE，重新编译，供量产/正式工程使用。
2. **现场写寄存器**（临时）：上电后经 VIO-SPI 写 `0x006`/`0x007`，掉电即失。

---

## G. 最终验收(两片约 3 分钟)

```
scripts\run_final_verify.bat
```

脚本对两片分别执行：推荐点 soak 60 s → 邻点 `0x48/0x49/0x4B/0x4C`（应 PASS）→ 界外 `0x45/0x44`（应 FAIL）。
- 判定标准：soak `err=0 && status=0x14`；邻点全 PASS；界外全 FAIL。
- 界外点必须 FAIL —— 这是**判别力自检**，若界外也 PASS，说明又出现了伪锁定或无数据源，回到附录 C-1/C-2。
- 产物：`reports\final_verify_<时间戳>.csv`。

### 交付物归档
`reports\` 下 log/csv 全部保留，产出 `00_Output\校准总结报告_PA1.md`。

---

## 附: 常见问题

- **脚本卡住不动**：看 `reports\*.log` 末尾；hw_server 未起时脚本会自动 `connect_hw_server`，卡死多半是 JTAG 驱动。
- **中途断电/断 JTAG**：直接重跑当前阶段脚本，所有脚本结束都会复原寄存器与引脚，幂等。
- **两片结果差异大**：正常，各自独立标定；若一片始终不锁定，疑硬件（焊接/时钟），用 STEP2 单音 csv 对比。
- **TX 扫描全 PASS / 结果过于“漂亮”**：先怀疑 ① 回环跨通道（C-1）② 校验器伪锁（C-2）③ 探针串到另一片（C-3）。

---

## 附录 B: 编译期踩坑记录 (2026-11-12 首次构建实录)

| # | 现象 | 根因 | 处置 |
|---|---|---|---|
| 1 | IP 配置阶段 `ERROR: [Vivado 12-4371] Cannot find parameter 'Write_WidthA'` | blk_mem_gen **v8.4** 参数名带下划线: `Write_Width_A` / `Write_Depth_A` | 已改 build_cal.tcl |
| 2 | clk_wiz 只出 1 路时钟 | **NUM_OUT_CLKS 是派生禁用参数** | 改 `CONFIG.CLKOUT2_USED {true}`，分两步 set_property 让它先于频率生效 |
| 3 | 综合瞬间失败，`license not found for xc7k325t` | 314 工程用 xc7a100t(WebPACK)，新板 **xc7k325t 需付费 license** | 用户补装 2019.1 license |
| 4 | bitgen 被 `DRC NSTD-1` 阻断 | **Vivado XDC 不支持 `foreach`**（`Designutils 20-1307` 后被静默忽略） | cal_io.xdc 全部改显式逐条赋值 |
| 5 | `run_*.bat` 的 log 重定向失效 | `-log/-journal` 放在 `-tclargs` 之后会被当成脚本参数 | 参数顺序固定：`-log ... -journal ... -source ... -tclargs ...` |

### 保持时间(hold)说明
布线报告 WNS=+1.482 ns（合格），WHS=−0.454 ns / 16 个端点，全部落在同一路径族：
`tx_frame = i_clk_smp`（64 M 时钟网直接当半字选择数据）→ `tx_data_l_reg[*]`（128 M 域）。
- 与 314 同构，314 三板实测可用；保持违例**不阻断 bitgen**。
- 实现策略已用 `Performance_ExplorePostRoutePhysOpt`（布线后物理优化，专修 hold）。
- 若上板后 TX PRBS 抖动/半字错乱，改 RTL：把半字选择改为 clk_data 域 2 分频寄存器产生。

---

## 附录 C: 上板期踩坑记录 (2026-11-12 实测定位)

> 这些坑的共同特征是**结果“看起来成功”**，比直接报错危险得多。按发现顺序记录。

### C-1 数字回环跨通道 → TR 片 TX 扫描 256 点全 PASS

**现象**：TR 片 TX 矩阵 256 点全部 PASS，连 `0x007=0x00` 都过，无任何判别力。

**定位**：ILA 看 `ch1_adc_i`（`scripts/diag_tr_root.tcl`）

| 场景 | `ch1_adc_i` |
|---|---|
| BIST 开 + 回环关 | 2715 个不同值、4095 次跳变 → Rx 口与 LVDS 链路正常 |
| BIST 开 + **回环开** | **恒 `0xFFF`、零跳变** → 一开回环数据就死 |
| 全关 | 223 个值（悬浮噪声） |

**根因**：两份 COE 唯一差异是 `0x002`（`1T1A=0x52` Tx1 / `1T2A=0x92` Tx2），而 `0x003` 两份都是 `0x56`(Rx1)。
TR 片成了 **Tx2+Rx1 跨通道**，回环数据回不到 Rx1 数据口。

**验证**（`diag_tr_chan.tcl`，看 `ch1_adc_i` 跳变数）：`0x92+0x56` 死 / `0x52+0x56` 通(2447 值) / `0x92+0x96` 通(2337 值)。

**处置**：公共过程 `ad9361_loopback_channels`（`scripts/ad9361_spi.tcl`）在回环前自动对齐通道。
TR 片取 `0x92+0x96`：保留产品真实发射通道 Tx2，借用未使用的 Rx2 闭合回环。

### C-2 校验器在常量输入下伪锁定

**根因**：度-17 递推存在**固定点**。输入恒 `0xFFF` 时 `W=0xFFFF`，新位 `1^1^1^1^1=1`，预测恒为 `0xFFFF` 与接收恒等 → 8 拍“锁定”，误码恒 0。全 `0x000` 同理。
与 C-1 叠加，产生“全 PASS”。

**处置**（`src/ad9361_prbs_chk.v` 0.03）：连续 32 拍接收字无变化 → 强制失锁，新增 `o_static` 接 `status[0]`；`o_lock` 加 `(~w_frozen)` 项，静止态立即撤销，不留 1 拍残影。真实 PRBS 每拍滑动新位，不受影响。

**效果**：同一 TR 矩阵 105 → 103 点（剔除 2 个伪锁点）；故意跨通道复跑 → 全部候选 `status=0x45`（bit0 static=1、bit6 oos=1），脚本 sanity 阶段 **EXIT=1** 中止，不再输出假矩阵。

### C-3 双片探针隔离必须显式验证

两片共用 hw_server/JTAG，若 SPI 读回实际落在另一片，所有 TR 结果都会“看似正常实则全是 T 片的”。

**自检方法**（已固化在 `diag_tr_root.tcl` P1）：写 magic 到 TR 的 `0x021=0x5A`、`0x3DF=0xC3`，再读 T 的 `0x021/0x3DF`。
本轮读回 T 仍是原值 `0x0A/0x01` → **隔离良好**。若读到 magic，则两片共用探针，所有结果作废。

### C-4 Rx 帧半字顺序反了 → PRBS 永锁不上

**现象**：两个半字各自 100% 滑动（接缝 `I[n+1][6] vs I[n][5]` 仅 ~50%，递推 ~12%），校验器永不锁定。

**根因**：UG-570 Fig.79（1R1T/DDR/FDD/LVDS）是“**高 6 位在前**”，本板 PHY 按“低 6 位在前”拼。

**处置**：`0x011 |= 0x04`（Invert Rx Frame），无需重编译。脚本已封装为 `ad9361_rx_frame_align`。
**该位易失，量产 COE 应直接生成 `0x011 = 0x04`。**

### C-5 ENSM 卡在 ALERT1(5) → 数据口无输出

**根因**：`0x015` 的 D1/D0（Rx/Tx Synth Ready Mask）为 0 时，必须等 RF VCO 校准成功才推进；本板等不到，状态机永久卡在 `5`。

**处置**：`0x015 |= 0x03`，且**必须真正执行一次“清 D5 → 置 D5”的写动作**（同值重写不触发），才会从 ALERT1 走 flush 进 FDD1(`0x0A`)。脚本封装为 `ad9361_ensm_fdd`，偶发一次踢不动，最多重踢 3 次。

### C-6 COE 的 `0x009=0x17` 未落地 → BBPLL 不使能

**现象**：COE 第 5 字写了 `800917`，但芯片读回 `0x009=0x10`，BBPLL 未使能，`0x05E` 无锁定位。

**处置**：`ad9361_ensure_clk` 补写 `0x009=0x17` 并校验 `0x05E[7]`。**量产需查 ROM 写入时序或上电延时，不能依赖脚本补救。**

### C-7 ROM 的 `ena` 没接 → 2048 帧全是空操作

**现象**：P2 STEP1 全错，任何寄存器都读不到 COE 值。

**根因**：blk_mem_gen 的 `ena` 端口悬空，`douta` 恒 0。

**处置**：顶层例化补 `.ena (1'b1)`。修完 STEP1 立刻 PASS。

### C-8 TX 半字极性与 314 相反

**现象**：T 片 TX 回环全部 oos。

**根因**：本板 TX 半字极性与 314 相反。

**处置**：RTL 参数 `TX_WRD_INV_T/TR = 1`，重编译。
**注意**：脚本层用 `ad9361_rx_frame_align 0` 抵消**不行** —— i_h 路径多一级寄存，翻转帧会引入 1 样点偏移，err 飙到 10240。

### C-9 ILA 探针通配歧义

`get_hw_probes *u_chip_T*ch1_adc_i*` 会同时匹配 `u_chip_TR/`。**必须带路径分隔符**：`*u_chip_T/ch1_adc_i*`。

### C-10 `rx_frame_d_obs` 恒 0 是假象

128 M 域的 64 M 方波被 64 M ILA 混叠所致，非故障。**不要用它判断 frame 极性**，改用 ILA 原始数据离线解析。
