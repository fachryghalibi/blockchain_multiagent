import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def main():
    if len(sys.argv) != 4:
        print("Usage: python agent5_contract_verification.py <spec.json> <solidity.sol> <contract_name>", file=sys.stderr)
        sys.exit(2)
    subprocess.run([sys.executable, str(ROOT / "research/validators/solidity_verifier_v0_1.py"), sys.argv[1], sys.argv[2], sys.argv[3]])

if __name__ == "__main__":
    main()
