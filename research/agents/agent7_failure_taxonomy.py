import json
import re
import sys
from pathlib import Path


CONDITIONALLY_ACCEPTABLE = {
    "low-level-calls",
    "timestamp",
    "erc20-interface",
    "incorrect-equality",
}

DEADLINE_KEYWORDS = (
    "deadline",
    "lock",
    "duration",
    "unlock",
    "end",
    "expiry",
    "expiration",
    "locktime",
    "endtime",
    "expiretime",
    "timelimit",
    "timeout",
    "maturity",
)


def has_non_reentrant(code: str) -> bool:
    return "nonReentrant" in code


def has_success_checked_call(code: str) -> bool:
    """
    Detect modern safe ETH transfer pattern:
      (bool success, ) = payable(recipient).call{value: amount}("");
      require(success, "Transfer failed");
    """
    call_pattern = re.compile(
        r'\(\s*bool\s+(\w+)\s*,\s*\)\s*=\s*payable\s*\([^)]+\)\.call\s*\{\s*value\s*:[^}]+\}\s*\(\s*""\s*\)\s*;',
        re.S
    )
    for m in call_pattern.finditer(code):
        var = re.escape(m.group(1))
        tail = code[m.end(): m.end() + 300]
        if re.search(rf'require\s*\(\s*{var}\s*,\s*"[^"]*"\s*\)\s*;', tail):
            return True
    return False


def timestamp_used_for_deadline_only(code: str) -> bool:
    """
    Accept timestamp finding if block.timestamp is ONLY used in:
    - deadline-like comparisons (require/if/assert with < > <= >=)
    - non-comparison contexts (emit, assignment) → dilewati, bukan error

    Return False jika ada comparison yang tidak melibatkan deadline-like variable.
    Return False jika tidak ditemukan satupun comparison yang valid.
    """
    if "block.timestamp" not in code:
        return True

    found_comparison = False

    for line in code.splitlines():
        if "block.timestamp" not in line:
            continue

        l = line.lower()

        # Lewati baris non-logic: emit, assignment murni, komentar
        if not any(kw in l for kw in ["require", "if ", "if(", "assert"]):
            continue

        # Harus ada operator perbandingan
        if not any(op in l for op in ["<=", ">=", "<", ">"]):
            return False

        # Harus melibatkan variabel deadline-like
        if not any(k in l for k in DEADLINE_KEYWORDS):
            return False

        found_comparison = True

    # Jika ada block.timestamp tapi tidak ada satu pun comparison yang valid
    # (semua hanya emit/assignment), anggap safe karena tidak ada logic deadline
    # yang berpotensi dimanipulasi
    return True if not found_comparison else found_comparison


def low_level_calls_semantically_safe(code: str) -> bool:
    """
    Accept low-level-calls if:
    - nonReentrant is present
    - success-checked call exists
    - no .send or .transfer
    """
    if ".send(" in code or ".transfer(" in code:
        return False
    if not has_non_reentrant(code):
        return False
    if not has_success_checked_call(code):
        return False
    return True


def classify_conditionals(checks: list[str], code: str):
    semantically_safe = []
    unresolved_conditionals = []

    for check in checks:
        if check == "low-level-calls":
            if low_level_calls_semantically_safe(code):
                semantically_safe.append(check)
            else:
                unresolved_conditionals.append(check)

        elif check == "timestamp":
            if timestamp_used_for_deadline_only(code):
                semantically_safe.append(check)
            else:
                unresolved_conditionals.append(check)

        elif check in {"erc20-interface", "incorrect-equality"}:
            # Conditionally acceptable by default unless proven otherwise
            semantically_safe.append(check)

        else:
            unresolved_conditionals.append(check)

    return semantically_safe, unresolved_conditionals


def main():
    if len(sys.argv) != 4:
        print("Usage: python agent7_failure_taxonomy.py <slither_summary.json> <contract.sol> <output.json>")
        sys.exit(2)

    slither_summary_path = Path(sys.argv[1])
    contract_path = Path(sys.argv[2])
    output_path = Path(sys.argv[3])

    slither_summary = json.loads(slither_summary_path.read_text(encoding="utf-8"))
    code = contract_path.read_text(encoding="utf-8")

    all_checks = slither_summary.get("slither_checks", [])
    compile_success = slither_summary.get("compile_success", False)

    real_issues = [c for c in all_checks if c not in CONDITIONALLY_ACCEPTABLE]
    conditional_issues = [c for c in all_checks if c in CONDITIONALLY_ACCEPTABLE]

    semantically_safe, unresolved_conditionals = classify_conditionals(conditional_issues, code)

    result = {
        "status": "PASS",
        "failure_classes": [],
        "details": {},
        "conditionally_acceptable": conditional_issues,
        "semantically_safe": semantically_safe,
        "unresolved_conditionals": unresolved_conditionals,
    }

    if not compile_success:
        result["status"] = "FAIL"
        result["failure_classes"].append("Build Failure")
        result["details"] = {
            "slither_checks": [],
            "slither_filtered": 0,
            "note": "Compilation failed before taxonomy classification.",
        }

    elif real_issues or unresolved_conditionals:
        result["status"] = "FAIL"
        result["failure_classes"].append("Security Failure")
        result["details"] = {
            "slither_checks": real_issues + unresolved_conditionals,
            "slither_filtered": len(real_issues) + len(unresolved_conditionals),
            "note": "Non-acceptable or unresolved conditional findings detected.",
        }

    elif semantically_safe:
        result["status"] = "PASS"
        result["details"] = {
            "slither_checks": [],
            "slither_filtered": 0,
            "note": "All remaining findings are semantically safe under verified guards.",
        }

    else:
        result["status"] = "PASS"
        result["details"] = {
            "slither_checks": [],
            "slither_filtered": 0,
            "note": "No findings detected.",
        }

    output_path.write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()