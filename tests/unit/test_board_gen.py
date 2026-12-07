"""board_gen 生成器的命令行单元测试。

@brief 覆盖单实例产物、幂等、XDC 管脚/差分对、以及不支持输入的明确拒绝。
@author Collus Wang, TRAE-DeepSeek-V4.1-Flash
@date 2026.12.06
"""

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import uuid
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[2]
TOOL = REPO_ROOT / "tools" / "board_gen.py"
EXAMPLES = REPO_ROOT / "hardware" / "examples"

PRODUCTS = (
    "rtl/board_top.v",
    "constrs/314.xdc",
    "boards/314.cfg",
    "build.tcl",
    "ip/ClockGenX/ClockGenX.xci",
)


def run_cli(*args):
    """以真实命令行调用 board_gen.py，返回 (returncode, stdout, stderr)。"""
    env = dict(os.environ)
    env["PYTHONIOENCODING"] = "utf-8"
    proc = subprocess.run(
        [sys.executable, str(TOOL), *[str(item) for item in args]],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=env,
    )
    return proc.returncode, proc.stdout, proc.stderr


def load_example(name):
    return json.loads((EXAMPLES / name).read_text(encoding="utf-8"))


def write_json(workdir, data, name="board.json"):
    path = workdir / name
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def sha256_bytes(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


@pytest.fixture
def workdir():
    """仓库内临时输出目录（build.tcl 用相对路径定位仓库，不能跨盘）。"""
    base = REPO_ROOT / "gen" / "_pytest"
    path = base / uuid.uuid4().hex
    path.mkdir(parents=True)
    yield path
    shutil.rmtree(path, ignore_errors=True)
    if base.exists() and not any(base.iterdir()):
        base.rmdir()


def test_314_generates_all_products(workdir):
    """314 生成成功，四类产物齐全且 manifest 记录完整。"""
    out = workdir / "314"
    rc, stdout, stderr = run_cli(EXAMPLES / "314.json", "--out", out)
    assert rc == 0, stderr

    for rel in PRODUCTS + ("manifest.json",):
        assert (out / rel).is_file(), rel
    # XDC 必须是纯 ASCII + CRLF（Vivado batch 回显约束）
    xdc = (out / "constrs/314.xdc").read_bytes()
    assert all(byte < 128 for byte in xdc)
    assert b"\r\n" in xdc and b"\n" not in xdc.replace(b"\r\n", b"")

    manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
    assert manifest["board"] == "314"
    assert manifest["part"] == "xc7a100tcsg324-2"
    assert manifest["top"] == "board_top"
    assert [item["id"] for item in manifest["instances"]] == ["AD9361_1"]
    assert len(manifest["input"]["sha256"]) == 64
    assert manifest["ip_retargeted"] == 0
    assert "build.tcl" in manifest["products"]
    assert "rtl/board_top.v" in manifest["products"]
    assert "constrs/314.xdc" in manifest["products"]

    wrapper = (out / "rtl/board_top.v").read_text(encoding="ascii")
    assert "module board_top (" in wrapper
    assert "AD9361_CFG AD9361_1 (" in wrapper
    assert ".FPGA_422_RX            (1'b1)" in wrapper
    assert ".SW_CTRL                ()" in wrapper
    assert "BUFG" not in wrapper


def test_regeneration_is_byte_identical(workdir):
    """连续两次生成，除 manifest 时间戳外所有产物字节一致。"""
    out = workdir / "314"
    assert run_cli(EXAMPLES / "314.json", "--out", out)[0] == 0
    first = {rel: sha256_bytes(out / rel) for rel in PRODUCTS}
    first_manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))

    assert run_cli(EXAMPLES / "314.json", "--out", out)[0] == 0
    second = {rel: sha256_bytes(out / rel) for rel in PRODUCTS}
    second_manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))

    assert first == second
    assert "generated_at" in first_manifest
    first_manifest.pop("generated_at")
    second_manifest.pop("generated_at")
    assert first_manifest == second_manifest


def test_xdc_clock_pins_follow_json(workdir):
    """XDC 中系统时钟与 DATA_CLK 的 PACKAGE_PIN 与 JSON 一致。"""
    data = load_example("314.json")
    out = workdir / "314"
    assert run_cli(EXAMPLES / "314.json", "--out", out)[0] == 0
    xdc = (out / "constrs/314.xdc").read_text(encoding="ascii")

    sysclk = data["board"]["fpga"]["system_clock"]["pin"]
    assert f"set_property PACKAGE_PIN {sysclk} [get_ports FPGA_SYSTEM_CLOCK]" in xdc
    pins = data["ad9361"]["instances"][0]["pins"]
    assert (
        f'set_property PACKAGE_PIN {pins["data_clk"]["p"]} [get_ports AD9361_1_DATA_CLK_P]'
        in xdc
    )
    for idx, pin in enumerate(pins["rx_d"]["p"]):
        assert f"set_property PACKAGE_PIN {pin} [get_ports {{AD9361_1_RX_D_P[{idx}]}}]" in xdc
    for idx, pin in enumerate(pins["tx_d"]["p"]):
        assert f"set_property PACKAGE_PIN {pin} [get_ports {{AD9361_1_TX_D_P[{idx}]}}]" in xdc
    # 周期 = 1000 / 40 MHz
    assert "create_clock -name sys_clk -period 25.000 [get_ports FPGA_SYSTEM_CLOCK]" in xdc


def test_diff_pair_negative_side_has_no_package_pin(workdir):
    """差分对只写 _P：任何 PACKAGE_PIN 行都不得出现 _N 端口。"""
    out = workdir / "314"
    assert run_cli(EXAMPLES / "314.json", "--out", out)[0] == 0
    xdc = (out / "constrs/314.xdc").read_text(encoding="ascii")

    package_lines = [line for line in xdc.splitlines() if "PACKAGE_PIN" in line]
    assert package_lines
    assert not any("_N" in line for line in package_lines)
    assert re.search(r"PACKAGE_PIN\s+\S+\s+\[get_ports [^\]]*_N", xdc) is None


def test_331b_multi_instance_wrapper(workdir):
    """331B 两片实例生成双实例 wrapper，辅助管脚按 JSON 引出。"""
    out = workdir / "331B"
    rc, stdout, stderr = run_cli(EXAMPLES / "331B.json", "--out", out)
    assert rc == 0, stderr

    wrapper = (out / "rtl/board_top.v").read_text(encoding="ascii")
    assert wrapper.lstrip().startswith("//")
    assert "AD9361_CFG AD9361_1 (" in wrapper
    assert "AD9361_CFG AD9361_2 (" in wrapper
    assert "output AD9361_1_EN_AGC" in wrapper
    assert "assign AD9361_1_SYNC_IN = 1'b0;" in wrapper
    assert "output [3:0] AD9361_2_CTRL_IN" in wrapper
    assert "input  [7:0] AD9361_2_CTRL_OUT" in wrapper
    assert "assign R_RF1_EN = 1'b0;" in wrapper
    assert "assign FPGA_422_TX0 = 1'b1;" in wrapper
    assert "BUFG sys_clk_bufg" in wrapper
    assert ".FPGA_SYSTEM_CLOCK      (sys_clk_buf)" in wrapper

    xdc = (out / "constrs/331B.xdc").read_text(encoding="ascii")
    assert "IOSTANDARD LVCMOS18 [get_ports AD9361_1_SPI_CSN]" in xdc
    assert "set_property PACKAGE_PIN K3 [get_ports AD9361_1_DATA_CLK_N]" in xdc
    assert "set_property PACKAGE_PIN AA13 [get_ports R_RF1_EN]" in xdc
    assert "create_clock -name AD9361_2_data_clk" in xdc
    assert "AD9361_2/ClockGen/ClockGenX/inst/mmcm_adv_inst/CLKOUT1" in xdc
    assert "set_clock_groups -asynchronous" in xdc
    assert "ClockGenOSC/inst/mmcm_adv_inst/CLKOUT0" in xdc

    manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
    assert [item["id"] for item in manifest["instances"]] == ["AD9361_1", "AD9361_2"]
    assert manifest["aux_io"][0] == "R_FPGA_TX_ENABLE"
    assert manifest["ip_retargeted"] > 0
    xci = (out / "ip/ClockGenX/ClockGenX.xci").read_text(encoding="utf-8")
    assert 'referenceId="PROJECT_PARAM.DEVICE">xc7z045<' in xci
    assert 'referenceId="PROJECT_PARAM.ARCHITECTURE">zynq<' in xci
    osc = (out / "ip/ClockGenOSC/ClockGenOSC.xci").read_text(encoding="utf-8")
    assert 'referenceId="PARAM_VALUE.PRIM_SOURCE">Global_buffer<' in osc

    cfg = (out / "boards/331B.cfg").read_text(encoding="utf-8")
    assert "AD9361_CHIPS = AD9361_1 AD9361_2" in cfg


def test_missing_init_still_generates(workdir):
    """整段删除 init 后仍能生成（不注入初始化序列）。"""
    data = load_example("314.json")
    del data["ad9361"]["instances"][0]["init"]
    src = write_json(workdir, data)
    out = workdir / "noinit"
    rc, stdout, stderr = run_cli(src, "--out", out)
    assert rc == 0, stderr
    build = (out / "build.tcl").read_text(encoding="ascii")
    assert 'set coe_file ""' in build
    assert (out / "constrs/314.xdc").is_file()
    assert (out / "boards/314.cfg").is_file()


def test_non_lvds_mode_rejected(workdir):
    """interface.mode 非 LVDS 必须拒绝。"""
    data = load_example("314.json")
    data["ad9361"]["interface"]["mode"] = "CMOS"
    src = write_json(workdir, data)
    rc, stdout, stderr = run_cli(src, "--out", workdir / "cmos")
    message = stdout + stderr
    assert rc != 0
    assert "LVDS" in message


def test_products_contain_no_unverified(workdir):
    """正常生成的文本产物中不得残留 UNVERIFIED。"""
    out = workdir / "314"
    assert run_cli(EXAMPLES / "314.json", "--out", out)[0] == 0
    for rel in ("rtl/board_top.v", "constrs/314.xdc", "boards/314.cfg", "build.tcl", "manifest.json"):
        assert "UNVERIFIED" not in (out / rel).read_text(encoding="utf-8")
