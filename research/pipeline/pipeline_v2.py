import json
import subprocess
import sys
from collections import defaultdict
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
        print(f"  [FAIL] {step}")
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
    if not taxonomy_path.exists():
        return True, "taxonomy file not found, defaulting to repair"

    try:
        taxonomy = json.loads(taxonomy_path.read_text(encoding="utf-8"))
    except Exception:
        return True, "taxonomy file unreadable, defaulting to repair"

    status = taxonomy.get("status", "FAIL")
    if status == "PASS":
        return False, "taxonomy status is PASS, no repair needed"

    failure_classes = taxonomy.get("failure_classes", [])
    unresolved = taxonomy.get("unresolved_conditionals", [])
    details = taxonomy.get("details", {})
    real_checks = details.get("slither_checks", [])

    if not unresolved and not real_checks:
        return False, (
            "no actionable issues found: "
            "unresolved_conditionals=[] and real_checks=[] "
            "(all Slither findings are semantically_safe or excluded)"
        )

    if failure_classes == ["Build Failure"]:
        return False, "Build Failure only — repair agent cannot fix compilation errors"

    return True, (
        f"repair needed: failure_classes={failure_classes}, "
        f"unresolved={unresolved}, real_checks={real_checks}"
    )


# =============================================================================
# SATU ITERASI: Agent 3 → 9
# =============================================================================

def run_iteration(
    iter_index: int,
    spec: Path,
    contract_name: str,
    iter_dir: Path,
) -> dict:
    """
    Jalankan satu iterasi Agent 3–9.
    Selalu return dict hasil — tidak pernah sys.exit().
    """
    iter_dir.mkdir(parents=True, exist_ok=True)

    result = {
        "iter": iter_index,
        "out_dir": str(iter_dir),
        "fail_at": None,           # agent berapa yang fail
        "a5_pass": False,
        "compile_success": False,
        "slither_findings": [],
        "repair_gate": None,       # "skip" | "repair" | "no_actionable"
        "repair_executed": False,
        "repair_mode": None,       # template_only | llm_execute_v1 | llm_execute_v2 | ...
        "repair_success": None,    # True/False/None
        "final_status": None,      # PASS / FAIL
        "final_findings": [],
    }

    generated_sol = iter_dir / f"{contract_name}.generated.sol"
    enforced_sol  = iter_dir / f"{contract_name}.enforced.sol"
    repaired_sol  = iter_dir / f"{contract_name}.repaired.sol"

    slither_before = iter_dir / "slither_summary_before.json"
    slither_after  = iter_dir / "slither_summary_after.json"
    taxonomy_before = iter_dir / "taxonomy_before.json"
    taxonomy_after  = iter_dir / "taxonomy_after.json"
    decision_path   = iter_dir / "decision.json"
    metrics_path    = iter_dir / "metrics.json"

    # ── Agent 3 ───────────────────────────────────────────────────────────────
    print(f"  [Iter {iter_index}] Agent 3 - Code Generation")
    rc, out = run([
        sys.executable, str(AGENTS / "agent3_codegen.py"),
        str(spec),
        str(DSL / "technical_rules_v0_1.json"),
        str(generated_sol),
    ])
    (iter_dir / "agent3.log").write_text(out, encoding="utf-8")
    if rc != 0:
        result["fail_at"] = "agent3"
        result["final_status"] = "FAIL"
        return result

    # ── Agent 4 ───────────────────────────────────────────────────────────────
    print(f"  [Iter {iter_index}] Agent 4 - Spec Enforcement")
    rc, out = run([
        sys.executable, str(AGENTS / "agent4_spec_enforcement.py"),
        str(spec), str(generated_sol), str(enforced_sol),
    ])
    (iter_dir / "agent4.log").write_text(out, encoding="utf-8")
    if rc != 0:
        result["fail_at"] = "agent4"
        result["final_status"] = "FAIL"
        return result

    # ── Agent 5 ───────────────────────────────────────────────────────────────
    print(f"  [Iter {iter_index}] Agent 5 - Contract Verification")
    rc, out = run([
        sys.executable, str(AGENTS / "agent5_contract_verification.py"),
        str(spec), str(enforced_sol), contract_name,
    ])
    (iter_dir / "agent5.log").write_text(out, encoding="utf-8")
    if rc != 0:
        result["fail_at"] = "agent5"
        result["final_status"] = "FAIL"
        return result

    result["a5_pass"] = True

    # ── Agent 6 ───────────────────────────────────────────────────────────────
    print(f"  [Iter {iter_index}] Agent 6 - Build & Slither")
    rc, out = run([
        sys.executable, str(AGENTS / "agent6_build_slither.py"),
        str(enforced_sol), contract_name,
        str(iter_dir / "before_check"),
    ])
    (iter_dir / "agent6.log").write_text(out, encoding="utf-8")

    try:
        slither_data = json.loads(out)
        slither_before.write_text(json.dumps(slither_data, indent=2), encoding="utf-8")
        result["compile_success"] = slither_data.get("compile_success", False)
        result["slither_findings"] = slither_data.get("slither_checks", [])
    except Exception:
        slither_before.write_text(out, encoding="utf-8")

    if rc != 0:
        result["fail_at"] = "agent6"
        result["final_status"] = "FAIL"
        return result

    # ── Agent 7 ───────────────────────────────────────────────────────────────
    print(f"  [Iter {iter_index}] Agent 7 - Failure Taxonomy")
    rc, out = run([
        sys.executable, str(AGENTS / "agent7_failure_taxonomy.py"),
        str(slither_before), str(enforced_sol), str(taxonomy_before),
    ])
    (iter_dir / "agent7.log").write_text(out, encoding="utf-8")
    if rc != 0:
        result["fail_at"] = "agent7"
        result["final_status"] = "FAIL"
        return result

    # ── Repair Gate ───────────────────────────────────────────────────────────
    run_repair, repair_reason = should_run_repair(taxonomy_before)
    (iter_dir / "repair_gate.log").write_text(
        json.dumps({"run_repair": run_repair, "reason": repair_reason}, indent=2),
        encoding="utf-8"
    )
    print(f"  [Iter {iter_index}] Repair gate: {'REPAIR' if run_repair else 'SKIP'} — {repair_reason}")

    repair_executed = False

    if run_repair:
        result["repair_gate"] = "repair"

        # ── Agent 8 ───────────────────────────────────────────────────────────
        print(f"  [Iter {iter_index}] Agent 8 - Repair Controller")
        rc, out = run([
            sys.executable, str(AGENTS / "agent8_repair_controller.py"),
            str(slither_before), str(taxonomy_before),
        ])
        (iter_dir / "agent8.log").write_text(out, encoding="utf-8")
        if rc != 0:
            result["fail_at"] = "agent8"
            result["final_status"] = "FAIL"
            return result
        decision_path.write_text(out, encoding="utf-8")

        # ── Agent 9 ───────────────────────────────────────────────────────────
        print(f"  [Iter {iter_index}] Agent 9 - Repair")
        rc, out = run([
            sys.executable, str(AGENTS / "agent9_repair.py"),
            str(decision_path), str(enforced_sol), str(repaired_sol),
        ])
        (iter_dir / "agent9.log").write_text(out, encoding="utf-8")

        repair_executed = repaired_sol.exists()
        try:
            a9_result = json.loads(out)
            result["repair_mode"] = a9_result.get("mode")
            if a9_result.get("mode") == "skip":
                repair_executed = False
                result["repair_gate"] = "no_actionable"
        except Exception:
            pass

        if repair_executed:
            result["repair_executed"] = True

            # Re-run A5 setelah repair
            print(f"  [Iter {iter_index}] Re-run Agent 5 (after repair)")
            rc, out = run([
                sys.executable, str(AGENTS / "agent5_contract_verification.py"),
                str(spec), str(repaired_sol), contract_name,
            ])
            (iter_dir / "agent5_rerun.log").write_text(out, encoding="utf-8")

            # Re-run A6 setelah repair
            print(f"  [Iter {iter_index}] Re-run Agent 6 (after repair)")
            rc, out = run([
                sys.executable, str(AGENTS / "agent6_build_slither.py"),
                str(repaired_sol), contract_name,
                str(iter_dir / "after_check"),
            ])
            (iter_dir / "agent6_rerun.log").write_text(out, encoding="utf-8")
            try:
                after_data = json.loads(out)
                slither_after.write_text(json.dumps(after_data, indent=2), encoding="utf-8")
            except Exception:
                slither_after.write_text(out, encoding="utf-8")

            # Re-run A7 setelah repair
            print(f"  [Iter {iter_index}] Re-run Agent 7 (after repair)")
            rc, out = run([
                sys.executable, str(AGENTS / "agent7_failure_taxonomy.py"),
                str(slither_after), str(repaired_sol), str(taxonomy_after),
            ])
            (iter_dir / "agent7_rerun.log").write_text(out, encoding="utf-8")

    else:
        result["repair_gate"] = "skip"

    # ── Tentukan final status iterasi ─────────────────────────────────────────
    final_taxonomy = taxonomy_after if taxonomy_after.exists() else taxonomy_before
    final_slither  = slither_after if slither_after.exists() else slither_before

    try:
        tax = json.loads(final_taxonomy.read_text(encoding="utf-8"))
        result["final_status"] = tax.get("status", "FAIL")
        result["final_findings"] = tax.get("details", {}).get("slither_checks", [])
        if repair_executed:
            result["repair_success"] = result["final_status"] == "PASS"
    except Exception:
        result["final_status"] = "FAIL"

    # Simpan metrics per iterasi
    metrics_path.write_text(json.dumps(result, indent=2), encoding="utf-8")
    return result


# =============================================================================
# MAIN
# =============================================================================

def main():
    if len(sys.argv) not in (2, 3):
        print("Usage: python pipeline_v2.py <instance_dir> [n_runs]")
        sys.exit(2)

    instance_dir = Path(sys.argv[1]).resolve()
    n_runs = int(sys.argv[2]) if len(sys.argv) == 3 else 1

    requirement = instance_dir / "requirement.txt"
    if not requirement.exists():
        print(f"[FAIL] requirement.txt not found: {requirement}")
        sys.exit(1)

    timestamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    exp_id = f"exp_{timestamp}_n{n_runs}"
    exp_dir = ROOT / "research" / "outputs" / "nl" / instance_dir.name / exp_id
    exp_dir.mkdir(parents=True, exist_ok=True)

    print(f"\n{'='*60}")
    print(f"EKSPERIMEN: {instance_dir.name} | {n_runs} run(s) | {exp_id}")
    print(f"{'='*60}")

    # ── Agent 1 (sekali) ──────────────────────────────────────────────────────
    print("\nAgent 1 - Requirement Parser")
    spec = exp_dir / "generated_spec.json"
    rc, out = run([
        sys.executable, str(AGENTS / "agent1_requirement_parser.py"),
        str(requirement), str(spec),
    ])
    fail_if(rc, "Agent 1", out, exp_dir / "agent1.log")

    try:
        contract_name = load_contract_name(spec)
    except Exception as e:
        msg = f"Failed to read contract.name: {e}"
        (exp_dir / "spec_name_error.log").write_text(msg, encoding="utf-8")
        print(f"[FAIL] {msg}")
        sys.exit(1)

    print(f"Contract name: {contract_name}")

    # ── Agent 2 (sekali) ──────────────────────────────────────────────────────
    print("Agent 2 - Spec Validation")
    rc, out = run([
        sys.executable, str(AGENTS / "agent2_spec_validation.py"),
        str(spec),
    ])
    fail_if(rc, "Agent 2", out, exp_dir / "agent2.log")

    # ── Loop Agent 3–9 ────────────────────────────────────────────────────────
    all_results = []

    for i in range(1, n_runs + 1):
        print(f"\n{'─'*60}")
        print(f"ITERASI {i}/{n_runs}")
        print(f"{'─'*60}")

        iter_dir = exp_dir / f"iter_{i:02d}"
        result = run_iteration(i, spec, contract_name, iter_dir)
        all_results.append(result)

        status_icon = "✓" if result["final_status"] == "PASS" else "✗"
        fail_info = f" (fail at {result['fail_at']})" if result["fail_at"] else ""
        repair_info = f" | repair: {result['repair_mode']}" if result["repair_mode"] else ""
        print(f"  → {status_icon} Iterasi {i}: {result['final_status']}{fail_info}{repair_info}")

    # ── Agent 10 (sekali, pakai hasil iterasi terakhir yang PASS) ─────────────
    print(f"\n{'─'*60}")
    print("Agent 10 - Reporting")

    # Cari iterasi terakhir yang PASS untuk dijadikan final report
    best = next((r for r in reversed(all_results) if r["final_status"] == "PASS"), all_results[-1])
    best_dir = Path(best["out_dir"])

    final_sol_candidates = [
        best_dir / f"{contract_name}.repaired.sol",
        best_dir / f"{contract_name}.enforced.sol",
    ]
    final_sol = next((p for p in final_sol_candidates if p.exists()), None)

    final_slither = best_dir / "slither_summary_after.json"
    if not final_slither.exists():
        final_slither = best_dir / "slither_summary_before.json"

    final_taxonomy = best_dir / "taxonomy_after.json"
    if not final_taxonomy.exists():
        final_taxonomy = best_dir / "taxonomy_before.json"

    metrics_path = exp_dir / "metrics.json"

    if final_sol and final_sol.exists() and final_slither.exists() and final_taxonomy.exists():
        rc, out = run([
            sys.executable, str(AGENTS / "agent10_reporting.py"),
            str(final_sol), str(final_slither), str(final_taxonomy),
            str(metrics_path),
        ])
        (exp_dir / "agent10.log").write_text(out, encoding="utf-8")
    else:
        print("  [WARN] Tidak ada iterasi yang cukup untuk Agent 10")

    # ── Buat experiment_summary.json 
    pass_list   = [r for r in all_results if r["final_status"] == "PASS"]
    fail_list   = [r for r in all_results if r["final_status"] == "FAIL"]
    repair_list = [r for r in all_results if r["repair_executed"]]

    # Hitung fail per agent
    fail_distribution = defaultdict(int)
    for r in fail_list:
        key = r["fail_at"] or "unknown"
        fail_distribution[key] += 1

    # Hitung repair mode distribution
    repair_modes = defaultdict(int)
    for r in repair_list:
        mode = r["repair_mode"] or "unknown"
        repair_modes[mode] += 1

    # Kumpulkan semua findings yang muncul
    all_findings = []
    for r in all_results:
        all_findings.extend(r.get("slither_findings", []))
    finding_freq = defaultdict(int)
    for f in all_findings:
        finding_freq[f] += 1

    repair_success_count = sum(1 for r in repair_list if r.get("repair_success") is True)
    repair_fail_count    = sum(1 for r in repair_list if r.get("repair_success") is False)

    summary = {
        "experiment_id": exp_id,
        "instance": instance_dir.name,
        "contract_name": contract_name,
        "n_runs": n_runs,

        "generation_quality": {
            "pass_count": len(pass_list),
            "fail_count": len(fail_list),
            "pass_rate": round(len(pass_list) / n_runs, 3),
            "fail_distribution": dict(fail_distribution),
        },

        "security_quality": {
            "zero_findings": sum(1 for r in all_results if not r.get("slither_findings")),
            "repair_needed": sum(1 for r in all_results if r["repair_gate"] == "repair"),
            "repair_skipped": sum(1 for r in all_results if r["repair_gate"] == "skip"),
            "no_actionable": sum(1 for r in all_results if r["repair_gate"] == "no_actionable"),
            "common_findings": dict(sorted(finding_freq.items(), key=lambda x: -x[1])),
        },

        "repair_effectiveness": {
            "attempted": len(repair_list),
            "success": repair_success_count,
            "fail": repair_fail_count,
            "success_rate": round(repair_success_count / len(repair_list), 3) if repair_list else None,
            "modes": dict(repair_modes),
        },

        "runs": all_results,
    }

    summary_path = exp_dir / "experiment_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    # ── Print ringkasan akhir 
    print(f"\n{'='*60}")
    print(f"EKSPERIMEN SELESAI")
    print(f"{'='*60}")
    print(f"  Pass rate       : {len(pass_list)}/{n_runs} ({summary['generation_quality']['pass_rate']*100:.0f}%)")
    print(f"  Fail distribution: {dict(fail_distribution) or 'none'}")
    print(f"  Repair attempted: {len(repair_list)}/{n_runs}")
    if repair_list:
        print(f"  Repair success  : {repair_success_count}/{len(repair_list)}")
        print(f"  Repair modes    : {dict(repair_modes)}")
    if finding_freq:
        print(f"  Top findings    : {list(finding_freq.keys())[:3]}")
    print(f"\n  Summary → {summary_path}")
    print(f"{'='*60}\n")


if __name__ == "__main__":
    main()