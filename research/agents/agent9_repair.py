import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from openai import OpenAI

MODEL = os.getenv("OPENAI_MODEL", "gpt-4.1-mini")
ROOT = Path(__file__).resolve().parents[2]

SYSTEM_PROMPT = """You are a Solidity smart contract repair executor.

You are given:
- a structured repair plan
- a Solidity contract
- optional validation feedback from a previous failed attempt

Your job:
- execute the repair plan with minimal necessary code changes
- preserve contract name, public interface, and state variables unless absolutely necessary
- maintain Foundry and OpenZeppelin compatibility
- do not introduce relative imports
- keep the contract compilable

IMPORTANT:
- This is an execution task, not a planning task
- If a target has must_change=true, you MUST make a concrete code change that addresses it
- Do not leave forbidden patterns unchanged when must_change=true
- Prefer targeted edits over broad rewrites

CRITICAL ETH TRANSFER RULES — STRICTLY FOLLOW:
- NEVER use .transfer() — it is forbidden
- NEVER use .send() — it is forbidden
- NEVER use assembly for ETH transfer
- The ONLY acceptable ETH transfer pattern is ALL THREE of these together:
  1. Update ALL state variables BEFORE the external call (checks-effects-interactions)
  2. (bool success,) = payable(recipient).call{value: amount}("");
  3. require(success, "Transfer failed");
- The function MUST have nonReentrant modifier from OpenZeppelin ReentrancyGuard
- This applies to ALL functions that send ETH (release, refund, etc.)

Return Solidity code only. No markdown fences. No explanation.
"""


def needs_repair(decision: dict) -> tuple[bool, str]:
    """
    Tentukan apakah repair benar-benar diperlukan berdasarkan decision dari Agent 8.

    Repair di-SKIP jika:
    1. repair_mode == "skip"
    2. strategy == "no_repair"
    3. Tidak ada target dengan must_change=True

    Returns:
        (should_repair: bool, reason: str)
    """
    repair_mode = decision.get("repair_mode", "")
    strategy = decision.get("strategy", "")
    targets = decision.get("targets", [])

    if repair_mode == "skip":
        return False, "repair_mode is 'skip'"

    if strategy == "no_repair":
        return False, "strategy is 'no_repair'"

    # Cek apakah ada target yang benar-benar wajib diubah
    must_change_targets = [
        t for t in targets
        if isinstance(t, dict) and t.get("must_change", False)
    ]

    if not must_change_targets:
        return False, "no targets with must_change=True"

    # Cek apakah semua target accept_if_unavoidable=True dan tidak ada yang must_change strict
    all_acceptable = all(
        t.get("accept_if_unavoidable", False)
        for t in must_change_targets
    )
    if all_acceptable:
        return False, "all must_change targets are accept_if_unavoidable=True (safe to skip)"

    return True, "repair required"


def copy_if_exists(src: Path, dst: Path) -> None:
    if not src.exists():
        return
    if src.is_dir():
        shutil.copytree(src, dst, dirs_exist_ok=True)
    else:
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)


def extract_contract_name(code: str) -> str:
    m = re.search(r"\bcontract\s+([A-Za-z_][A-Za-z0-9_]*)\b", code)
    if not m:
        raise ValueError("No contract name found")
    return m.group(1)


def build_workspace(sol_code: str, contract_name: str, temp_root: Path) -> Path:
    workspace = temp_root / "compile_guard_workspace"
    if workspace.exists():
        shutil.rmtree(workspace)

    (workspace / "src").mkdir(parents=True, exist_ok=True)
    (workspace / "src" / f"{contract_name}.sol").write_text(sol_code, encoding="utf-8")

    copy_if_exists(ROOT / "foundry.toml", workspace / "foundry.toml")
    copy_if_exists(ROOT / "remappings.txt", workspace / "remappings.txt")
    copy_if_exists(ROOT / "lib", workspace / "lib")

    return workspace


def is_compilable(sol_code: str, temp_root: Path) -> tuple[bool, str]:
    try:
        contract_name = extract_contract_name(sol_code)
    except Exception as e:
        return False, str(e)

    workspace = build_workspace(sol_code, contract_name, temp_root)
    p = subprocess.run(
        ["forge", "build", "-vvv"],
        cwd=str(workspace),
        capture_output=True,
        text=True,
        check=False,
    )
    out = (p.stdout or "") + (p.stderr or "")
    ok = ("Compiler run successful" in out) or ("Compilation succeeded" in out)
    return ok, out


def patch_low_level_calls_full(code: str) -> str:
    already_correct = re.search(
        r'payable\s*\(\s*\w+\s*\)\.call\s*\{\s*value\s*:',
        code
    )

    if already_correct:
        code = re.sub(
            r'(\(\s*bool\s+(\w+)\s*,\s*\)\s*=\s*payable\s*\([^)]+\)\.call\s*\{[^}]+\}\s*\(\s*""\s*\)\s*;)'
            r'(?!\s*\n?\s*require\s*\(\s*\2)',
            r'\1\n        require(\2, "Transfer failed");',
            code,
            flags=re.S
        )
        return code

    # Ganti payable(x).transfer(amount)
    code = re.sub(
        r'payable\s*\(\s*(\w+)\s*\)\.transfer\s*\(\s*(\w+)\s*\)\s*;',
        r'(bool success,) = payable(\1).call{value: \2}("");\n        require(success, "Transfer failed");',
        code,
        flags=re.S,
    )

    # Ganti x.transfer(amount)
    code = re.sub(
        r'(\w+)\.transfer\s*\(\s*(\w+)\s*\)\s*;',
        r'(bool success,) = payable(\1).call{value: \2}("");\n        require(success, "Transfer failed");',
        code,
        flags=re.S,
    )

    # Tambahkan require(success) jika call sudah benar tapi tanpa check
    code = re.sub(
        r'(\(\s*bool\s+(\w+)\s*,\s*\)\s*=\s*(\w+)\.call\s*\{\s*value\s*:\s*(\w+)\s*\}\s*\(\s*""\s*\)\s*;)'
        r'(?!\s*\n?\s*require\s*\(\s*\2)',
        r'\1\n        require(\2, "Transfer failed");',
        code,
        flags=re.S,
    )

    return code


def patch_missing_zero_check(code: str) -> str:
    if "setBuyer" in code and "require(_buyer != address(0)" not in code:
        code = code.replace(
            "buyer = _buyer;",
            'require(_buyer != address(0), "Zero address not allowed");\n        buyer = _buyer;'
        )

    if "setSeller" in code and "require(_seller != address(0)" not in code:
        code = code.replace(
            "seller = _seller;",
            'require(_seller != address(0), "Zero address not allowed");\n        seller = _seller;'
        )

    return code


def patch_timestamp_simplify(code: str) -> str:
    return re.sub(
        r'(require\(block\.timestamp\s*[<>=!]+\s*deadline,[^\n]*\);\s*){2,}',
        r"\1",
        code
    )


def patch_uninitialized_state(code: str) -> str:
    code = re.sub(
        r'address public (\w+);',
        r'address public \1 = address(0);',
        code
    )
    code = re.sub(
        r'uint256 public (\w+);',
        r'uint256 public \1 = 0;',
        code
    )
    return code


def apply_template_repairs(code: str, decision: dict) -> str:
    targets = decision.get("targets", [])
    target_types = {t.get("type") for t in targets if isinstance(t, dict)}

    if "missing-zero-check" in target_types:
        code = patch_missing_zero_check(code)

    if "low-level-calls" in target_types or "reentrancy-unlimited-gas" in target_types:
        code = patch_low_level_calls_full(code)

    if "timestamp" in target_types:
        code = patch_timestamp_simplify(code)

    if "uninitialized-state" in target_types:
        code = patch_uninitialized_state(code)

    if "assembly" in target_types:
        code = re.sub(r'assembly\s*\{[^}]*\}', '', code, flags=re.S)

    return code


def verify_targets(code: str, decision: dict) -> list[str]:
    issues = []
    targets = decision.get("targets", [])
    normalized = re.sub(r"\s+", "", code)

    for t in targets:
        if not isinstance(t, dict):
            continue

        ttype = t.get("type")
        must_change = bool(t.get("must_change", False))
        accept_if_unavoidable = bool(t.get("accept_if_unavoidable", False))
        forbidden = t.get("forbidden_patterns", [])

        # Skip verifikasi untuk target yang accept_if_unavoidable
        if accept_if_unavoidable and not must_change:
            continue

        for pattern in forbidden:
            if pattern and pattern.replace(" ", "") in normalized:
                issues.append(f"forbidden pattern still present: {pattern}")

        if ttype == "low-level-calls" and must_change:
            has_call = bool(re.search(r'\.call\s*\{\s*value\s*:', code))
            has_success_check = bool(re.search(r'require\s*\(\s*\w+\s*,\s*"[^"]*"\s*\)', code))
            has_send = ".send(" in code
            has_transfer = ".transfer(" in code

            if has_send:
                issues.append("low-level-calls: .send() still present (forbidden)")
            elif has_transfer:
                issues.append("low-level-calls: .transfer() still present (use call pattern instead)")
            elif has_call and not has_success_check:
                issues.append("low-level-calls: .call used but missing require(success) check")

        elif ttype == "missing-zero-check" and must_change:
            if not re.search(r'!=\s*address\(0\)', code) and "Zero address not allowed" not in code:
                issues.append("missing-zero-check not added")

        elif ttype == "assembly" and must_change:
            if re.search(r'assembly\s*\{', code):
                issues.append("assembly still present")

    return list(set(issues))


def llm_execute(code: str, decision: dict, previous_issues: list[str] | None = None) -> str:
    client = OpenAI()

    payload = {
        "repair_plan": decision,
        "contract_code": code,
        "validation_feedback": previous_issues or [],
    }

    resp = client.chat.completions.create(
        model=MODEL,
        temperature=0,
        messages=[
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": json.dumps(payload, indent=2)},
        ],
    )

    content = resp.choices[0].message.content.strip()
    if content.startswith("```"):
        content = content.strip("`")
        content = content.replace("solidity", "", 1).strip()

    return content


def main():
    if len(sys.argv) != 4:
        print("Usage: python agent9_repair.py <decision.json> <input.sol> <output.sol>")
        sys.exit(2)

    decision_path = Path(sys.argv[1])
    input_sol_path = Path(sys.argv[2])
    output_sol_path = Path(sys.argv[3])

    decision = json.loads(decision_path.read_text(encoding="utf-8"))
    original_code = input_sol_path.read_text(encoding="utf-8")
    compile_log_path = output_sol_path.parent / "agent9_compile_guard.log"

    # ── SKIP CHECK ──────────────────────────────────────────────
    should_repair, skip_reason = needs_repair(decision)
    if not should_repair:
        # Salin file asli tanpa modifikasi apapun
        output_sol_path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(input_sol_path, output_sol_path)
        print(json.dumps({
            "status": "PASS",
            "mode": "skip",
            "skip_reason": skip_reason,
            "targets": [],
            "remaining_target_issues": [],
            "last_error": None,
        }, indent=2))
        return
    # ─────────────────────────────────────────────────────────────

    code = original_code
    final_mode = "fallback_copy"
    last_error = None

    try:
        # Step 1: deterministic template repair
        templated = apply_template_repairs(original_code, decision)
        template_issues = verify_targets(templated, decision)
        templated_ok, templated_log = is_compilable(templated, output_sol_path.parent / "template_check")

        compile_log_path.write_text(
            "=== TEMPLATE CHECK ===\n" + templated_log +
            "\n\n=== TEMPLATE VERIFICATION ===\n" + "\n".join(template_issues or ["OK"]),
            encoding="utf-8"
        )

        if templated_ok and not template_issues:
            code = templated
            final_mode = "template_only"
        elif templated_ok:
            code = templated

        # Step 2: LLM execution attempt 1
        try:
            executed = llm_execute(code, decision, previous_issues=template_issues)
            if "contract " in executed:
                executed_issues = verify_targets(executed, decision)
                executed_ok, executed_log = is_compilable(executed, output_sol_path.parent / "executed_check_1")

                with compile_log_path.open("a", encoding="utf-8") as f:
                    f.write("\n\n=== EXECUTED CHECK 1 ===\n")
                    f.write(executed_log)
                    f.write("\n\n=== EXECUTED VERIFICATION 1 ===\n")
                    f.write("\n".join(executed_issues or ["OK"]))

                if executed_ok and not executed_issues:
                    code = executed
                    final_mode = "llm_execute_v1"
                elif executed_ok:
                    code = executed
                    final_mode = "llm_execute_v1_partial"

                    # Step 3: retry dengan feedback
                    try:
                        print("⚠️ RETRY TRIGGERED:", executed_issues)
                        retried = llm_execute(executed, decision, previous_issues=executed_issues)
                        if "contract " in retried:
                            retried_issues = verify_targets(retried, decision)
                            retried_ok, retried_log = is_compilable(retried, output_sol_path.parent / "executed_check_2")

                            with compile_log_path.open("a", encoding="utf-8") as f:
                                f.write("\n\n=== EXECUTED CHECK 2 ===\n")
                                f.write(retried_log)
                                f.write("\n\n=== EXECUTED VERIFICATION 2 ===\n")
                                f.write("\n".join(retried_issues or ["OK"]))

                            if retried_ok and not retried_issues:
                                code = retried
                                final_mode = "llm_execute_v2"
                    except Exception as e:
                        last_error = f"retry_error: {e}"

        except Exception as e:
            last_error = f"execute_error: {e}"

        # Final compile guard
        final_ok, final_log = is_compilable(code, output_sol_path.parent / "final_check")
        final_issues = verify_targets(code, decision)

        with compile_log_path.open("a", encoding="utf-8") as f:
            f.write("\n\n=== FINAL CHECK ===\n")
            f.write(final_log)
            f.write("\n\n=== FINAL VERIFICATION ===\n")
            f.write("\n".join(final_issues or ["OK"]))

        # Jangan output kode yang broken
        if not final_ok or "contract " not in code:
            code = original_code
            final_mode = "fallback_copy_compile_guard"

        output_sol_path.write_text(code, encoding="utf-8")

        status = "PASS" if final_ok else "FAIL"
        print(json.dumps({
            "status": status,
            "mode": final_mode,
            "targets": [t.get("type") for t in decision.get("targets", []) if isinstance(t, dict)],
            "remaining_target_issues": final_issues,
            "last_error": last_error,
        }, indent=2))

    except Exception as e:
        output_sol_path.write_text(original_code, encoding="utf-8")
        print(json.dumps({
            "status": "FAIL",
            "mode": "fatal_fallback_copy",
            "error": str(e),
        }, indent=2))


if __name__ == "__main__":
    main()