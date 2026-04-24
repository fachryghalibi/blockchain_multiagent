import json
import sys
from pathlib import Path
import hashlib

def hash_file(path):
    data = Path(path).read_text(encoding="utf-8").encode()
    return hashlib.sha256(data).hexdigest()

def main():
    if len(sys.argv) != 5:
        print("Usage: python agent10_reporting.py <solidity.sol> <slither_summary.json> <taxonomy.json> <output.json>")
        sys.exit(2)

    sol = Path(sys.argv[1])
    slither = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    taxonomy = json.loads(Path(sys.argv[3]).read_text(encoding="utf-8"))

    checks = slither.get("slither_checks", [])
    result = {
        "status": taxonomy.get("status"),
        "code_hash": hash_file(sol),
        "compile_success": slither.get("compile_success", False),
        "slither_filtered": slither.get("slither_filtered", 0),
        "slither_checks": checks,
        "failure_classes": taxonomy.get("failure_classes", []),
        "security_summary": {
            "locked_ether": "locked-ether" in checks,
            "timestamp": "timestamp" in checks
        }
    }

    Path(sys.argv[4]).write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))

if __name__ == "__main__":
    main()
