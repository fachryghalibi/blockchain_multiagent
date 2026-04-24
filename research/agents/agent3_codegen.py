import json
import os
import sys
from pathlib import Path
from openai import OpenAI

MODEL = os.getenv("OPENAI_MODEL", "gpt-4.1-mini")

SYSTEM_PROMPT = """You generate Solidity smart contracts from SC-Spec JSON plus technical rules.
Return Solidity code only. No markdown fences.

Requirements:
- SPDX: MIT
- pragma solidity ^0.8.24;
- Use named imports only
- Avoid relative imports
- Contract name must match spec.contract.name
- Constructor must have zero parameters
- If Ownable is used, initialize with Ownable(msg.sender)
- Use events for state changes
- If ETH transfer exists, use ReentrancyGuard and nonReentrant where appropriate
- Keep code compatible with Foundry and modern OpenZeppelin
- Prefer simple, compileable, readable code
"""

def main():
    if len(sys.argv) != 4:
        print("Usage: python agent3_codegen.py <spec.json> <technical_rules.json> <output.sol>", file=sys.stderr)
        sys.exit(2)

    spec_path = Path(sys.argv[1])
    rules_path = Path(sys.argv[2])
    out_path = Path(sys.argv[3])

    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    rules = json.loads(rules_path.read_text(encoding="utf-8"))

    client = OpenAI()
    user_prompt = (
        "SC-Spec JSON:\n" + json.dumps(spec, indent=2) +
        "\n\nTechnical Rules JSON:\n" + json.dumps(rules, indent=2) +
        "\n\nReturn only the final Solidity contract source."
    )

    resp = client.chat.completions.create(
        model=MODEL,
        temperature=0,
        messages=[
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": user_prompt},
        ],
    )

    code = resp.choices[0].message.content.strip()
    if code.startswith("```"):
        code = code.strip("`")
        code = code.replace("solidity", "", 1).strip()

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(code + ("\n" if not code.endswith("\n") else ""), encoding="utf-8")
    print(json.dumps({"status": "PASS", "output": str(out_path)}, indent=2))

if __name__ == "__main__":
    main()
