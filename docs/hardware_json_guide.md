# AD9361 板级硬件描述 JSON 填写说明

## 1. 这份文件是什么

`hardware/<board>.json` 是一块板子的**板级设计事实唯一真值**：FPGA 器件、系统晶振、每片 AD9361 的管脚、电平、回环通道、初始化配置源、LVDS 接口档位。

上下游关系：

```
原理图 / 软硬件接口文档 / 旧 XDC / 历史 COE      （人读，AI 也可读；工具不解析）
          │ 人工或 AI 编写
          ▼
hardware/<board>.json      板级事实（本文件定义）
tests/<board>_<sn>.json    某块板某 SN 的测量结论与测试参数（可选）
          │ 校验（Schema + 交叉检查）
          ▼
生成 wrapper RTL · XDC · clk_wiz · 初始化 ROM · build.tcl · boards/<board>.cfg
          │ Vivado 2019.1 batch 编译
          ▼
        bit / ltx → 一键校准 → runs/<时间戳>/ → HTML 报告
```

配套文件：

| 文件 | 作用 |
|---|---|
| `hardware/schema/hardware.schema.json` | 本契约的 JSON Schema（draft-07），机器校验用 |
| `tests/schema/test_profile.schema.json` | 测试输入 JSON 的 Schema |
| `hardware/examples/314.json` | 单片机真实样例（管脚取自 `constrs/AD9361_IO.xdc`） |
| `hardware/examples/133.json` | 双片板骨架（HDL/XDC 不在本仓库，管脚全为 `UNVERIFIED`） |
| `hardware/examples/template.json` | 最小可填模板，键名齐全，照着替换值即可 |

本文档只描述**格式与填写方法**。工具不会从原理图自动生成 JSON，也不会静默修正填错的值。

---

## 2. 字段总表

列含义：**必填**＝板级差异，缺一不可；**来源**＝人应从哪份资料取值。所有字段都必须带 `description`（在 Schema 里），不在表里的键一律不允许出现（`additionalProperties: false`）。

### 2.1 顶层与 board

| 字段 | 必填 | 取值来源 | 说明 |
|---|---|---|---|
| `schema_version` | 是 | 固定值 | `"1.0"` 或 `"1.1"`；`1.1` 增加可选辅助管脚与 `aux_io`，缺省字段按默认处理 |
| `board.id` | 是 | 项目命名 | 板型编号，`^[A-Za-z0-9_-]+$`；直接用于目录/文件名与 `boards/<id>.cfg` |
| `board.description` | 否 | 人写 | 板卡说明，仅展示 |
| `board.fpga.part` | 是 | 原理图 / Vivado 工程 | 完整 part，含封装与速度等级，如 `xc7a100tcsg324-2`；`xc7a100t` 建不了工程 |
| `board.fpga.top` | 否 | 人定 | wrapper 顶层名；缺省 `board_top`。**不能写 `AD9361_CFG`**——那是被例化的核心模块名 |
| `board.fpga.system_clock.pin` | 是 | XDC `PACKAGE_PIN` / 原理图 | 板载晶振管脚，314 为 `E3` |
| `board.fpga.system_clock.iostandard` | 是 | XDC `IOSTANDARD` | 如 `LVCMOS33` |
| `board.fpga.system_clock.freq_mhz` | 是 | 原理图 / 晶振丝印 | 单位 MHz，314 为 40.0；**不能**从采样率推 |
| `board.constraints.xdc[]` | 否 | 仓库路径 | 有历史 XDC 时填，用于生成后一致性校验与追溯；**新板没有 XDC 可整段省略**，管脚以本 JSON 为准 |

#### 2.1.1 board.aux_io[]（可选，schema 1.1）

只登记板级独立信号（射频开关使能、422、GPS UART 等），**不参与 delay 测试功能**。声明后 wrapper 会引出同名顶层端口：`output` 由常量驱动，`input` 仅供观测。

| 字段 | 必填 | 说明 |
|---|---|---|
| `aux_io[].name` | 是 | 合法 Verilog 标识符，全局唯一；直接作为 wrapper 端口名 |
| `aux_io[].pin` | 是 | FPGA 物理管脚，格式同 9361 管脚 |
| `aux_io[].iostandard` | 是 | 该管脚电平，如 `LVCMOS33`、`LVCMOS18` |
| `aux_io[].direction` | 是 | `input`（外部 → FPGA）或 `output`（FPGA → 外部） |
| `aux_io[].default` | output 必填 | 输出常量，0 或 1；`input` 不得填写 |
| `aux_io[].description` | 否 | 仅作注释与报告展示 |

示例（331B 片段）：

```json
"aux_io": [
  { "name": "R_RF1_EN", "pin": "AA13", "iostandard": "LVCMOS33",
    "direction": "output", "default": 0, "description": "射频开关通道 1" },
  { "name": "FPGA_422_RX0", "pin": "Y12", "iostandard": "LVCMOS33",
    "direction": "input", "description": "RS422_0 接收" }
]
```

### 2.2 ad9361.instances[]

| 字段 | 必填 | 取值来源 | 说明 |
|---|---|---|---|
| `instances[].id` | 是 | 人定 | 合法 Verilog 标识符 `^[A-Za-z_][A-Za-z0-9_]*$`；直接作 RTL 实例名，默认 `AD9361_1`、`AD9361_2` |
| `instances[].label` | 否 | 人定 | 展示名，任意字符（`AD9361-1 主片`），只进报告，不进 RTL |
| `pins.data_clk.p` / `.n?` | 是（`p`）/ 否（`n`） | XDC / 原理图 | AD9361 → FPGA 数据时钟差分对；`n` 可省，工具按 `p` 自动配对 |
| `pins.fb_clk.p` / `.n?` | 是（`p`）/ 否（`n`） | XDC / 原理图 | FPGA → AD9361 TX 随路时钟差分对 |
| `pins.rx_frame.p` / `.n?` | 是（`p`）/ 否（`n`） | XDC / 原理图 | RX 帧同步差分对 |
| `pins.tx_frame.p` / `.n?` | 是（`p`）/ 否（`n`） | XDC / 原理图 | TX 帧同步差分对 |
| `pins.rx_d.p[6]` / `.n?[6]` | 是（`p`）/ 否（`n`） | XDC / 原理图 | RX 数据 6 对差分，下标即位序 |
| `pins.tx_d.p[6]` / `.n?[6]` | 是（`p`）/ 否（`n`） | XDC / 原理图 | TX 数据 6 对差分，下标即位序 |
| `pins.spi.{csn,sclk,sdin,sdout}` | 是 | XDC / 原理图 | SPI 四线，单端 |
| `pins.reset` / `enable` / `txnrx` | 是 | XDC / 原理图 | 复位 / RX 使能 / 收发方向，单端 |
| `pins.en_agc` / `sync_in` | 否 | 软硬件交互文档 | 辅助控制脚；声明后 wrapper 输出常量，默认 `en_agc=1`、`sync_in=0` |
| `pins.clk_out` | 否 | 软硬件交互文档 | 9361 → FPGA 观测时钟，仅引出，不参与校准 |
| `pins.ctrl_in.p[4]` | 否 | 软硬件交互文档 | FPGA → 9361 的 CTRL_IN[3:0]，必须恰好 4 个 |
| `pins.ctrl_out.p[8]` | 否 | 软硬件交互文档 | 9361 → FPGA 的 CTRL_OUT[7:0]，必须恰好 8 个 |
| `instances[].pin_levels.en_agc` / `.sync_in` | 否 | 人定 | 已声明对应管脚时的常量电平，只能是 0/1；默认 1/0 |
| `instances[].iostandard.lvds` | 否 | XDC | 默认 `LVDS_25` |
| `instances[].iostandard.cmos` | 否 | XDC | 默认 `LVCMOS25`；**不可用 `LVCMOS33`**（UG-570：SPI/控制脚由 VDD_INTERFACE 供电，该域上限 2.5 V；3.3 V 仅属 VDD_GPO） |
| `instances[].loopback.tx_channel` | 是 | 原理图 / 接口文档 | 数字回环 TX 侧物理通道，0..3，决定 `0x003` |
| `instances[].loopback.rx_channel` | 是 | 原理图 / 接口文档 | 数字回环 RX 侧物理通道，0..3，决定 `0x002`；与 tx 相同才闭环 |
| `instances[].init` | 否 | 人定 | 整段可省；省略表示不注入初始化序列（仅链路诊断），报告会显著标注 |
| `instances[].init.file` | 是（有 init 时） | 仓库路径 | 初始化文件路径，如 `data/coe/xxx.coe`；工具只引用不解析 |
| `instances[].init.declares.sample_rate_msps` | 是 | COE 出处 | 必须与 `interface.sample_rate_msps` 一致 |
| `instances[].init.declares.duplex` | 是 | COE 出处 | 必须与 `interface.duplex` 一致 |
| `instances[].init.declares.mode` | 是 | COE 出处 | 阶段 1 固定 `LVDS` |

### 2.3 ad9361.interface

| 字段 | 必填 | 取值来源 | 说明 |
|---|---|---|---|
| `mode` | 是 | 接口文档 | 阶段 1 只允许 `LVDS` |
| `duplex` | 否 | 接口文档 | `1R1T` / `2R2T`，**默认 `2R2T`**；显式填写须与 `rate_profile`、`declares` 一致 |
| `rate_profile` | 是 | 档位表 | `50.0_2R2T` / `61.44_2R2T` / `64.0_2R2T` |
| `sample_rate_msps` | 是 | 接口文档 | 单位 MSPS，与档位、COE declares 交叉校验 |
| `data_clk_mhz` | 是 | 板级设计 | DATA_CLK 频率，314 为 200.0 |
| `fb_clk_mhz` | 是 | 板级设计 | FB_CLK 频率，314 为 200.0 |

### 2.4 clocking 与 test

| 字段 | 必填 | 取值来源 | 说明 |
|---|---|---|---|
| `clocking.internal[].name` | 否 | 板级设计 | 内部派生时钟名，必须合法 Verilog 标识符 |
| `clocking.internal[].freq_mhz` | 否 | 板级设计 | 单位 MHz；不写则由工具按档位预置 |
| `test.jtag_freq_mhz` | 否 | 默认 5 | JTAG 默认频率，MHz |
| `test.jtag_freq_fallback_mhz[]` | 否 | 默认 `[3, 1]` | 降速重试档位（5→3→1），每次尝试都记录 |
| `test.soak_s` | 否 | 默认 30 | 推荐点精验时长，秒 |
| `test.temp_sensors[]` | 否 | 默认 `[]` | AD9361 内部温度传感器名；空表示未部署，记 `NOT_MEASURED` |
| `test.temp.read_before` | 否 | 默认 `true` | 扫描前采一次温度 |
| `test.temp.read_after` | 否 | 默认 `true` | 扫描结束后采一次温度 |
| `test.temp.reread_count` | 否 | 默认 0 | 终点后复读次数 |
| `test.temp.reread_delay_s` | 否 | 默认 30 | 复读前等待，秒 |

### 2.5 测试输入 JSON（tests/<board>_<sn>.json）

| 字段 | 必填 | 说明 |
|---|---|---|
| `schema_version` | 是 | `"1.0"` |
| `board_id` | 是 | 必须与硬件 JSON 的 `board.id` 配对 |
| `sn` | 是 | 板卡序列号，进报告与结果目录 |
| `operator` | 否 | 操作人，可为空串 |
| `delay.rx_default` | 是（可为 null） | `0x006` 默认值；null 回退 COE 内写入值 |
| `delay.tx_default` | 是（可为 null） | `0x007` 默认值；null 回退 COE 内写入值 |
| `delay.bad_point` | 是（可为 null） | 负对照坏点；null 则负对照标 `NOT_RUN` |
| `delay.sanity_candidates[]` | 是（可为空数组） | 预检候选点 |
| `expected.reg_006` / `reg_007` | 是（可为 null） | 期望读回值；null 回退 COE 内写入值，解析失败则报错要求显式提供 |

---

## 3. 三类字段

**必填（板级差异，缺一不可）**：`board.id`、`board.fpga.part`、`board.fpga.system_clock.*`、`instances[].id`、`pins.*`、`loopback.*`、`interface.mode` / `rate_profile` / `sample_rate_msps` / `data_clk_mhz` / `fb_clk_mhz`。填不全或自相矛盾时，校验直接失败，不产出半可用工程。

**可推导（工具算，人不填，故 Schema 里没有这些键）**：

- `probe_prefix`：由实例 `id` 派生，如 `*AD9361_1/`
- 顶层端口名、端口映射、探针映射
- `FIRMWARE_GLOB`、固件路径、ltx 回退路径
- clk_wiz 输入/输出参数、MMCM 倍频分频
- ROM 深度（由 COE 行数算出）
- `boards/<board>.cfg` 的全部键

**可选（有则覆盖默认，无则回退）**：`board.description`、`board.fpga.top`、`board.constraints.xdc[]`（缺省＝完全按 `pins` 生成）、`board.aux_io[]`、`iostandard.*`、`pins.en_agc/sync_in/clk_out/ctrl_in/ctrl_out`、`instances[].pin_levels`、`clocking.internal[]`、`test.*`、`instances[].label`、`instances[].init`（整段可省＝不注入初始化序列）、`interface.duplex`（默认 `2R2T`）。

**明确不属于硬件 JSON**：`RX_DEFAULT`、`TX_DEFAULT`、`BAD_POINT`、`SANITY_CANDIDATES`、`LEGACY_*`。它们是某块板某个 SN 的测量结论，写进 `tests/<board>_<sn>.json`。

---

## 4. 实例命名规则

`id` **本身就是 RTL 实例名**，因此必须完全符合 Verilog 标识符：`^[A-Za-z_][A-Za-z0-9_]*$`。校验在生成前拦截，不做静默替换、截断或转义。

| 错误写法 | 报错原因 | 正确写法 |
|---|---|---|
| `AD9361-1` | 含连字符 | `id: "AD9361_1"`，展示名写 `label: "AD9361-1"` |
| `主片` | 含中文 | `id: "AD9361_1"`，`label: "主片"` |
| `1` | 数字开头 | `id: "AD9361_1"` |
| `1st_chip` | 数字开头 | `id: "chip_1"` |
| `` (空串) | 空标识 | `id: "AD9361_1"` |
| `ad9361 1` | 含空格 | `id: "AD9361_1"` |
| `module` / `reg` / `wire` | Verilog 保留字 | `id: "AD9361_1"` |
| `AD9361Lvds2R2T` | 与既有模块同名 | `id: "AD9361_1"` |

其它约束：

- `id` 在同一次描述内唯一；
- `id` 仅作标识，**不承载 TX/RX 方向语义**；选片、回环、探针、扫描顺序全由字段驱动；
- 多个实例用 `AD9361_1`、`AD9361_2` 递增，不要用 `T` / `TR` 这类业务名（需要保留历史称谓就写进 `label`）；
- 顶层名 `board.fpga.top` 与内部时钟名 `clocking.internal[].name` 同样受标识符规则约束。

---

## 5. `UNVERIFIED` 哨兵值

含义：**这个管脚/器件号还没从原理图或 XDC 核实**。它是显式的"我不知道"，不是占位符，也不是可以蒙混过关的值。

- 允许出现的位置：所有管脚字段（`pin`、`p/n`、`rx_d/tx_d` 元素）、`board.fpga.part`、`board.fpga.system_clock.iostandard`、`board.constraints.xdc[]` 的元素；
- 不允许出现的位置：频率、采样率、通道号、`id`；
- 为什么生成阶段会拒绝：生成器要把每个值写成 `PACKAGE_PIN` / `part`，`UNVERIFIED` 不是合法管脚或器件号，编译必然失败。因此校验器会在生成前直接报字段路径，要求先补齐。

133 样例是真实案例：它的 HDL 与 XDC 不在本仓库，因此 `part`、所有管脚、晶振电平都写 `UNVERIFIED`，只能用 `--stage parse` 过结构校验，`--stage gen` 会逐项拒绝。补齐方法见 §8 与 §12。

---

## 6. 初始化序列引用

`init` 是**可选**段。软件核心能力是生成基础配置文件，初始化序列作为可替换输入；工具只引用文件，不关心它由谁、用什么工具生成。

| 情况 | 写法 | 行为 |
|---|---|---|
| 有初始化文件 | `"init": { "file": "...", "declares": { ... } }` | 引用该文件生成 ROM，并用 `declares` 与 `interface` 交叉校验 |
| 不注入 | 整段省略 | 工程照样生成编译，仅用于纯链路诊断；报告显著标注"未注入初始化序列" |

要点：

- `file` 必须指向仓库内真实存在的文件，如 `data/coe/xxx.coe`；
- `declares` 三项必须与 `ad9361.interface` 完全一致（采样率、duplex、mode）。例如文件声明 61.44 MSPS 而 `interface.sample_rate_msps` 写 50，校验失败，不静默采用任一方；
- 工具不解析寄存器语义；14 KB 寄存器表只引用不解析，工具不会去读 `0x006/0x007` 的写入值来猜意图（测试输入 JSON 的 `expected` 为空时才会回退读该文件）；
- **不设 `source` 字段**：文件是 COE 还是 ADI 工具导出，属于"参数怎么来的"，不进 JSON。阶段 2 对接 ADI 官方工具时也只需给出文件路径。

---

## 7. 速率档位表（阶段 1）

| `rate_profile` | 采样率 | 典型板 | DATA_CLK（2R2T 下 4×fs） | 说明 |
|---|---|---|---|---|
| `50.0_2R2T` | 50.0 MSPS | 314 | 200.0 MHz | 历史已验证，回归基线 |
| `61.44_2R2T` | 61.44 MSPS | 新板默认 | 245.76 MHz | 新板缺省档位 |
| `64.0_2R2T` | 64.0 MSPS | 133 | 128.0 MHz（该板按 1T1R 拓扑取 2×fs） | 历史已验证，回归基线 |

- 阶段 1 **只认这三档**：`sample_rate_msps` 写 60.0 或档位名自造，会报"阶段 1 仅支持已登记档位"，不会猜参数；
- 档位里含 `clk_wiz` 参数，属于工具派生，人不填；
- `data_clk_mhz` / `fb_clk_mhz` 必须按板级实际填写，工具只做一致性校验，不按公式替你臆造。

---

## 8. 从 XDC 取管脚的实操步骤

方式一：直接抄 XDC 行。看到

```tcl
set_property PACKAGE_PIN P4 [get_ports AD9361_X_DATA_CLK_P]
set_property PACKAGE_PIN {AD9361_X_P1_D_P[0]} ...
```

就把 `P4` 填进 `pins.data_clk.p`，把 `AD9361_X_P1_D_P[0]` 对应到 `pins.rx_d.p[0]`。

方式二：在 Vivado Tcl Console 里反查（工程已打开时）：

```tcl
get_property PACKAGE_PIN [get_ports AD9361_X_DATA_CLK_P]
get_property IOSTANDARD  [get_ports AD9361_X_DATA_CLK_P]

# 一次列出所有以 AD9361_X_ 开头的端口及其管脚
foreach p [get_ports AD9361_X_*] {
    puts "[get_property NAME $p] -> [get_property PACKAGE_PIN $p] ([get_property IOSTANDARD $p])"
}
```

注意：

- 端口方向要与数据方向对得上：314 的 `P0` 是 output（TX 数据）、`P1` 是 input（RX 数据），`P0_D_P` 填 `tx_d.p`，`P1_D_P` 填 `rx_d.p`；
- 差分对**只填 `p` 即可**：Vivado 对 LVDS 差分口只接受 `_P` 的 `PACKAGE_PIN`，`_N` 会按器件配对表自动落到相邻管脚。`n` 字段可省；确有必要显式指定时才填，不要为了"填满"去猜 N 端管脚；
- 位序按 XDC 的下标抄，不要自行反转。

---

## 9. 常见填错示例

| # | 错误写法 | 正确写法 | 报错预期 |
|---|---|---|---|
| 1 | `"id": "AD9361-1"` | `"id": "AD9361_1"`（展示名写 `label`） | `ad9361.instances[0].id: 必须是合法 Verilog 标识符；展示名请写 label` |
| 2 | `"part": "xc7a100t"` | `"part": "xc7a100tcsg324-2"` | `board.fpga.part: 必须是完整 part（含封装与速度等级）` |
| 3 | `"pin": "E3 "`（尾随空格）或 `"pin": "e3"` | `"pin": "E3"` | `board.fpga.system_clock.pin: 不符合管脚格式 ^(UNVERIFIED\|[A-Z]{1,2}[0-9]{1,3})$` |
| 4 | `"rx_d": { "p": ["L6","K5","M3","U1","N2"] }` | 补满 6 项：`[..., "L1"]` | `pins.rx_d.p: 数组长度必须为 6` |
| 5 | `"loopback": { "tx_channel": 2 }` | `{ "tx_channel": 2, "rx_channel": 2 }` | `loopback.rx_channel: 必填字段缺失` |
| 6 | `"init": {}` 缺 `file` | 补 `"file"` 与 `declares`，或整段删掉 | `init: 必填字段 file 缺失` |
| 7 | `interface.sample_rate_msps = 50` 而 `declares.sample_rate_msps = 61.44` | 两处统一（并同步 `rate_profile`） | `init.declares.sample_rate_msps: 与 interface.sample_rate_msps 不一致` |
| 8 | `"rate_profile": "60.0_2R2T"` | 选已登记档位，如 `61.44_2R2T` | `ad9361.interface.rate_profile: 阶段 1 仅支持已登记档位` |
| 9 | `"xdc": ["constrs/不存在.xdc"]` | 改真实路径，或整段删掉（新板无 XDC 时） | `board.constraints.xdc[0]: 文件不存在` |
| 10 | 多加一个 `"probe_prefix": "*AD9361_1/"` | 删掉；工具派生 | `Additional properties are not allowed ('probe_prefix' was unexpected)` |
| 11 | `"temp_sensors": "AD9361_1_c114"` | `["AD9361_1_c114"]` | `test.temp_sensors: 类型应为 array` |
| 12 | 两实例都用 `"id": "AD9361_1"` | 第二个改 `AD9361_2` | `ad9361.instances[1].id: 实例标识重复` |

一次校验会**列出全部违规字段路径**，不是逐个报错；修完一次跑完即可。

---

## 10. 结果状态语义

| 状态 | 含义 |
|---|---|
| `PASS` | 判据全部满足（零误码 + 锁定 + 无 oos，Soak 与负对照均符合预期） |
| `FAIL` | 明确不满足判据（有误码、推荐点 Soak 出错、负对照意外通过） |
| `PARTIAL` | 部分实例/部分阶段完成，其余因故未完成，已完成部分通过 |
| `ERROR` | 工具或流程执行失败（固件、JTAG、脚本异常），不是被测硬件的结论 |
| `INCONCLUSIVE` | 数据不足以判定（锁定信息缺失、数据缺失、置信不够） |
| `NOT_RUN` | 该项未执行（如未提供 `bad_point`，负对照记 `NOT_RUN`） |
| `UNVERIFIED` | 配置/硬件事实未核实（JSON 里留哨兵值，或未与原始 XDC 比对） |
| `NOT_MEASURED` | 已执行但读不到值（温度传感器缺失、`0x037` 读失败） |

铁律：`NOT_RUN` 与 `INCONCLUSIVE` **永不计入 PASS**；配置值、读回值、实测值、未测量值分栏呈现。

---

## 11. 运行目录结构

每次一键运行生成 `runs/<YYYYmmdd_HHMMSS>/`：

```
runs/20261205_143000/
├── manifest.json               规范化硬件模型 + 哈希（board/tests/生成物/固件）
├── run_record.jsonl            统一时间线（逐行一次事件）
├── precheck.json               预检结果：固件/JTAG/探针隔离/BBPLL/ENSM/RX 活性
├── identity.json               0x037 Product ID + Rev、FPGA IDCODE（可选 Device DNA）
├── rx_matrix_AD9361_1.csv      RX 16×16 逐点数据（每实例一份）
├── tx_matrix_AD9361_1.csv      TX 16×16 逐点数据
├── summary.json                推荐值、余量、Soak、负对照、复原状态、总结论
├── logs/                       Vivado / Tcl 原始日志
└── report.html                 自包含 HTML 报告（可由 report.py 重出）
```

`run_record.jsonl` 是唯一时间线：预检项、配置快照、**温度事件（扫描前 / 扫描后 / 复读）**、各阶段起止、推荐值、Soak、负对照、状态复原、结论都写在里面，每行一个带时间戳与阶段标签的事件。**温度不单独建文件**；逐点 256 格矩阵因体量大才单独存 CSV，统一记录里只保存其文件引用与摘要。

---

## 12. 未确认项与已知取舍

| 项 | 现状 | 影响 |
|---|---|---|
| 314 的 `_N` 管脚（data_clk / fb_clk / rx_frame / tx_frame / rx_d[6] / tx_d[6]） | `constrs/AD9361_IO.xdc` 只给 `_P` 写了 `PACKAGE_PIN`，`_N` 仅有 `IOSTANDARD` 行 | **不是缺口**：LVDS 差分口的 N 端由 Vivado 按配对表自动放置，样例中已省略 `n` 字段，不影响生成 |
| 314 的 `data_clk_mhz` / `fb_clk_mhz` | 依据 `README.md`（"LVDS 2R2T，DATA_CLK 200 MHz，Rx 50 MSPS"）、`ip/ClockGenX.xci`（`C_PRIM_IN_FREQ=200`、`C_MMCM_CLKIN1_PERIOD=5.000`）与 `src/AD9361/AD9361Lvds2R2T.v`（`OBUFDS_FB_CLK` 输入即 `i_clk_data`）取 200.0 | `src/ClockGen.v` 的端口注释写 160 MHz，属历史遗留注释，与 IP 实际参数不符，已在样例中按实测/IP 取值 |
| 314 的 `loopback` | 单片板无跨通道回环对齐（`boards/314.cfg` 无 `LOOPBACK_*`），两处填 0 | 只作占位，不参与对齐；报告要写明"单片板不做回环对齐" |
| 133 全部管脚、`part`、`xdc` | HDL 与 XDC 不在本仓库 | 全部 `UNVERIFIED`，不可生成，仅作结构骨架 |
| 133 的 `system_clock.freq_mhz` | `docs/设计说明_PA1.md` §3 记载 `clk_cfg` 来自 `CLK_SYS_40M`（G22）40 MHz | 填 40.0；`pin` 仍按"管脚未核实"填 `UNVERIFIED`，待补 XDC 后改 `G22` |
| 133 的 `duplex` | 设计说明称每片 1T1R，但阶段 1 档位名只有 `64.0_2R2T` | `duplex` 已改为可省略、默认 `2R2T`，133 按默认走；若确认是 1T1R，需另加 `64.0_1R1T` 档位 |
| 133 的 `loopback` 通道 | 由 `boards/133.cfg` 的 `LOOPBACK_002/003`（`0x52/0x56` → 通道 2，`0x92/0x96` → 通道 3）推断，tx 与 rx 同通道 | 待用实际寄存器读回确认 |
| 133 的 `temp_sensors` | 沿用 `boards/133.cfg` 的历史名 `T_c114/T_c116/TR_c114/TR_c116`；实例 `id` 与历史片名映射为 `AD9361_1 ↔ T`、`AD9361_2 ↔ TR` | 若工具要求传感器名与 `id` 绑定，需在实现阶段统一命名 |
| 331B（XC7Z045 + 双 AD9361 A/B） | `hardware/examples/331B.json` 按《331B_SOC软硬件交互文档》逐脚填写；BANK34 用 `LVCMOS18`，BANK33/35 为 HP bank 用 `LVDS`（不可用 `LVDS_25`） | 只使用 PL，不生成 PS/AXI/处理器；双实例 wrapper 已通过编译、上板寻址与 RX/TX 校准，见 `reports/331B_delay_cal_20261207/测试报告.md` |
| 辅助管脚（`SW_CTRL`/`SW_EN`/`TR_*`/`ANT_SW`/`FPGA_422_*`） | wrapper 中悬空或接常量，不生成 XDC | 对 delay 测试非必需；`FPGA_422_RX` 接 `1'b1` |
| 顶层 RTL | 由工具生成 `rtl/<board.fpga.top>.v`，单/多实例同一模板；缺省 `board_top` | 不得与核心模块 `AD9361_CFG` 同名 |
