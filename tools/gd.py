"""Godot と Blender を窓なしで回す入口(取り込み・テスト・書き出し・exe の smoke・絵の描き出し)。
Godot の場所は環境変数 GODOT、Blender は BLENDER(無ければ PATH の godot / blender)。user:// は build/appdata に分ける。
写し元: knock-chain の tools/gd.py(コミット 242bcba)。名前を TetherBlade にし、Phase 1 で調整画面つきのデバッグの書き出しを足した。

    python tools/gd.py import          (曲 audio/bgm/*.wav が無ければ、import・test・export・run の前に tools/gen_bgm.py で作る)
    python tools/gd.py test [test_core ...]
    python tools/gd.py export          build/TetherBlade.exe を作る(リリース。調整画面は開けない)
    python tools/gd.py export debug    build/TetherBlade_tuning.exe を作る(デバッグ。F1 で調整画面)
    python tools/gd.py smoke [debug]   書き出した exe を --headless --smoke で起動し、終了コード 0 と SMOKE_OK を見る
    python tools/gd.py art [<物> ...]  Blender で描き出し(art_out/)、シートにまとめる(assets/sprites/)
    python tools/gd.py run res://tools/<スクリプト>.gd [引数 ...]
"""

import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
BLENDER = os.environ.get("BLENDER", "blender")
EXE = ROOT / "build" / "TetherBlade.exe"
TUNING_EXE = ROOT / "build" / "TetherBlade_tuning.exe"
FLAGS = getattr(subprocess, "CREATE_NO_WINDOW", 0)


def _env() -> dict:
    env = dict(os.environ)
    appdata = ROOT / "build" / "appdata"  # user:// を手元の本物と分ける
    appdata.mkdir(parents=True, exist_ok=True)
    (ROOT / "build" / ".gdignore").touch()
    env["APPDATA"] = str(appdata)
    return env


def _run(cmd: list[str], timeout: int, need: bytes = b"") -> int:
    try:
        done = subprocess.run(cmd, env=_env(), timeout=timeout, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              creationflags=FLAGS, cwd=ROOT)
    except subprocess.TimeoutExpired as e:
        sys.stdout.buffer.write(e.stdout or b"")
        print(f"\n{timeout} 秒で終わらなかった")
        return 124
    sys.stdout.buffer.write(done.stdout)
    sys.stdout.flush()
    # テストが呼んだ先のスクリプトエラーは、ランナーからは見えない(その関数が黙って止まる)。出力で拾って失敗にする
    if b"SCRIPT ERROR" in done.stdout and done.returncode == 0:
        print("出力に SCRIPT ERROR がある")
        return 1
    if need and need not in done.stdout:
        print(f"出力に {need.decode()} が無い")
        return 1
    return done.returncode


def godot(args: list[str], timeout: int = 600, need: bytes = b"") -> int:
    return _run([GODOT, "--headless", "--path", str(ROOT), *args], timeout, need)


BGM = [ROOT / "audio" / "bgm" / f"area{a}.wav" for a in range(1, 5)]  # 曲は git に入れない(tools/gen_bgm.py で作る)


def ensure_bgm() -> int:
    """曲が無ければ作って取り込む(まっさらな clone から test・export・smoke が通るように)。"""
    if all(p.exists() for p in BGM):
        return 0
    code = _run([sys.executable, str(ROOT / "tools" / "gen_bgm.py")], 600)
    return code or godot(["--import"])


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    cmd, rest = sys.argv[1], sys.argv[2:]
    if cmd in ("import", "test", "export", "run") and ensure_bgm() != 0:
        print("曲を作れなかった")
        return 1
    if cmd == "import":
        return godot(["--import"])
    if cmd == "test":
        return godot(["--script", "res://tests/run_tests.gd", "--", *rest], timeout=900)
    debug = rest[:1] == ["debug"]
    exe = TUNING_EXE if debug else EXE
    if cmd == "export":
        exe.parent.mkdir(parents=True, exist_ok=True)
        code = godot(["--export-debug" if debug else "--export-release", "Windows Desktop", str(exe.relative_to(ROOT).as_posix())])
        if code == 0 and not exe.exists():
            print(f"{exe} ができていない")
            return 1
        if code == 0:
            print(f"EXPORT_OK {exe.name} {exe.stat().st_size} バイト")
        return code
    if cmd == "smoke":  # 窓も音も出さない(--headless)。部屋 1 を決まった入力の列で遊び、終了コード 0 と SMOKE_OK を見る
        if not exe.exists():
            print("先に python tools/gd.py export" + (" debug" if debug else ""))
            return 1
        return _run([str(exe), "--headless", "--", "--smoke"], 120, need=b"SMOKE_OK")
    if cmd == "art":
        out = ROOT / "art_out"
        code = _run([BLENDER, "--background", "--factory-startup", "--python", str(ROOT / "tools" / "art" / "render.py"),
                     "--", str(out), *rest], 3600, need=b"RENDER_OK")
        if code != 0:
            return code
        return _run([sys.executable, str(ROOT / "tools" / "art" / "pack.py"), str(out), str(ROOT / "assets" / "sprites")], 600)
    if cmd == "run" and rest:
        return godot(["--script", rest[0], "--", *rest[1:]])
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
