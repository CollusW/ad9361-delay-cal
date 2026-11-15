# K7-325T 双 AD9361 延迟校准 上板操作指南 PA1

> 配套文档: `docs/设计说明_PA1.md`(架构/假设/风险) · 本文档: 按 Step 顺序上板操作的完整手册
> 所有命令都在**用户自己的 cmd 窗口**运行(360 杀软会拦截 AI 侧启动的 Vivado 子进程链)
> Vivado 路径: `D:\Xilinx\Vivado\2019.1` · 工程根: `F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325`

@date 2026-11-11
@author Collus Wang, WorkBuddy-均衡

---

## 0. 操作总览(顺序不可换)

| 阶段 | 命令 | 产物 | 通过判据 |
|---|---|---|---|
| A 编译 | `run_build.bat` | `*.bit` | VIVADO_EXIT=0, 无 DRC error |
| B 上板验证 | `run_p2.bat T` / `run_p2.bat TR` | `reports\p2_*.log` | STEP0~4 全 PASS |
| C RX 扫描 | `run_scan_rx.bat T` / `run_scan_rx.bat TR` | `reports\scan_rx_<chip>_*.csv` | 找到连续锁定带 + 推荐值 |
| D TX 预检 | `run_tx_handcheck.bat T <rx_best>` | `reports\tx_hand_*.log` | STEP1/2/3 全 PASS |
| E TX 扫描 | `run_scan_tx.bat T <rx_best>` | `reports\scan_tx_<chip>_*.csv` | 找到连续锁定带 + 推荐值 |
| F 固化 | (人工改 COE / 现场写寄存器) | 新 COE | — |

`<rx_best>` = 该片 C 阶段扫出的最优 0x006 值(如 0x94), **不要用默认值跑 TX**。

两片 T / TR 相互独立, 每阶段都各跑一遍; 先把 T 片全流程走通再走 TR 更省事。

---

## A. 编译(约 20~40 分钟)

```
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
scripts\run_build.bat
```

- 结束看最后一行 `VIVADO_EXIT=0` 即成功; bit 在工程 `*.runs/impl_1/` 下由脚本自动拷贝使用。
- **若出现 DRC error**(最可能: LVDS → LVDS_25 电平不匹配):
  把 `reports\build_cal.log` 里 ERROR 附近的内容发给阿布, 修改 `constrs/cal_io.xdc` 的 IOSTANDARD 后重跑。
- 编译期间可关掉 360 或将其加入信任目录, 防止拦截。

## B. P2 上板验证(每片 3~5 分钟)

**前提**: 板卡上电 + JTAG 已连 + A 阶段 bit 已生成。

```
scripts\run_p2.bat T
scripts\run_p2.bat TR
```

脚本依次执行 STEP0(调试核/时钟) → STEP1(SPI 控制环 + COE 分配) → STEP1.5(ENSM 引脚接管) → STEP1.75(BIST PRBS 通道映射) → STEP2(BIST 单音 + ILA) → STEP3(基线零误码) → STEP4(反证), 全部 PASS 则链路健康。

### B 失败决策树(按失败点处理)

**STEP0 FAIL**(refresh 反复失败):
- 检查 JTAG 线/驱动; 确认板上电; 换 USB 口。
- 仍失败 → dbg_hub 挂的 clk_cfg 40M 有问题, 联系阿布改 `constrs/dbg_hub.xdc`。

**STEP1 FAIL**(读 0x006 ≠ 0x08):
- SPI 四线连接/上电时序问题, 或 COE 配置状态机没跑完(上电后等 5s 再跑脚本)。
- **读 0x002 可判断 COE 分配**: 0x52=1T1A、0x92=1T2A(两片 COE 唯一差异)。若 T 片读出 0x92 而 TR 片读出 0x52, 说明假设 4 反了, 交换 `scripts/build_cal.tcl` 顶部 `COE_T / COE_TR` 变量重建。

**STEP1.75 FAIL**(PRBS 不锁定)—— 这是**核心裁决点**, 脚本会自动探测 9 个候选 0x006 值; 全部失败时按优先级翻参数重建:
1. **假设 1 时钟频率反了**(DATA_CLK=256MHz 而非 128): `scripts/build_cal.tcl` 顶部 `DATA_CLK_MHZ` 128→256 重建。征兆: STEP0 MMCM 可能 lock 但数据口全乱。
2. **假设 2 P0/P1 方向反了**(P0=RX 而非 P1=RX): `src/cal_top.v` 里 `RX_IS_P0_T`/`RX_IS_P0_TR` 参数 0→1 重建。
3. **假设 3 帧极性反了**: `RX_WRD_INV_*` / `TX_WRD_INV_*` 0→1 重建(先 RX, TX 在 D/E 阶段再裁)。
4. 以上都不行 → 把 `reports\p2_*.log` 发阿布, 用 ILA 抓 `ch1_adc_i/q` 原始数据离线分析。

> 每次翻参数后: 重跑 A(编译) → B(验证), 直至 STEP1.75 PASS。
> 314 经验: 三块板全部落在假设默认值上, 大概率一次过。

**STEP2 单音判正弦**(可选, 已导出 csv 时):
```
D:\Xilinx\Vivado\2019.1\bin\.. (任意 python) python scripts\p2_check_tone.py <csv路径>
```
看 16 样点/周期正弦形状即测量环 OK。

## C. RX delay 扫描(每片约 10~20 分钟)

```
scripts\run_scan_rx.bat T
scripts\run_scan_rx.bat TR
```
可选参数: `run_scan_rx.bat <chip> <dwell_ms> <soak_s> <mode>`, 例 `run_scan_rx.bat T 100 30 apply`。
- 默认 `report` 模式: 扫 0x006 全矩阵(0x00~0xFF), 找连续锁定带, 结束**还原原值 0x08**, 只出报告。
- `apply` 模式: 结束把推荐值写进 0x006(掉电丢失, 不回写 COE)。
- 产物 csv: `reports\scan_rx_<chip>_<时间戳>.csv`, 控制台同时打印矩阵与推荐值。
- **记下每片的推荐值**(下阶段要用), 报告发阿布归档。

## D. TX 回环手工预检(每片 2~3 分钟, 必须先于 E)

```
scripts\run_tx_handcheck.bat T <rx_best_T>
scripts\run_tx_handcheck.bat TR <rx_best_TR>
```
例: `run_tx_handcheck.bat T 0x94`。
- STEP1 链路活性: 数字回环(0x3F5 bit0=1) + FPGA 发 PRBS(tx_type=4) + RX 固化最优值, 候选 0x007 点上应锁定。
- STEP2 好坏可辨: 坏点(0x007=0x00)应失锁——证明测试有效, 不是"永远锁定"的假象。
- STEP3 交叉验证: TX delay 变化不影响 RX。
- FAIL 处置: 若 STEP1 全候选点不锁定, 先确认 C 阶段 rx_best 传对; 再怀疑 `TX_WRD_INV` 极性, 翻参重建后从 A 重跑。

## E. TX delay 扫描(每片约 10~20 分钟)

```
scripts\run_scan_tx.bat T <rx_best_T>
scripts\run_scan_tx.bat TR <rx_best_TR>
```
可选参数同 C: `<dwell_ms> <soak_s> <mode>`。
- 原理: RX 0x006 固化到该片最优值, 扫 0x007(高 4bit FB_CLK / 低 4bit TX DATA), 出错归因 TX 侧。
- 314 三板实测推荐 0x007=0x4A, 可对照参考。
- 产物: `reports\scan_tx_<chip>_<时间戳>.csv` + 推荐值。

## F. 结果固化(扫描全部完成后)

扫描出的 (0x006, 0x007) 推荐值是**寄存器现值, 掉电丢失**。固化方式二选一:
1. **改 COE 重新生成**(推荐, 长期方案): 把两片 COE 第 826 行(0x006)与对应 0x007 行的数值改为推荐值, 供量产/正式工程使用——发给阿布执行并复验。
2. **现场写寄存器**(临时): 上电后经 VIO-SPI 写 0x006/0x007, 掉电即失。

### 交付物归档
扫完后把 `reports\` 下的 log/csv 全部发给阿布, 产出 `00_Output\校准总结报告_PA1.md`(两片推荐值 + 锁定带矩阵 + COE 固化建议)。

---

## 附: 常见问题

- **脚本卡住不动**: 看 `reports\*.log` 末尾; hw_server 未起时脚本会自动 `connect_hw_server`, 卡死多半是 JTAG 驱动, 重插/换口。
- **中途断电/断 JTAG**: 直接重跑当前阶段脚本, 所有脚本结束都会复原寄存器与引脚, 幂等。
- **两片结果差异大**: 正常, 各自独立标定; 若一片始终不锁定, 疑硬件(焊接/时钟), 用 STEP2 单音 csv 对比。

---

## 附录 B: 编译期踩坑记录 (2026-11-12 首次构建实录)

| # | 现象 | 根因 | 处置 |
|---|---|---|---|
| 1 | IP 配置阶段 `ERROR: [Vivado 12-4371] Cannot find parameter 'Write_WidthA'` | blk_mem_gen **v8.4** 参数名带下划线: `Write_Width_A` / `Write_Depth_A` | 已改 build_cal.tcl |
| 2 | clk_wiz 只出 1 路时钟 (两条 WARNING 被忽略) | **NUM_OUT_CLKS 是派生禁用参数**, 不可直接写 | 改 `CONFIG.CLKOUT2_USED {true}`, 且分两步 set_property 让它先于频率生效 |
| 3 | 综合瞬间失败 `A valid license was not found for feature 'Synthesis' and/or device 'xc7k325t'` | 本机仅装了 2014.02 版老 license; 314 工程用的是 **xc7a100t(WebPACK 免费)**, 新板 **xc7k325t 需付费 license** | 用户补装 2019.1 可用 license 后通过 |
| 4 | bitgen 被 `DRC NSTD-1` 阻断: 14 个单端脚 IOSTANDARD=DEFAULT | **Vivado XDC 不支持 `foreach`** (报 `CRITICAL WARNING [Designutils 20-1307]` 并被忽略), 循环里的 IOSTANDARD 全部丢失 | cal_io.xdc 全部改为显式逐条赋值, 文件中已注明禁用 foreach |

### 保持时间(hold)说明
布线报告 WNS=+1.43ns(建立时间合格), WHS=-0.43ns / 16 个端点保持违例, 全部落在同一条路径族:
`tx_frame = i_clk_smp` (64M 时钟网直接当半字选择数据) → `tx_data_l_reg[*]` (128M 域)。
- 与 314 同构, 314 三板实测可用; 保持违例**不阻断 bitgen**。
- 本次已把实现策略换成 `Performance_ExplorePostRoutePhysOpt` (布线后物理优化, 专修 hold)。
- 若上板后 TX PRBS 抖动/半字错乱 (D 阶段 tx_handcheck STEP1 反复不锁), 则改 RTL: 把半字选择改为 clk_data 域 2 分频寄存器产生, 消除时钟网当数据用的路径。
