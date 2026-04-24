import json
import re
import sys
from pathlib import Path


def ensure_import_after_pragma(code: str, import_line: str) -> str:
    if import_line in code:
        return code

    pragma_match = re.search(r'pragma\s+solidity\s+\^0\.8\.24\s*;\s*', code)
    if pragma_match:
        idx = pragma_match.end()
        return code[:idx] + "\n" + import_line + "\n" + code[idx:]

    return import_line + "\n" + code


def fix_oz_import_paths(line: str) -> str:
    """
    Normalisasi path import OpenZeppelin yang salah ke format yang benar.
    Menangani berbagai pola yang sering dihasilkan LLM:
      "openzeppelin/token/..."           → "@openzeppelin/contracts/token/..."
      "@openzeppelin/token/..."          → "@openzeppelin/contracts/token/..."
      "openzeppelin-contracts/token/..." → "@openzeppelin/contracts/token/..."
    """
    # Pola: from "openzeppelin/..." (tanpa @ dan tanpa contracts/)
    line = re.sub(
        r'from\s*"openzeppelin/(?!contracts/)([^"]+)"',
        r'from "@openzeppelin/contracts/\1"',
        line
    )
    # Pola: from "@openzeppelin/..." (ada @ tapi tanpa contracts/)
    line = re.sub(
        r'from\s*"@openzeppelin/(?!contracts/)([^"]+)"',
        r'from "@openzeppelin/contracts/\1"',
        line
    )
    # Pola: from "openzeppelin-contracts/..."
    line = re.sub(
        r'from\s*"openzeppelin-contracts/([^"]+)"',
        r'from "@openzeppelin/contracts/\1"',
        line
    )
    return line


def normalize_openzeppelin_imports(code: str) -> str:
    """
    Bersihkan import OpenZeppelin yang salah/duplikat, lalu inject
    versi yang benar hanya jika memang dibutuhkan oleh kode.
    """
    lines = code.splitlines()

    need_ownable = "Ownable" in code
    need_reentrancy = "ReentrancyGuard" in code

    cleaned = []
    seen_imports = set()

    for line in lines:
        stripped = line.strip()

        if stripped.startswith("import"):
            # Hapus SEMUA variasi import Ownable (path apapun) — akan di-inject ulang
            if "Ownable.sol" in stripped and "openzeppelin" in stripped:
                continue

            # Hapus SEMUA variasi import ReentrancyGuard (path apapun) — akan di-inject ulang
            # Mencakup: security/ReentrancyGuard.sol (OZ v4), utils/ReentrancyGuard.sol (OZ v5)
            if "ReentrancyGuard.sol" in stripped and "openzeppelin" in stripped:
                continue

            # Normalisasi path import OZ lain yang salah (IERC721, ERC20, ERC1155, dll)
            line = fix_oz_import_paths(line)
            stripped = line.strip()

            # Hindari import duplikat
            if stripped in seen_imports:
                continue
            seen_imports.add(stripped)

        cleaned.append(line)

    code = "\n".join(cleaned)

    if need_ownable:
        code = ensure_import_after_pragma(
            code,
            'import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";'
        )

    if need_reentrancy:
        code = ensure_import_after_pragma(
            code,
            'import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";'
        )

    return code


def fix_ownable_constructor(code: str) -> str:
    """
    Pastikan constructor yang memanggil Ownable()
    selalu menggunakan Ownable(msg.sender).
    """
    if "Ownable" not in code:
        return code

    code = re.sub(
        r'\bOwnable\s*\(\s*\)',
        'Ownable(msg.sender)',
        code
    )

    return code


def inject_guard_once(code: str, fn_name: str, guard_lines: list[str]) -> str:
    pattern = rf'(function\s+{fn_name}\s*\([^)]*\)\s*(?:external|public|internal|private)?[^{{]*\{{)'
    match = re.search(pattern, code, flags=re.S)
    if not match:
        return code

    fn_start = match.start()
    next_fn = re.search(r'\n\s*function\s+\w+\s*\(', code[match.end():], flags=re.S)
    fn_end = match.end() + next_fn.start() if next_fn else len(code)
    fn_block = code[fn_start:fn_end]

    if all(g in fn_block for g in guard_lines):
        return code

    injection = "\n" + "\n".join(f"        {g}" for g in guard_lines)
    return re.sub(pattern, rf'\1{injection}', code, count=1, flags=re.S)


def apply_invariant_guards(code: str, invariants: list[str]) -> str:
    lowered = [x.lower() for x in invariants]

    if any(
        ("deposit only when created" in x) or
        ("deposit must be done before deadline" in x)
        for x in lowered
    ):
        guards = []
        if "Status.Created" in code:
            guards.append('require(status == Status.Created, "Invalid status");')
        if "deadline" in code:
            deadline_guard = 'require(block.timestamp <= deadline, "Deposit must be done before deadline");'
            if deadline_guard not in code:
                guards.append(deadline_guard)

        if guards:
            code = inject_guard_once(code, "deposit", guards)

    if any(
        ("release only when funded" in x) or
        ("release only allowed after deposit and before refund" in x)
        for x in lowered
    ):
        guards = []
        if "Status.Funded" in code:
            guards.append('require(status == Status.Funded, "Invalid status");')
        elif "Status.Deposited" in code:
            guards.append('require(status == Status.Deposited, "Release only allowed after deposit and before refund");')

        if guards:
            code = inject_guard_once(code, "release", guards)

    if any(
        ("refund only when funded and after deadline" in x) or
        ("refund only allowed after deadline if not released" in x)
        for x in lowered
    ):
        guards = []
        if "Status.Funded" in code:
            guards.append('require(status == Status.Funded, "Invalid status");')
            guards.append('require(block.timestamp > deadline, "Deadline not reached");')
        elif "Status.Deposited" in code:
            guards.append('require(block.timestamp > deadline, "Refund only allowed after deadline");')
            guards.append('require(status == Status.Deposited, "Refund only allowed if not released");')

        if guards:
            code = inject_guard_once(code, "refund", guards)

    return code


def dedupe_blank_lines(code: str) -> str:
    code = re.sub(r'\n{3,}', '\n\n', code)
    return code.strip() + "\n"


def main():
    if len(sys.argv) != 4:
        print(
            "Usage: python agent4_spec_enforcement.py <spec.json> <input.sol> <output.sol>",
            file=sys.stderr
        )
        sys.exit(2)

    spec_path = Path(sys.argv[1])
    in_sol = Path(sys.argv[2])
    out_sol = Path(sys.argv[3])

    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    code = in_sol.read_text(encoding="utf-8")

    invariants = spec.get("invariants", [])
    sec = spec.get("security", {})
    reentrancy_required = sec.get("reentrancy_required", False)

    # 1. Normalisasi semua import OZ (path salah, duplikat, versi lama)
    code = normalize_openzeppelin_imports(code)

    # 2. Pastikan Ownable(msg.sender) bukan Ownable()
    code = fix_ownable_constructor(code)

    # 3. Jika security minta reentrancy guard
    if reentrancy_required and "ReentrancyGuard" in code:
        code = ensure_import_after_pragma(
            code,
            'import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";'
        )

    # 4. Inject invariant guards
    code = apply_invariant_guards(code, invariants)

    # 5. Rapikan newline
    code = dedupe_blank_lines(code)

    out_sol.parent.mkdir(parents=True, exist_ok=True)
    out_sol.write_text(code, encoding="utf-8")
    print('{"status":"PASS"}')


if __name__ == "__main__":
    main()