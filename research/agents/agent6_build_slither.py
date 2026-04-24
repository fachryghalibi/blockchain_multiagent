import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# naming-convention ditambahkan karena ini style issue, bukan security risk
SLITHER_EXCLUDE = {
    "pragma",
    "solc-version",
    "constable-states",
    "immutable-states",
    "naming-convention",   # FIX: style only, tidak relevan sebagai security failure
}

def sh(cmd, cwd=None):
    p = subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        capture_output=True,
        text=True
    )
    return p.returncode, (p.stdout or "") + (p.stderr or "")

def copy_if_exists(src: Path, dst: Path):
    if src.exists():
        if src.is_dir():
            shutil.copytree(src, dst, dirs_exist_ok=True)
        else:
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)

def prepare_workspace(sol_file: Path, contract_name: str, out_dir: Path) -> Path:
    workspace = out_dir / "build_workspace"

    if workspace.exists():
        shutil.rmtree(workspace)

    (workspace / "src").mkdir(parents=True, exist_ok=True)
    (workspace / "lib").mkdir(parents=True, exist_ok=True)

    shutil.copy2(sol_file, workspace / "src" / f"{contract_name}.sol")

    copy_if_exists(ROOT / "foundry.toml", workspace / "foundry.toml")
    copy_if_exists(ROOT / "remappings.txt", workspace / "remappings.txt")
    copy_if_exists(ROOT / "lib", workspace / "lib")

    return workspace

def run_forge_build(workspace: Path, out_dir: Path):
    sh(["forge", "clean"], cwd=workspace)
    rc, out = sh(["forge", "build", "-vvv"], cwd=workspace)
    (out_dir / "forge_build.log").write_text(out, encoding="utf-8")

    ok = ("Compiler run successful" in out) or ("Compilation succeeded" in out)
    m = re.search(r"Compiling .* with Solc ([0-9]+\.[0-9]+\.[0-9]+)", out)
    return bool(ok), m.group(1) if m else "", rc

def run_slither(workspace: Path, out_dir: Path):
    slither_path = out_dir / "slither.json"
    rc, out = sh(["slither", ".", "--json", str(slither_path)], cwd=workspace)
    (out_dir / "slither_stdout.log").write_text(out, encoding="utf-8")

    if slither_path.exists():
        data = json.loads(slither_path.read_text(encoding="utf-8"))
    else:
        data = {"results": {"detectors": []}}

    dets = data.get("results", {}).get("detectors", []) or []

    total = 0
    filtered = 0
    checks = []

    for d in dets:
        check = d.get("check", "")
        total += 1
        if check in SLITHER_EXCLUDE:
            continue
        filtered += 1
        checks.append(check)

    return {
        "slither_total": total,
        "slither_filtered": filtered,
        "slither_checks": sorted(list(set(checks))),
        "raw": data,
        "exit_code": rc,
    }

def main():
    if len(sys.argv) != 4:
        print("Usage: python agent6_build_slither.py <solidity_file> <contract_name> <out_dir>", file=sys.stderr)
        sys.exit(2)

    sol_file = Path(sys.argv[1]).resolve()
    contract_name = sys.argv[2]
    out_dir = Path(sys.argv[3]).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    if not sol_file.exists():
        print(json.dumps({
            "status": "FAIL",
            "message": f"Solidity file not found: {sol_file}"
        }, indent=2))
        sys.exit(1)

    workspace = prepare_workspace(sol_file, contract_name, out_dir)

    compile_success, solc_used, forge_rc = run_forge_build(workspace, out_dir)
    sl = run_slither(workspace, out_dir)

    summary = {
        "compile_success": compile_success,
        "solc_used": solc_used,
        "slither_total": sl["slither_total"],
        "slither_filtered": sl["slither_filtered"],
        "slither_checks": sl["slither_checks"],
        "workspace": str(workspace),
        "analyzed_file": str(sol_file),
        "contract_name": contract_name
    }

    summary_path = out_dir / "slither_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print(json.dumps(summary, indent=2))

    if not compile_success:
        sys.exit(1)

if __name__ == "__main__":
    main()