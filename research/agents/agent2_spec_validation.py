import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

def main():
    if len(sys.argv) != 2:
        print("Usage: python agent2_spec_validation.py <spec.json>", file=sys.stderr)
        sys.exit(2)
    subprocess.run([sys.executable, str(ROOT / "research/validators/json_validator_v0_1.py"), sys.argv[1]])

if __name__ == "__main__":
    main()
