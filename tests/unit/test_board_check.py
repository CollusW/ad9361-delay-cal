"""board_check 校验器的命令行单元测试。

@brief 覆盖 Schema 层、语义层、生成门禁与 --template 骨架输出。
@author Collus Wang, TRAE-DeepSeek-V4.1-Flash
@date 2026.12.06
"""

import copy
import json
import os
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
TOOL = REPO_ROOT / "tools" / "board_check.py"
EXAMPLES = REPO_ROOT / "hardware" / "examples"


def run_cli(*args):
    """以真实命令行调用 board_check.py，返回 (returncode, stdout, stderr)。"""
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
    """读取 hardware/examples 下的样例 JSON。"""
    return json.loads((EXAMPLES / name).read_text(encoding="utf-8"))


def write_json(tmp_path, data, name="board.json"):
    """把改造后的 JSON 写入临时文件并返回路径。"""
    path = tmp_path / name
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def blank_pins():
    """构造一组全 UNVERIFIED 的管脚，便于做跨实例冲突测试。"""
    return {
        "data_clk": {"p": "UNVERIFIED"},
        "fb_clk": {"p": "UNVERIFIED"},
        "rx_frame": {"p": "UNVERIFIED"},
        "tx_frame": {"p": "UNVERIFIED"},
        "rx_d": {"p": ["UNVERIFIED"] * 6},
        "tx_d": {"p": ["UNVERIFIED"] * 6},
        "spi": {"csn": "UNVERIFIED", "sclk": "UNVERIFIED", "sdin": "UNVERIFIED", "sdout": "UNVERIFIED"},
        "reset": "UNVERIFIED",
        "enable": "UNVERIFIED",
        "txnrx": "UNVERIFIED",
    }


def test_314_gen_passes():
    code, out, _ = run_cli("hardware/examples/314.json", "--stage", "gen")
    assert code == 0
    assert "314" in out
    assert "AD9361_1" in out


def test_133_parse_passes():
    code, _, _ = run_cli("hardware/examples/133.json", "--stage", "parse")
    assert code == 0


def test_133_gen_reports_unverified():
    code, out, _ = run_cli("hardware/examples/133.json", "--stage", "gen")
    assert code == 1
    assert "UNVERIFIED" in out
    assert "ad9361.instances[0].pins.data_clk.p" in out


def test_id_with_hyphen_rejected(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["instances"][0]["id"] = "AD9361-1"
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "ad9361.instances[0].id" in out
    assert "label" in out


def test_reserved_word_rejected(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["instances"][0]["id"] = "module"
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "ad9361.instances[0].id" in out
    assert "保留字" in out


def test_duplicate_instance_ids(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["instances"].append(copy.deepcopy(data["ad9361"]["instances"][0]))
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "ad9361.instances[1].id" in out
    assert "重复" in out


def test_missing_data_clk(tmp_path):
    data = load_example("314.json")
    del data["ad9361"]["instances"][0]["pins"]["data_clk"]
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "data_clk" in out


def test_rx_d_length_rejected(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["instances"][0]["pins"]["rx_d"]["p"] = data["ad9361"]["instances"][0]["pins"]["rx_d"]["p"][:5]
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "rx_d.p" in out


def test_shared_pin_across_instances(tmp_path):
    data = load_example("314.json")
    second = {
        "id": "AD9361_2",
        "label": "AD9361-2",
        "pins": blank_pins(),
        "iostandard": {"lvds": "LVDS_25", "cmos": "LVCMOS25"},
        "loopback": {"tx_channel": 0, "rx_channel": 0},
        "init": copy.deepcopy(data["ad9361"]["instances"][0]["init"]),
    }
    second["pins"]["data_clk"] = {"p": "P4"}
    data["ad9361"]["instances"].append(second)
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "与其他实例重复" in out
    assert "P4" in out


def test_declares_sample_rate_mismatch(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["instances"][0]["init"]["declares"]["sample_rate_msps"] = 61.44
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "ad9361.instances[0].init.declares.sample_rate_msps" in out


def test_rate_profile_mismatch(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["interface"]["rate_profile"] = "61.44_2R2T"
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "61.44_2R2T" in out


def test_template_roundtrip(tmp_path):
    code, out, _ = run_cli("--template", "NEWBOARD")
    assert code == 0
    data = json.loads(out)
    assert data["board"]["id"] == "NEWBOARD"

    path = write_json(tmp_path, data, "template_newboard.json")
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 0, out


def test_cmos_lvcmos33_schema_error(tmp_path):
    data = load_example("314.json")
    data["ad9361"]["instances"][0]["iostandard"]["cmos"] = "LVCMOS33"
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "iostandard.cmos" in out


def test_json_output_shape():
    code, out, _ = run_cli("hardware/examples/314.json", "--stage", "gen", "--json")
    assert code == 0
    payload = json.loads(out)
    assert payload["ok"] is True
    assert payload["errors"] == []
    assert payload["summary"]["board_id"] == "314"


def test_331b_gen_passes_with_zynq_warning():
    code, out, _ = run_cli("hardware/examples/331B.json", "--stage", "gen")
    assert code == 0
    assert "AD9361_1" in out and "AD9361_2" in out
    assert "Zynq" in out


def test_aux_io_duplicate_pin_rejected(tmp_path):
    data = load_example("331B.json")
    data["board"]["aux_io"][0]["pin"] = data["ad9361"]["instances"][0]["pins"]["reset"]
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "board.aux_io[0].pin" in out
    assert "重复" in out


def test_pin_levels_without_pin_rejected(tmp_path):
    data = load_example("314.json")
    data["schema_version"] = "1.1"
    data["ad9361"]["instances"][0]["pin_levels"] = {"en_agc": 1}
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "pin_levels.en_agc" in out


def test_ctrl_in_length_rejected(tmp_path):
    data = load_example("331B.json")
    data["ad9361"]["instances"][0]["pins"]["ctrl_in"]["p"] = ["E6", "F5"]
    path = write_json(tmp_path, data)
    code, out, _ = run_cli(path, "--stage", "parse")
    assert code == 1
    assert "ctrl_in.p" in out
