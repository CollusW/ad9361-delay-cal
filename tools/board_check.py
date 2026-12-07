#!/usr/bin/env python3
"""AD9361 板级硬件描述 JSON 校验器。

@brief 对 hardware/<board>.json 做 Schema 层与语义层校验，支持 --stage parse|gen 与 --template 骨架输出。
@details 依赖标准库与 jsonschema；一次列出全部字段级违规，通过时打印解析摘要。
@author Collus Wang, TRAE-DeepSeek-V4.1-Flash
@date 2026.12.06
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SCHEMA_PATH = REPO_ROOT / "hardware" / "schema" / "hardware.schema.json"

IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
BOARD_ID_RE = re.compile(r"^[A-Za-z0-9_-]+$")

UNVERIFIED = "UNVERIFIED"
TOLERANCE = 1e-6

RESERVED_WORDS = frozenset(
    """
    module input output inout reg wire logic assign always initial begin end
    if else case endcase for while function endfunction task endtask parameter
    localparam generate endgenerate posedge negedge or and not buf
    """.split()
)

RATE_PROFILES = {
    "50.0_2R2T": (50.0, "2R2T"),
    "61.44_2R2T": (61.44, "2R2T"),
    "64.0_2R2T": (64.0, "2R2T"),
}

DIFF_PINS = ("data_clk", "fb_clk", "rx_frame", "tx_frame", "rx_d", "tx_d")
SINGLE_PINS = ("reset", "enable", "txnrx")
SPI_PINS = ("csn", "sclk", "sdin", "sdout")


def _dict(value) -> dict:
    """把可能是非 dict 的节点安全地当作 dict 使用。"""
    return value if isinstance(value, dict) else {}


def _list(value) -> list:
    """把可能是非 list 的节点安全地当作 list 使用。"""
    return value if isinstance(value, list) else []


def _error(path: str, message: str) -> dict:
    """构造统一错误/警告项。"""
    return {"path": path, "message": message}


def _format_path(parts) -> str:
    """把 jsonschema 的路径片段拼成 JSON 点号 + 数组下标形式。"""
    out = ""
    for part in parts:
        if isinstance(part, int):
            out += f"[{part}]"
        else:
            out += ("." if out else "") + str(part)
    return out


def _join_path(parent: str, name: str) -> str:
    """在已有路径后追加一个字段名。"""
    return f"{parent}.{name}" if parent else name


def _dedupe(items: list) -> list:
    """按 path 去重，保留首次出现（语义层优先于 Schema 层）。"""
    seen = set()
    unique = []
    for item in items:
        if item["path"] in seen:
            continue
        seen.add(item["path"])
        unique.append(item)
    return unique


def _identifier_error(path: str, value: str, kind: str):
    """检查 Verilog 标识符合法性与保留字，返回错误项或 None。"""
    if value == "":
        return _error(path, f"{kind} 不能为空")
    if not IDENT_RE.match(value):
        message = (
            f"{kind} 必须是合法 Verilog 标识符（^[A-Za-z_][A-Za-z0-9_]*$）："
            "不能有连字符、空格、中文或以数字开头"
        )
        if kind == "实例 id":
            message += "；需要展示名请写 label"
        return _error(path, message)
    if value in RESERVED_WORDS:
        return _error(path, f'{kind} "{value}" 是 Verilog 保留字，不能使用')
    return None


def load_schema() -> dict:
    """读取 JSON Schema；缺少 jsonschema 抛 ImportError，找不到 Schema 抛 OSError。"""
    try:
        import jsonschema  # noqa: F401
    except ImportError as exc:
        raise ImportError("jsonschema") from exc
    return json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))


def schema_errors(data, schema) -> list:
    """用 jsonschema 做结构校验，返回中文错误列表。"""
    import jsonschema

    validator = jsonschema.Draft7Validator(schema)
    errors = []
    for err in sorted(validator.iter_errors(data), key=lambda e: [str(p) for p in e.absolute_path]):
        errors.extend(_translate_schema_error(err))
    return errors


def _translate_schema_error(err) -> list:
    """把单条 jsonschema 错误翻译成带字段路径的中文消息。"""
    parent = _format_path(err.absolute_path)
    keyword = err.validator

    if keyword == "required":
        names = re.findall(r"'([^']+)'", str(err.message))
        return [_error(_join_path(parent, name), f'缺少必填字段 "{name}"') for name in names]
    if keyword == "additionalProperties":
        names = re.findall(r"'([^']+)'", str(err.message))
        return [_error(_join_path(parent, name), f'不允许的字段 "{name}"') for name in names]
    if keyword == "type":
        return [_error(parent, f"类型应为 {err.validator_value}")]
    if keyword == "enum":
        return [_error(parent, f"取值 {err.instance!r} 不在允许范围 {list(err.validator_value)}")]
    if keyword == "pattern":
        return [_error(parent, f"不符合格式 {err.validator_value}")]
    if keyword == "const":
        return [_error(parent, f"必须为 {err.validator_value!r}")]
    if keyword == "minItems":
        return [_error(parent, f"数组至少 {err.validator_value} 项")]
    if keyword == "maxItems":
        return [_error(parent, f"数组最多 {err.validator_value} 项")]
    if keyword == "exclusiveMinimum":
        return [_error(parent, f"必须大于 {err.validator_value}")]
    if keyword == "minimum":
        return [_error(parent, f"不得小于 {err.validator_value}")]
    if keyword == "maximum":
        return [_error(parent, f"不得大于 {err.validator_value}")]
    if keyword == "minLength":
        return [_error(parent, "不能为空字符串")]
    return [_error(parent, str(err.message))]


def _pin_entries(pins: dict, base: str) -> list:
    """收集一个实例下所有物理管脚字段，返回 (字段路径, 管脚值) 列表。"""
    entries = []
    for field in DIFF_PINS:
        node = _dict(pins.get(field))
        for side in ("p", "n"):
            value = node.get(side)
            if isinstance(value, str):
                entries.append((f"{base}.{field}.{side}", value))
            elif isinstance(value, list):
                for idx, item in enumerate(value):
                    if isinstance(item, str):
                        entries.append((f"{base}.{field}.{side}[{idx}]", item))
    for field in SINGLE_PINS:
        value = pins.get(field)
        if isinstance(value, str):
            entries.append((f"{base}.{field}", value))
    spi = _dict(pins.get("spi"))
    for field in SPI_PINS:
        value = spi.get(field)
        if isinstance(value, str):
            entries.append((f"{base}.spi.{field}", value))
    for field in ("en_agc", "sync_in", "clk_out"):
        value = pins.get(field)
        if isinstance(value, str):
            entries.append((f"{base}.{field}", value))
    for field in ("ctrl_in", "ctrl_out"):
        values = _dict(pins.get(field)).get("p")
        if isinstance(values, list):
            for idx, item in enumerate(values):
                if isinstance(item, str):
                    entries.append((f"{base}.{field}.p[{idx}]", item))
    return entries


def semantic_errors(data) -> tuple:
    """做 Schema 表达不了的语义校验，返回 (errors, warnings)。"""
    errors = []
    warnings = []

    board = _dict(data.get("board"))
    board_id = board.get("id")
    if isinstance(board_id, str) and not BOARD_ID_RE.match(board_id):
        errors.append(_error("board.id", "板型编号只允许字母、数字、下划线和连字符"))

    fpga = _dict(board.get("fpga"))
    top = fpga.get("top")
    if isinstance(top, str):
        problem = _identifier_error("board.fpga.top", top, "顶层名")
        if problem:
            errors.append(problem)

    clocking = _dict(data.get("clocking"))
    for idx, item in enumerate(_list(clocking.get("internal"))):
        name = _dict(item).get("name")
        if isinstance(name, str):
            problem = _identifier_error(f"clocking.internal[{idx}].name", name, "内部时钟名")
            if problem:
                errors.append(problem)

    ad9361 = _dict(data.get("ad9361"))
    interface = _dict(ad9361.get("interface"))
    instances = _list(ad9361.get("instances"))

    seen_ids = {}
    pin_owner = {}
    sysclk_pin = _dict(fpga.get("system_clock")).get("pin")
    if isinstance(sysclk_pin, str) and sysclk_pin != UNVERIFIED:
        pin_owner[sysclk_pin] = (-1, "board.fpga.system_clock.pin")
    for idx, raw in enumerate(instances):
        instance = _dict(raw)
        instance_id = instance.get("id")
        if isinstance(instance_id, str):
            problem = _identifier_error(f"ad9361.instances[{idx}].id", instance_id, "实例 id")
            if problem:
                errors.append(problem)
            elif instance_id in seen_ids:
                errors.append(
                    _error(
                        f"ad9361.instances[{idx}].id",
                        f'实例标识 "{instance_id}" 与 ad9361.instances[{seen_ids[instance_id]}].id 重复',
                    )
                )
            else:
                seen_ids[instance_id] = idx

        pins = _dict(instance.get("pins"))
        base = f"ad9361.instances[{idx}].pins"
        for path, pin in _pin_entries(pins, base):
            if pin == UNVERIFIED:
                continue
            owner = pin_owner.get(pin)
            if owner is None:
                pin_owner[pin] = (idx, path)
                continue
            owner_idx, owner_path = owner
            if owner_idx == idx:
                message = f'管脚 "{pin}" 与同实例的 {owner_path} 重复'
            else:
                message = f'管脚 "{pin}" 与其他实例重复'
            errors.append(_error(path, message))

        for field in ("rx_d", "tx_d"):
            values = _dict(pins.get(field)).get("p")
            if isinstance(values, list) and len(values) != 6:
                errors.append(
                    _error(f"{base}.{field}.p", f"必须恰好 6 个管脚，当前 {len(values)} 个")
                )

        for field, expected in (("ctrl_in", 4), ("ctrl_out", 8)):
            values = _dict(pins.get(field)).get("p")
            if isinstance(values, list) and len(values) != expected:
                errors.append(
                    _error(
                        f"{base}.{field}.p",
                        f"必须恰好 {expected} 个管脚，当前 {len(values)} 个",
                    )
                )

        pin_levels = _dict(instance.get("pin_levels"))
        for field in ("en_agc", "sync_in"):
            if field not in pin_levels:
                continue
            value = pin_levels.get(field)
            if value not in (0, 1):
                errors.append(
                    _error(f"ad9361.instances[{idx}].pin_levels.{field}", "只能是 0 或 1")
                )
            if pins.get(field) is None:
                errors.append(
                    _error(
                        f"ad9361.instances[{idx}].pin_levels.{field}",
                        f'未声明 pins.{field}，该常量电平无对应管脚',
                    )
                )

    aux_io = _list(board.get("aux_io"))
    seen_aux_names = {}
    for idx, raw in enumerate(aux_io):
        item = _dict(raw)
        base = f"board.aux_io[{idx}]"
        name = item.get("name")
        if isinstance(name, str):
            problem = _identifier_error(f"{base}.name", name, "辅助 IO 名")
            if problem:
                errors.append(problem)
            elif name in seen_aux_names:
                errors.append(
                    _error(
                        f"{base}.name",
                        f'辅助 IO 名 "{name}" 与 board.aux_io[{seen_aux_names[name]}].name 重复',
                    )
                )
            else:
                seen_aux_names[name] = idx

        direction = item.get("direction")
        if direction == "output" and "default" not in item:
            errors.append(_error(f"{base}.default", "direction=output 时必须填写 default（0 或 1）"))
        if direction == "input" and "default" in item:
            errors.append(_error(f"{base}.default", "direction=input 时不能填写 default"))

        pin = item.get("pin")
        if isinstance(pin, str) and pin != UNVERIFIED:
            owner = pin_owner.get(pin)
            if owner is None:
                pin_owner[pin] = (-1 - idx, f"{base}.pin")
            else:
                errors.append(_error(f"{base}.pin", f'管脚 "{pin}" 与 {owner[1]} 重复'))

    part = fpga.get("part")
    if isinstance(part, str) and part.startswith("xc7z"):
        warnings.append(
            _error(
                "board.fpga.part",
                "Zynq 器件：本工程只使用 PL，不生成 PS/AXI/处理器；请确认板级启动与配置方式（JTAG）",
            )
        )

    rate_profile = interface.get("rate_profile")
    duplex = interface.get("duplex", "2R2T")
    sample_rate = interface.get("sample_rate_msps")
    if isinstance(rate_profile, str):
        expected = RATE_PROFILES.get(rate_profile)
        if expected is None:
            errors.append(
                _error(
                    "ad9361.interface.rate_profile",
                    f'阶段 1 仅支持已登记档位：{", ".join(sorted(RATE_PROFILES))}',
                )
            )
        else:
            expected_rate, expected_duplex = expected
            if isinstance(sample_rate, (int, float)) and abs(float(sample_rate) - expected_rate) > TOLERANCE:
                errors.append(
                    _error(
                        "ad9361.interface.sample_rate_msps",
                        f'与档位 "{rate_profile}" 不一致（应为 {expected_rate}）',
                    )
                )
            if isinstance(duplex, str) and duplex != expected_duplex:
                errors.append(
                    _error(
                        "ad9361.interface.duplex",
                        f'与档位 "{rate_profile}" 不一致（应为 {expected_duplex}）',
                    )
                )

    for idx, raw in enumerate(instances):
        instance = _dict(raw)
        init = _dict(instance.get("init"))
        if not init:
            continue
        base = f"ad9361.instances[{idx}].init"

        file_name = init.get("file")
        if isinstance(file_name, str) and file_name and file_name != UNVERIFIED:
            if not (REPO_ROOT / file_name).exists():
                errors.append(_error(f"{base}.file", f"文件不存在：{file_name}"))
            elif Path(file_name).suffix.lower() != ".coe":
                warnings.append(_error(f"{base}.file", "扩展名不是 .coe；阶段 1 只验证过 COE 文件"))

        declares = _dict(init.get("declares"))
        if declares:
            declared_rate = declares.get("sample_rate_msps")
            if (
                isinstance(declared_rate, (int, float))
                and isinstance(sample_rate, (int, float))
                and abs(float(declared_rate) - float(sample_rate)) > TOLERANCE
            ):
                errors.append(
                    _error(
                        f"{base}.declares.sample_rate_msps",
                        f"与 ad9361.interface.sample_rate_msps（{sample_rate}）不一致",
                    )
                )
            declared_duplex = declares.get("duplex")
            if isinstance(declared_duplex, str) and isinstance(duplex, str) and declared_duplex != duplex:
                errors.append(
                    _error(
                        f"{base}.declares.duplex",
                        f"与 ad9361.interface.duplex（{duplex}）不一致",
                    )
                )
            declared_mode = declares.get("mode")
            mode = interface.get("mode")
            if isinstance(declared_mode, str) and isinstance(mode, str) and declared_mode != mode:
                errors.append(
                    _error(f"{base}.declares.mode", f"与 ad9361.interface.mode（{mode}）不一致")
                )

    constraints = _dict(board.get("constraints"))
    for idx, xdc in enumerate(_list(constraints.get("xdc"))):
        if not isinstance(xdc, str) or not xdc or xdc == UNVERIFIED:
            continue
        if not (REPO_ROOT / xdc).exists():
            errors.append(_error(f"board.constraints.xdc[{idx}]", f"文件不存在：{xdc}"))

    return errors, warnings


def _iter_unverified(node, path: str = ""):
    """递归遍历 JSON，产出所有 UNVERIFIED 值的字段路径。"""
    if isinstance(node, dict):
        for key, value in node.items():
            yield from _iter_unverified(value, _join_path(path, str(key)))
    elif isinstance(node, list):
        for idx, value in enumerate(node):
            yield from _iter_unverified(value, f"{path}[{idx}]")
    elif isinstance(node, str) and node == UNVERIFIED:
        yield path


def gen_gate_errors(data) -> list:
    """生成阶段门禁：任何 UNVERIFIED 哨兵值都不允许进入工程。"""
    return [
        _error(path, "生成阶段不允许 UNVERIFIED，请先从原理图/XDC 核实并补齐")
        for path in _iter_unverified(data)
    ]


def summary_of(data) -> dict:
    """提取解析摘要字段。"""
    board = _dict(data.get("board"))
    fpga = _dict(board.get("fpga"))
    ad9361 = _dict(data.get("ad9361"))
    interface = _dict(ad9361.get("interface"))
    instances = _list(ad9361.get("instances"))

    init_files = []
    for raw in instances:
        file_name = _dict(_dict(raw).get("init")).get("file")
        if isinstance(file_name, str) and file_name:
            init_files.append(file_name)

    return {
        "board_id": board.get("id"),
        "part": fpga.get("part"),
        "instances": [_dict(item).get("id") for item in instances],
        "duplex": interface.get("duplex", "2R2T"),
        "rate_profile": interface.get("rate_profile"),
        "sample_rate_msps": interface.get("sample_rate_msps"),
        "data_clk_mhz": interface.get("data_clk_mhz"),
        "fb_clk_mhz": interface.get("fb_clk_mhz"),
        "init_files": init_files,
        "xdc_count": len(_list(_dict(board.get("constraints")).get("xdc"))),
    }


def render_summary(summary: dict) -> str:
    """把摘要渲染成人类可读的多行文本。"""
    instance_ids = ", ".join(str(item) for item in summary["instances"]) or "-"
    init_files = ", ".join(str(item) for item in summary["init_files"]) or "(未注入)"
    return "\n".join(
        [
            f'板型: {summary["board_id"]}',
            f'器件: {summary["part"]}',
            f'实例: {len(summary["instances"])} 个 ({instance_ids})',
            f'duplex: {summary["duplex"]}',
            f'档位: {summary["rate_profile"]}',
            f'采样率: {summary["sample_rate_msps"]} MSPS',
            f'时钟: DATA_CLK {summary["data_clk_mhz"]} MHz / FB_CLK {summary["fb_clk_mhz"]} MHz',
            f'初始化文件: {init_files}',
            f'XDC: {summary["xdc_count"]} 个',
        ]
    )


def render_template(board_id: str) -> str:
    """生成一份最小骨架 JSON，保证能原样通过 --stage parse。"""
    pins = {
        "data_clk": {"p": UNVERIFIED},
        "fb_clk": {"p": UNVERIFIED},
        "rx_frame": {"p": UNVERIFIED},
        "tx_frame": {"p": UNVERIFIED},
        "rx_d": {"p": [UNVERIFIED] * 6},
        "tx_d": {"p": [UNVERIFIED] * 6},
        "spi": {field: UNVERIFIED for field in SPI_PINS},
        "reset": UNVERIFIED,
        "enable": UNVERIFIED,
        "txnrx": UNVERIFIED,
    }
    data = {
        "schema_version": "1.0",
        "board": {
            "id": board_id,
            "description": "新板骨架：请按原理图/XDC 补齐所有 UNVERIFIED 项",
            "fpga": {
                "part": UNVERIFIED,
                "top": "board_top",
                "system_clock": {
                    "pin": UNVERIFIED,
                    "iostandard": "LVCMOS33",
                    "freq_mhz": 40.0,
                },
            },
        },
        "ad9361": {
            "instances": [
                {
                    "id": "AD9361_1",
                    "label": "AD9361-1",
                    "pins": pins,
                    "iostandard": {"lvds": "LVDS_25", "cmos": "LVCMOS25"},
                    "loopback": {"tx_channel": 0, "rx_channel": 0},
                    "init": {
                        "file": UNVERIFIED,
                        "declares": {"sample_rate_msps": 61.44, "duplex": "2R2T", "mode": "LVDS"},
                    },
                }
            ],
            "interface": {
                "mode": "LVDS",
                "duplex": "2R2T",
                "rate_profile": "61.44_2R2T",
                "sample_rate_msps": 61.44,
                "data_clk_mhz": 245.76,
                "fb_clk_mhz": 245.76,
            },
        },
        "clocking": {"internal": [{"name": "clk_smp", "freq_mhz": 61.44}]},
        "test": {
            "jtag_freq_mhz": 5.0,
            "jtag_freq_fallback_mhz": [3.0, 1.0],
            "soak_s": 30.0,
            "temp_sensors": [],
            "temp": {
                "read_before": True,
                "read_after": True,
                "reread_count": 0,
                "reread_delay_s": 30.0,
            },
        },
    }
    return json.dumps(data, ensure_ascii=False, indent=2)


def main(argv=None) -> int:
    """命令行入口：0 通过 / 1 校验失败 / 2 参数错误 / 3 依赖缺失。"""
    parser = argparse.ArgumentParser(description="校验 AD9361 板级硬件描述 JSON")
    parser.add_argument("hardware", nargs="?", help="hardware.json 路径")
    parser.add_argument("--stage", choices=("parse", "gen"), default="gen", help="校验阶段，默认 gen")
    parser.add_argument("--template", metavar="BOARD_ID", help="输出最小骨架 JSON 到 stdout")
    parser.add_argument("--json", dest="as_json", action="store_true", help="输出机器可读结果")
    args = parser.parse_args(argv)

    if args.template is not None:
        if not BOARD_ID_RE.match(args.template):
            print(
                f"board id 非法：{args.template}（只允许字母、数字、下划线和连字符）",
                file=sys.stderr,
            )
            return 2
        print(render_template(args.template))
        return 0

    if not args.hardware:
        parser.error("缺少 hardware.json 路径（或用 --template BOARD_ID）")

    try:
        data = json.loads(Path(args.hardware).read_text(encoding="utf-8"))
    except OSError as exc:
        print(f"无法读取输入文件：{exc}", file=sys.stderr)
        return 2
    except json.JSONDecodeError as exc:
        print(f"输入不是合法 JSON：{exc}", file=sys.stderr)
        return 2

    try:
        schema = load_schema()
    except ImportError:
        print("缺少依赖 jsonschema。请先安装：python -m pip install jsonschema", file=sys.stderr)
        return 3
    except OSError as exc:
        print(f"无法读取 Schema：{exc}", file=sys.stderr)
        return 3

    semantic, warnings = semantic_errors(data)
    gate = gen_gate_errors(data) if args.stage == "gen" else []
    errors = _dedupe(semantic + gate + schema_errors(data, schema))
    warnings = _dedupe(warnings)

    summary = summary_of(data)
    ok = not errors

    if args.as_json:
        payload = {"ok": ok, "errors": errors, "warnings": warnings, "summary": summary}
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    elif ok:
        print(render_summary(summary))
        for item in warnings:
            print(f'警告: {item["path"]}: {item["message"]}')
    else:
        print(f"校验失败：共 {len(errors)} 项（stage={args.stage}）")
        for item in errors:
            print(f'{item["path"]}: {item["message"]}')
        for item in warnings:
            print(f'警告: {item["path"]}: {item["message"]}')

    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
