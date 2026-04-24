import json
import re
import sys
from typing import Any, Dict, List

def E(code: str, path: str, msg: str, details: Dict[str, Any] | None = None):
    return {"code": code, "path": path, "message": msg, "details": details or {}}

RE_PRAGMA = re.compile(r"pragma\s+solidity\s+\^0\.8\.24\s*;", re.M)
RE_SPDX = re.compile(r"//\s*SPDX-License-Identifier:\s*MIT", re.M)
RE_NAMED_IMPORT = re.compile(r'^\s*import\s*\{\s*[^}]+\s*\}\s*from\s*"[^"]+"\s*;\s*$', re.M)
RE_ANY_IMPORT = re.compile(r'^\s*import\s+.*;\s*$', re.M)
RE_RELATIVE_IMPORT = re.compile(r'from\s*"\s*(\./|\.\./)', re.M)
RE_CONTRACT = re.compile(r'\bcontract\s+([A-Za-z_][A-Za-z0-9_]*)\b')
RE_CTOR = re.compile(r'\bconstructor\s*\(([^)]*)\)\s*(?:[^{;]*)\{', re.S)
RE_OWNABLE_INIT = re.compile(r'\bOwnable\s*\(\s*msg\.sender\s*\)')
RE_RETURNS = re.compile(r'\breturns\s*\(([^)]*)\)', re.S)

def count_return_vars(returns_clause: str) -> int:
    s = returns_clause.strip()
    if not s:
        return 0
    return len([p for p in [x.strip() for x in s.split(",")] if p])

def main():
    if len(sys.argv) != 4:
        print("Usage: python solidity_verifier_v0_1.py <spec.json> <solidity_file.sol> <expected_contract_name>", file=sys.stderr)
        sys.exit(2)

    spec_path, sol_path, expected_name = sys.argv[1], sys.argv[2], sys.argv[3]

    try:
        json.load(open(spec_path, "r", encoding="utf-8"))
    except Exception as e:
        print(json.dumps({"status":"FAIL","errors":[E("E_SPEC_READ_FAIL","$.spec",f"Cannot read spec: {e}")],"warnings":[],"summary":{"error_count":1,"warning_count":0}}, indent=2))
        sys.exit(1)

    code = open(sol_path, "r", encoding="utf-8").read()

    errors: List[Dict[str, Any]] = []
    warnings: List[Dict[str, Any]] = []

    if not RE_SPDX.search(code):
        errors.append(E("E_SPDX_MISSING", "$.spdx", "Missing SPDX MIT header"))
    if not RE_PRAGMA.search(code):
        errors.append(E("E_PRAGMA_INVALID", "$.pragma", "pragma must be exactly ^0.8.24"))

    imports = RE_ANY_IMPORT.findall(code)
    if imports:
        for idx, imp in enumerate(imports):
            if not RE_NAMED_IMPORT.match(imp):
                errors.append(E("E_IMPORT_NOT_NAMED", f"$.imports[{idx}]", "Import must use named import syntax", {"import": imp.strip()}))
            if RE_RELATIVE_IMPORT.search(imp):
                errors.append(E("E_IMPORT_RELATIVE", f"$.imports[{idx}]", "Relative imports are not allowed", {"import": imp.strip()}))

    m = RE_CONTRACT.search(code)
    if not m:
        errors.append(E("E_CONTRACT_NOT_FOUND", "$.contract", "No contract definition found"))
    else:
        actual = m.group(1)
        if actual != expected_name:
            errors.append(E("E_CONTRACT_NAME_MISMATCH", "$.contract.name", "Contract name must match expected filename/name", {"expected": expected_name, "actual": actual}))

    mctor = RE_CTOR.search(code)
    if not mctor:
        errors.append(E("E_CONSTRUCTOR_MISSING", "$.constructor", "Constructor not found"))
    else:
        params = mctor.group(1).strip()
        if params != "":
            errors.append(E("E_CONSTRUCTOR_HAS_PARAMS", "$.constructor.params", "Constructor must have zero parameters", {"params": params}))

    if "Ownable" in code:
        if not RE_OWNABLE_INIT.search(code):
            errors.append(E("E_OWNABLE_INIT_MISSING", "$.ownable", "Ownable must be initialized with Ownable(msg.sender)"))

    for i, ret in enumerate(RE_RETURNS.findall(code)):
        n = count_return_vars(ret)
        if n > 5:
            errors.append(E("E_LONG_TUPLE_RETURN", f"$.functions[{i}].returns", "Functions must not return long tuples; return a struct instead", {"count": n}))

    if "event " not in code:
        warnings.append(E("W_NO_EVENTS_FOUND", "$.events", "No events found; state-changing ops should emit events"))

    has_eth_transfer = ("call{" in code) or (".transfer(" in code) or (".send(" in code)
    if has_eth_transfer and "ReentrancyGuard" not in code:
        warnings.append(E("W_REENTRANCY_GUARD_MISSING", "$.security", "ETH transfer detected but ReentrancyGuard not found (check manually)"))

    status = "PASS" if not errors else "FAIL"
    print(json.dumps({
        "status": status,
        "errors": errors,
        "warnings": warnings,
        "summary": {"error_count": len(errors), "warning_count": len(warnings)}
    }, indent=2))
    sys.exit(0 if status == "PASS" else 1)

if __name__ == "__main__":
    main()
