import json
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AGENTS = ROOT / "research" / "agents"
DSL = ROOT / "research" / "dsl"


def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True)
    return p.returncode, (p.stdout or "") + (p.stderr or "")


def fail_if(rc, step, out, log_path):
    log_path.write_text(out, encoding="utf-8")
    if rc != 0:
        print(f"[FAIL] {step}")
        print(out)
        sys.exit(1)


def load_contract_name(spec_path: Path) -> str:
    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    contract = spec.get("contract", {})
    name = contract.get("name")
    if not isinstance(name, str) or not name.strip():
        raise ValueError("contract.name missing in generated spec")
    return name.strip()


def should_run_repair(taxonomy_path: Path) -> tuple[bool, str]:
    """
    Tentukan apakah repair diperlukan berdasarkan taxonomy_before.json.

    Logika yang benar:
    - Repair HANYA dijalankan jika ada unresolved_conditionals ATAU real_issues
    - Repair di-SKIP jika semua temuan sudah semantically_safe
      (meskipun status == "FAIL" dan failure_classes ada "Security Failure")

    Kasus yang sering salah:
      status=FAIL, failure_classes=["Security Failure"], unresolved=[], real_checks=[]
      → INI HARUS SKIP karena tidak ada temuan yang actionable
      → "Security Failure" muncul karena logika Agent 7 yang konservatif,
        bukan karena ada masalah nyata yang perlu diperbaiki
    """
    if not taxonomy_path.exists():
        return True, "taxonomy file not found, defaulting to repair"

    try:
        taxonomy = json.loads(taxonomy_path.read_text(encoding="utf-8"))
    except Exception:
        return True, "taxonomy file unreadable, defaulting to repair"

    status = taxonomy.get("status", "FAIL")

    # Jika taxonomy sudah PASS → langsung skip
    if status == "PASS":
        return False, "taxonomy status is PASS, no repair needed"

    failure_classes = taxonomy.get("failure_classes", [])
    unresolved = taxonomy.get("unresolved_conditionals", [])

    # Ambil real_issues dari details.slither_checks
    # Ini adalah temuan NON-conditionally_acceptable yang benar-benar berbahaya
    details = taxonomy.get("details", {})
    real_checks = details.get("slither_checks", [])

    # ── PERBAIKAN UTAMA ──────────────────────────────────────────────────────
    # Jika tidak ada unresolved DAN tidak ada real_checks
    # → semua temuan sudah semantically_safe → SKIP meskipun status FAIL
    # Ini menangkap kasus:
    #   failure_classes=['Security Failure'], unresolved=[], real_checks=[]
    # yang terjadi ketika Agent 7 melaporkan FAIL tapi Agent 8/9 tidak bisa
    # berbuat apa-apa karena tidak ada target actionable
    # ────────────────────────────────────────────────────────────────────────
    if not unresolved and not real_checks:
        return False, (
            "no actionable issues found: "
            "unresolved_conditionals=[] and real_checks=[] "
            "(all Slither findings are semantically_safe or excluded)"
        )

    # Jika hanya Build Failure → repair tidak bisa bantu
    if failure_classes == ["Build Failure"]:
        return False, "Build Failure only — repair agent cannot fix compilation errors"

    return True, (
        f"repair needed: failure_classes={failure_classes}, "
        f"unresolved={unresolved}, real_checks={real_checks}"
    )


def main():
    if len(sys.argv) != 2:
        print("Usage: python pipeline_v2.py <instance_dir>")
        sys.exit(2)

    instance_dir = Path(sys.argv[1]).resolve()
    requirement = instance_dir / "requirement.txt"

    if not requirement.exists():
        print(f"[FAIL] requirement.txt not found: {requirement}")
        sys.exit(1)

    run_id = datetime.now(timezone.utc).strftime("run_%Y%m%dT%H%M%SZ")
    out_dir = ROOT / "research" / "outputs" / "nl" / instance_dir.name / run_id
    out_dir.mkdir(parents=True, exist_ok=True)

    spec = out_dir / "generated_spec.json"

    # ========================
    # Agent 1
    # ========================
    print("Agent 1 - Requirement Parser")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent1_requirement_parser.py"),
        str(requirement),
        str(spec),
    ])
    fail_if(rc, "Agent 1", out, out_dir / "agent1.log")

    try:
        contract_name = load_contract_name(spec)
    except Exception as e:
        msg = f"Failed to read contract.name from generated spec: {e}"
        (out_dir / "spec_name_error.log").write_text(msg, encoding="utf-8")
        print(f"[FAIL] {msg}")
        sys.exit(1)

    generated_sol = out_dir / f"{contract_name}.generated.sol"
    enforced_sol = out_dir / f"{contract_name}.enforced.sol"
    repaired_sol = out_dir / f"{contract_name}.repaired.sol"

    slither_summary_before = out_dir / "slither_summary_before.json"
    slither_summary_after = out_dir / "slither_summary_after.json"

    taxonomy_before = out_dir / "taxonomy_before.json"
    taxonomy_after = out_dir / "taxonomy_after.json"

    decision = out_dir / "decision.json"
    metrics = out_dir / "metrics.json"

    # ========================
    # Agent 2
    # ========================
    print("Agent 2 - Spec Validation")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent2_spec_validation.py"),
        str(spec),
    ])
    fail_if(rc, "Agent 2", out, out_dir / "agent2.log")

    # ========================
    # Agent 3
    # ========================
    print("Agent 3 - Code Generation")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent3_codegen.py"),
        str(spec),
        str(DSL / "technical_rules_v0_1.json"),
        str(generated_sol),
    ])
    fail_if(rc, "Agent 3", out, out_dir / "agent3.log")

    # ========================
    # Agent 4
    # ========================
    print("Agent 4 - Spec Enforcement")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent4_spec_enforcement.py"),
        str(spec),
        str(generated_sol),
        str(enforced_sol),
    ])
    fail_if(rc, "Agent 4", out, out_dir / "agent4.log")

    # ========================
    # Agent 5
    # ========================
    print("Agent 5 - Contract Verification")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent5_contract_verification.py"),
        str(spec),
        str(enforced_sol),
        contract_name,
    ])
    fail_if(rc, "Agent 5", out, out_dir / "agent5.log")

    # ========================
    # Agent 6 (Before)
    # ========================
    print("Agent 6 - Build & Slither (Before Repair)")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent6_build_slither.py"),
        str(enforced_sol),
        contract_name,
        str(out_dir / "before_check"),
    ])
    fail_if(rc, "Agent 6 (before)", out, out_dir / "agent6.log")
    slither_summary_before.write_text(out, encoding="utf-8")

    # ========================
    # Agent 7 (Before)
    # ========================
    print("Agent 7 - Failure Taxonomy (Before Repair)")
    rc, out = run([
        sys.executable,
        str(AGENTS / "agent7_failure_taxonomy.py"),
        str(slither_summary_before),
        str(enforced_sol),
        str(taxonomy_before),
    ])
    fail_if(rc, "Agent 7 (before)", out, out_dir / "agent7.log")

    # ========================
    # Repair Decision Gate
    # ========================
    run_repair, repair_reason = should_run_repair(taxonomy_before)
    print(f"Repair gate: {'REPAIR' if run_repair else 'SKIP'} — {repair_reason}")
    (out_dir / "repair_gate.log").write_text(
        json.dumps({"run_repair": run_repair, "reason": repair_reason}, indent=2),
        encoding="utf-8"
    )

    repair_executed = False

    if run_repair:
        # ========================
        # Agent 8
        # ========================
        print("Agent 8 - Repair Controller")
        rc, out = run([
            sys.executable,
            str(AGENTS / "agent8_repair_controller.py"),
            str(slither_summary_before),
            str(taxonomy_before),
        ])
        fail_if(rc, "Agent 8", out, out_dir / "agent8.log")
        decision.write_text(out, encoding="utf-8")

        # ========================
        # Agent 9
        # ========================
        print("Agent 9 - Repair")
        rc, out = run([
            sys.executable,
            str(AGENTS / "agent9_repair.py"),
            str(decision),
            str(enforced_sol),
            str(repaired_sol),
        ])
        (out_dir / "agent9.log").write_text(out, encoding="utf-8")

        repair_executed = repaired_sol.exists()
        if repair_executed:
            try:
                agent9_result = json.loads(out)
                if agent9_result.get("mode") == "skip":
                    print("Agent 9 - internally skipped repair (all targets safe)")
                    repair_executed = False
            except Exception:
                pass

        if repair_executed:
            print("Re-run Agent 5")
            rc, out = run([
                sys.executable,
                str(AGENTS / "agent5_contract_verification.py"),
                str(spec),
                str(repaired_sol),
                contract_name,
            ])
            fail_if(rc, "Agent 5 (after)", out, out_dir / "agent5_rerun.log")

            print("Re-run Agent 6 - Build & Slither (After Repair)")
            rc, out = run([
                sys.executable,
                str(AGENTS / "agent6_build_slither.py"),
                str(repaired_sol),
                contract_name,
                str(out_dir / "after_check"),
            ])
            fail_if(rc, "Agent 6 (after)", out, out_dir / "agent6_rerun.log")
            slither_summary_after.write_text(out, encoding="utf-8")

            print("Re-run Agent 7 - Failure Taxonomy (After Repair)")
            rc, out = run([
                sys.executable,
                str(AGENTS / "agent7_failure_taxonomy.py"),
                str(slither_summary_after),
                str(repaired_sol),
                str(taxonomy_after),
            ])
            fail_if(rc, "Agent 7 (after)", out, out_dir / "agent7_rerun.log")
        else:
            print("Agent 9 - repair skipped or not needed; using before-repair artifacts")
    else:
        print("Agent 8 & 9 - Skipped (taxonomy shows no actionable issues)")

    # ========================
    # Agent 10
    # ========================
    print("Agent 10 - Reporting")
    final_sol = repaired_sol if repair_executed else enforced_sol
    final_slither = slither_summary_after if slither_summary_after.exists() else slither_summary_before
    final_taxonomy = taxonomy_after if taxonomy_after.exists() else taxonomy_before

    rc, out = run([
        sys.executable,
        str(AGENTS / "agent10_reporting.py"),
        str(final_sol),
        str(final_slither),
        str(final_taxonomy),
        str(metrics),
    ])
    fail_if(rc, "Agent 10", out, out_dir / "agent10.log")

    print("DONE")
    print(out_dir)


if __name__ == "__main__":
    main()