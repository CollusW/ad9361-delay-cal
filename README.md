# AD9361 Rx LVDS Delay 一键扫描工具

基于 AN-1441（PRBS 校准）方法，在 **纯 PL（无处理器）** 环境下自动扫描 AD9361 Rx 方向
delay 寄存器 **0x006**（高 4 位 CLK delay / 低 4 位 DATA delay，各 16 档，约 0.3 ns/LSB）
的全部 16×16 组合，输出 **P/F 校准矩阵** 并推荐最优值（通过窗口最大余量点），对推荐点做
1e-10 误码率级精验。

- 硬件：Zynq-7000 / XC7A100T-2CSG324I + AD9361（LVDS 2R2T，DATA_CLK 200 MHz，Rx 50 MSPS）
- 工具：Vivado 2019.1（本机 `D:\Xilinx\Vivado\2019.1`），JTAG + hw_server
- 仓库：[GitHub](https://github.com/CollusW/ad9361-delay-cal)（按 vivado-github-repo 技能规范，模式 A：源码 + .xci + Tcl 重建）
- **状态：P2 四步验证 + P3 全矩阵扫描已上板通过（2026-11-03，见 §6 实测结果）；四硬件对比验证通过（2026-11-04）**

---

## 1. 组成

| 文件 | 职责 |
|---|---|
| `src/AD9361/ad9361_prbs_chk.v` | PRBS 自同步校验器（**度-17 LFSR 递推**，从上板 BIST PRBS 数据 GF(2) 反推实测得到，1022/1022 样本验证；ADI 标准 pn0fn 奇偶式与本芯片实测序列不符，已弃用），饱和式 32bit 误码计数，双通道（ch1/ch2）例化覆盖全部 6 对 LVDS lane |
| `src/AD9361/AD9361ProXBand.v` | 仅追加例化 checker ×2 + `vio_tune` VIO（不改动任何原有逻辑；业务态 `tune_chk_en=0` 误码不计数）；引脚接管复用现有 `VIO_AD9361` probe_out0/1/2 |
| `scripts/ad9361_spi.tcl` | VIO 驱动的 SPI 读写原语（复用工程现有 `VIO_AD9361` 的 vio_spi_ctrl/wdata/valid/rdata 通道，**SPI 链路零 RTL 改动**）；2019.1 兼容（全量 `commit_hw_vio`、6 位十六进制、hex→int 解析） |
| `build.tcl`（仓库根） | **Mode A 一键重建入口**：不需要 `.xpr`，从 `src/` + `ip/*.xci` 建工程并跑到 bit/ltx（见 §2） |
| `scripts/build_tune.tcl` | **已废弃**：依赖本机 `AD9361_CFG.xpr`，仓库内不存在，仅留作历史参考（见 §9） |
| `scripts/scan_rx.tcl` | **一键扫描主入口** |
| `scripts/p2_verify.tcl` | P2 上板四步手动闭环验证（控制环/单音/PRBS 锁定/坏点反证） |
| `scripts/p2_diag.tcl`、`p2_diag2.tcl` | 故障定位脚本（ENSM 门控根因排查 + ILA 三态取证） |
| `scripts/p2_check_tone.py` | STEP2 单音离线判据（过零率 + 自相关周期） |
| `scripts/lfsr_scan.py`、`analyze_diag2.py` | PRBS 序列结构离线分析（滑位窗口/度-17 递推反推） |
| `scripts/tcl_syntax_check.tcl` | Tcl 脚本括号/引号完备性检查（经 vivado batch 运行） |
| `scripts/hw_probe*.tcl` | 早期调试核探察脚本（保留备查） |

## 2. 一键使用

```bat
:: ① 构建（含扫描逻辑的 bit，约 20 分钟，只需跑一次）
::    v1.2.1 起不需要 .xpr：在仓库根目录直接跑，工程由 build.tcl 从源码 + .xci 重建
cd /d <repo>
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -source build.tcl

::    产物落在 AD9361_CFG.runs\impl_repro\AD9361_CFG.bit / .ltx
::    （正是 scripts/*.tcl 里 "$proj_dir/AD9361_CFG.runs/impl_*/AD9361_CFG.bit" 的匹配位置；
::      AD9361_CFG.runs/ 与 AD9361_CFG.ip_user_files/ 均在 .gitignore 内，构建后 git status 仍干净）

:: ② 板卡上电、接好 JTAG 后，一键扫描（每点驻留 100ms）
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -source scripts\scan_rx.tcl -tclargs 100

::    完整参数: <dwell_ms> [soak_s] [mode]
::      dwell_ms  粗扫每点驻留，默认 100
::      soak_s    推荐点精验秒数，默认 30（1e-10 BER@1.2Gbps 95% 置信约 25s）
::      mode      report=只报告并还原原值(默认)；apply=结束时把最优值写入 0x006

:: ③ （可选）四步手动闭环验证
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -source scripts\p2_verify.tcl
```

输出：控制台校准矩阵（`o`=PASS `.`=FAIL，同 AN-1441/ADI 风格）+ `reports/scan_rx_<时间戳>.csv`
+ 推荐值与余量评估。**工具不回写 COE**，最终值由人决定是否固化进初始化序列
（COE 中 0x006/0x007 位于第 805/806 行附近，以 `8006xx`/`8007xx` 检索）。

## 3. 工作原理

1. program bit → 等 3s（PL 启动 + COE 配置 9361 + MMCM 锁定，调试核时钟 `i_clk_smp` 就绪）
   → refresh（失败重试 5 次，JTAG 降 5 MHz 提高可靠性）→ SPI 读 0x006 应为现值 0x40（控制环自检）
2. **引脚接管**：`vio_rtx_ctrl=1, vio_rx_en=1, vio_tx_en=0` 复活 Rx 数据口。
   COE 末尾 ENSM 序列为 0x015=0x84（FDD 外部引脚控制），业务低功耗态 ENABLE/TXNRX 拉 0
   会把数据口门控关死——不接管则全矩阵恒零误码（假阳性）
3. `vio_spi_ctrl=1` 独占 SPI（压制跳频/自检请求），写 `0x3F4=0x09` 使能 BIST PRBS（Rx 注入）
4. 遍历 0x006 全 256 组合：写寄存器 → 清零计数 → 驻留 → 读双通道误码总数与锁定状态
5. **通过判据（联合）**：`err==0` **且** ch1 lock（status bit4）=1 **且** ch1 oos（bit6）=0。
   坏 delay 点表现为"从未锁定"（oos=1 且 err=0，未锁定则不累计误码），只判 err 会把坏点
   全部误判为通过（P2 STEP4 实测已证）
6. 矩阵打印 + CSV；按"到最近失败点的距离 + 边界距离"计算每点余量，取最大余量点（要求 ≥2 LSB）
7. 推荐点及次优点 30s 精验（零误码且锁定才采纳）
8. 复原：`0x3F4=0`（BIST 关）、0x006 还原（或 apply 最优值）、计数关、引脚释放、SPI 释放

SPI 指令字格式：`[23]=1写/0读，[17:8]=10bit 地址，[7:0]=数据`；VIO 经 JTAG 更新为 ms 级，
期间 CfgRegXBand 会重复发送同一指令字——同值重写幂等，无副作用。

### PRBS 校验算法（实测反推，非 ADI 标准序列）

BIST PRBS 在 Rx 数据口的实测结构：I 通道是串行序列逐拍滑 1 位的 12bit 窗口，
`rev(Q[n]) = I[n+4]`（Q 位反序携带 4 拍后窗口），16bit 连续窗口 `W = {I[11:0], revQ[3:0]}`
（MSB=最旧、LSB=最新）。序列满足**度-17 GF(2) 递推**：

```
b[m] = b[m-1] ^ b[m-2] ^ b[m-4] ^ b[m-5] ^ b[m-17]
下一拍预测新位 = W[0]^W[1]^W[3]^W[4]^Wprev[15]
```

对任意相移恒成立（延迟改变只造成序列相移，不影响递推），因此窗口内所有有效采样点
均"锁定 + 零误码"，窗口外采样在跳变沿上数据损坏 → 递推失配 → oos。这正是 LVDS
delay 扫描的物理机理。

## 4. 上板前手动验证（P2 四步，p2_verify.tcl 一键执行）

1. **控制环**：SPI 读 0x006 = 0x40（与 COE 一致）
2. **测量环（单音）**：`0x3F4=0x5B` BIST 单音，ILA 抓 ch1_adc_i 导出 CSV，
   离线判正弦（p2_check_tone.py：过零率 ≈3.125 MHz、自相关周期 16 采样）
3. **校验器**：`0x3F4=0x09` 开 PRBS，@0x40 应 lock=1（status=0x3C）且 err=0
4. **灵敏度反证**：写坏 0x006 四角（0x00/0x0F/0xF0/0xFF），应见 oos（status=0xC0）；
   个别"角"落在通过带内属正常（如 0x0F，见 §6 矩阵 CLK0/DATA=F）

若 lock=1 但 err 不为 0，或 lock=0：怀疑数据口未复活（引脚接管）或 BIST 帧格式
与解交织字序不匹配（0x011 Alt Word Order 等），可用 ILA 抓 ch1_adc_i/q 人工核对。

## 5. 跨项目移植要点

换工程只需三处适配：
1. checker 挂接点：`AD9361ProXBand.v` 中 `ch1_adc_i/q`、`o_adc_i/q` 换成目标工程的解交织输出
   （时钟域与 VIO clk 一致，均为采样时钟）
2. SPI 通道：若目标工程无现成 VIO→SPI 通道，需补 `vio_spi_bridge`（本工程未用到，属预留）
3. Tcl 探针名：`scripts/*.tcl` 中的 `*/vio_spi_ctrl` 等通配模式按目标 ltx 实际网络名调整

寄存器地址/位域、矩阵算法、余量准则均在 `scan_rx.tcl` 头部常量区，集中可改。

## 6. 实测结果（2026-11-03，P2 + P3 上板）

**P2 四步**：STEP1 PASS（0x006=0x40）；STEP2 PASS（3.101 MHz 正弦，自相关周期 16，
ratio=1.000，满量程）；STEP3 PASS（0x40：status=0x3C 双通道锁定，err=0）；
STEP4 PASS（0x00/0xF0/0xFF → oos=0xC0，0x0F 在带内锁定属正常）。

**P3 全矩阵**（`reports/rx_delay_scan_20261103/scan_rx_20261103_174546.csv`，dwell=100ms）：

```
          DATA delay (0x006[3:0])
        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f
CLK 0 :  .  .  .  .  .  .  .  .  .  .  .  .  .  .  o  o
CLK 1 :  .  .  .  .  .  .  .  .  .  .  .  .  .  .  .  o
CLK 2 :  o  .  .  .  .  .  .  .  .  .  .  .  .  .  .  .
CLK 3 :  o  o  .  .  .  .  .  .  .  .  .  .  .  .  .  .
CLK 4 :  o  o  o  .  .  .  .  .  .  .  .  .  .  .  .  .
CLK 5 :  o  o  o  o  .  .  .  .  .  .  .  .  .  .  .  .
CLK 6 :  o  o  o  o  o  .  .  .  .  .  .  .  .  .  .  .
CLK 7 :  o  o  o  o  o  o  .  .  .  .  .  .  .  .  .  .
CLK 8 :  o  o  o  o  o  o  o  .  .  .  .  .  .  .  .  .
CLK 9 :  .  o  o  o  o  o  o  o  .  .  .  .  .  .  .  .
CLK A :  .  .  o  o  o  o  o  o  o  .  .  .  .  .  .  .
CLK B :  .  .  .  o  o  o  o  o  o  o  .  .  .  .  .  .
CLK C :  .  .  .  .  o  o  o  o  o  o  o  .  .  .  .  .
CLK D :  .  .  .  .  .  o  o  o  o  o  o  o  .  .  .  .
CLK E :  .  .  .  .  .  .  o  o  o  o  o  o  o  .  .  .
CLK F :  .  .  .  .  .  .  .  o  o  o  o  o  o  o  .  .
```

- 通过带为对角带：(DATA−CLK) mod 16 ≈ 8~14（时钟/数据延迟互补），共 80 个通过点
- **推荐 0x006 = 0x94**（CLK=9, DATA=4，带中心），margin=4 LSB，30s soak 锁定零误码
- 原 COE 值 0x40 在带内但靠边（margin=2）；0x94 余量翻倍
- 是否把 0x94 固化进 COE 由人决定（工具不回写）

## 7. 注意事项与已知风险

- 扫描期间跳频/自检 SPI 被压制，**扫描时保持静态频点**；扫描结束自动释放
- 0x006/0x007 掉电丢失；apply 模式只改运行值，固化需手动改 COE
- 误码计数为"失配事件"级（1 bit 错误会连累后续多拍比对失配后才重同步），对 P/F 判定无影响
- 每点除驻留时间外还有约 6 次 JTAG VIO 事务的固定开销（数十 ms/点），全矩阵约 1~3 分钟
- `.a` 脚本与 COE 存在历史不同步（0x006=0x80 vs 0x40），一切以 COE/ROM 实测为准
- ENSM 寄存器 0x017 读回值**不是**数据口门控的可靠标志（实测 0x1A→0x1A 但数据已复活），
  数据口复活与否以 PRBS 锁定状态为准
- **构建环境（含 ILA/VIO 的工程）**：`opt_design` 会插入 `dbg_hub` 并为每个调试核派生
  `cscript.exe → ISEWrap.js → vrs.exe` 子进程。装了 360 等主动防御的 Windows 上，这一环可能被
  行为拦截，表现为 `Phase 1 Generate And Synthesize Debug Cores` 长时间无进度。判据：run 目录里
  只有 `.queue.rst` / `.begin.rst`，没有 `.end.rst` / `.dcp`，进程列表里**没有 `cscript.exe`**。
  处置：在**自己的 cmd 窗口**里跑 `build.tcl`（弹窗时点「不要阻止」并勾选不再提示），不要在
  Agent/GUI 环境里反复重试——重试既不复现也定位不了问题
- v1.2.1 起 422 透传链与加密网表已从顶层移除，`FPGA_422_TX` 固定输出空闲高电平；需要恢复
  422 数据业务请走受控渠道，见 §9

## 8. 仓库结构（vivado-github-repo 技能规范，模式 A）

```
ad9361-delay-cal/
├── build.tcl          # Mode A 一键重建入口（无 .xpr）
├── src/              # RTL 源码（人写的，不含 IP 生成产物）
│   ├── AD9361/       # AD9361 核心逻辑（含 PRBS 校验器、单音/PRBS 数据源）
│   ├── hop_crt_hdl/  # 频率跳变控制
│   ├── uart/         # UART 子模块（原产品 422 协议栈，本库不再例化，仅参考）
│   └── uart_frame/   # UART 帧层（同上，不纳入构建）
├── constrs/          # XDC 约束（AD9361_IO.xdc；调试核由 mark_debug 自动生成）
├── ip/               # IP 配方（仅 .xci，不含 .gen/.dcp 等产物）
├── data/             # 数据文件（COE/MIF 配置 + FIR 系数）
│   └── coe/          # AD9361 配置 COE 文件集
├── scripts/          # 构建与运行脚本
├── docs/             # 长期沉淀：仓库说明 / 重要结论 / 软件说明 / 踩坑记录 / 规范
├── reports/          # 上板实测证据：每次测试一个子目录（数据 + 图 + 该次测试报告）
├── README.md
├── LICENSE           # MIT
└── .gitignore        # Vivado 规范级 ignore
```

> 文档与报告的目录职责、文件命名及版本管理约定见 `docs/仓库目录职责说明.md`：仓库内文件名不带版本后缀，修订历史由 Git 追溯。

**不入库的内容**（全部可再生或为安装环境特定）：
- `*.runs/` `*.cache/` `*.hw/` `*.gen/` `*.sim/` — Vivado 运行产物
- `*.bit` `*.ltx` `*.mcs` `*.dcp` — 构建输出
- `*.xpr` — 构建产物，不入库；工程由 `build.tcl` 从 `src/` + `ip/*.xci` 重建
- `ip_patch/` — 思丹德厂商补丁（安装环境特定）
- IP 生成产物（`hdl/` `sim/` `synth/` `_stub.v` `_sim_netlist.v`）— 由 .xci 重生成

---

## 9. v1.2.1 变更说明（相对 v1.2.0）

v1.2.0 发布后做过一次「像外部用户一样干净 clone 再编译」的复现验证，结论是**不可复现**：
仓库缺 9 个被 RTL 例化的 IP 配方、缺 `build.tcl`、缺加密网表，README 对 `.xpr` 的说法又自相矛盾。
v1.2.1 一次修完：

**A. 补齐构建入口**
- 新增根目录 `build.tcl`：`create_project` + 显式源清单 + 每 IP 独立目录 + COE 路径运行时改写
  + IP 全局综合（`GENERATE_SYNTH_CHECKPOINT=false`）+ `synth/opt/place/route/bitgen` 全在进程内，
  不派发 OOC 子 run。产物直接落在 `AD9361_CFG.runs/impl_repro/`，与 `scripts/*.tcl` 的查找路径对齐。
- 补齐 4 个被例化但缺失的 IP 配方：`vio_0`（time_slot 的 `dly_time`）、`vio_RF_rx`（顶层 VIO）、
  `vio_tune`（tune 误差/状态）、`fifo_ftw_oco`（FTW 跨时钟 FIFO）。全部为 `xc7a100t`。

**B. 移除加密网表依赖（本次主要设计改动）**
- 删除 `src/edf/DataLinkPhy_Top.v`、`src/lmx2594/lmx2594_top.v` 两个 stub，以及对应的
  `DataLinkPhy_Top.edf` / `lmx2594_top.edf` 加密网表（v1.2.0 也从未提交过它们）。
- `src/AD9361_CFG.v` 删除三处例化：`DataLinkPhy_Top`、`frame_top`（含 422 透传链）、`lmx2594_top`。
  理由：本库只做 9361 与 FPGA 之间的 LVDS 接口 / 采样延迟校准 —— TX 扫描走 9361 内部 PRBS
  发生器（`AD9361TxTypeCtrl: tx_type=4`），RX 扫描走 9361 内部 BIST + `ad9361_prbs_chk`，
  两条链路都不经过该物理层；`lmx2594_top` 则是另一颗 PLL 芯片的配置器，顶层端口与引脚约束
  在 v1.2.0 中早已注释、最终网表里也被优化掉。
- 悬空处置：`s_dac_i/q` 接 0；`time_slot` 的 `i_dac_start/i_dac_end` 接 0（状态机停在默认接收态）；
  `ant_sw` 的 `TR_SEL/TR_SEL_en/resp_pass_done` 接 0（`ANT_SW` 保持默认天线 0，与 v1.2.0 未下发
  422 指令时一致）；`AD9361ProXBand` 的 `i_src_en/i_src/i_zj_en` 接 0。顶层端口与 XDC 引脚**未改动**。
- 因此 `blk_mem_heart`、`fifo_pergen_0`、`vio_1`、`vio_2`、`ila_ant_sw` 这 5 个 IP 不再需要配方
  （前者两个只被 422 帧层引用，后三个在 v1.2.0 中根本没有例化）。
- 删除 `constrs/debug.xdc`：它是上一代自动生成的调试核连接文件，36 条 `connect_debug_port`
  全部绑定在 `frame_top_inst/...` 内部网络上，422 链移除后整文件失效（综合阶段 36 条
  `[Common 17-162] Invalid option value specified for '-nets'`）。删除后由 Vivado 依据源码里的
  `(* mark_debug = "true" *)` 在 `opt_design` 阶段自动重建调试核；上板脚本本来就按探针名
  （`*ch1_adc_i*`）而非核名取 ILA，不受影响。

**C. 文档与脚本对齐**
- §2 构建命令改为 `build.tcl`；§8 修正「`*.xpr` 由 `build_tune.tcl` 重建」这一与实际相反的说法；
  `scripts/build_tx.tcl`、`scripts/build_tune.tcl` 头部标注废弃（依赖本机 `.xpr`），逻辑未改。

**已知限制**
- `src/uart/`、`src/uart_frame/` 是原产品的 422 协议栈源码，顶层已不再例化，`build.tcl` 仍会把它们
  当普通源文件读入（未被例化，不参与综合）。若要重新启用，需同时补回 `blk_mem_heart` /
  `fifo_pergen_0` 两个 IP 配方。
- v1.2.1 的 bit 与 v1.2.0 **功能不一致**（少了 422 数据业务），但 LVDS 扫描/校准路径不受影响；
  变更后的 bit 已在 314A / 314B 上复跑扫描确认。

---
@maintainer Collus Wang, WorkBuddy-GLM   2026-11-04
@remark WorkBuddy-Hy4, Collus Wang       2026-11-13  v1.2.1 发布前修正（见 §9）
