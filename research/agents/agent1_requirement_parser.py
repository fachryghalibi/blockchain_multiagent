import json
import os
import sys
from pathlib import Path
from openai import OpenAI

MODEL = os.getenv("OPENAI_MODEL", "gpt-4.1-mini")

SYSTEM_PROMPT = """You are a precise smart-contract requirement parser.
Convert a natural-language requirement into SC-Spec JSON only.
Return valid JSON with no markdown fences and no extra text.

Schema:
{
  "spec_version": "0.1",
  "contract": { "name": str, "kind": str, "asset": str },
  "roles": [str, ...],
  "state": {
    "variables": [{"name": str, "type": str}, ...],
    "enums": [{"name": str, "values": [str, ...]}, ...]
  },
  "functions": [
    {
      "name": str,
      "access": str,
      "payable": bool,
      "transfers": bool,
      "state_changes": bool
    }
  ],
  "invariants": [str, ...],
  "security": {
    "reentrancy_required": bool,
    "events_required_for_state_change": bool
  }
}
Rules:
- spec_version must be "0.1"
- contract.name must be PascalCase
- Use only JSON
- Prefer minimal but complete fields
"""

def main():
    if len(sys.argv) != 3:
        print("Usage: python agent1_requirement_parser.py <requirement.txt> <output_spec.json>", file=sys.stderr)
        sys.exit(2)

    req_path = Path(sys.argv[1])
    out_path = Path(sys.argv[2])

    text = req_path.read_text(encoding="utf-8")
    client = OpenAI()

    user_prompt = f"Requirement:\n{text}\n\nReturn SC-Spec JSON only."

    resp = client.chat.completions.create(
        model=MODEL,
        temperature=0,
        messages=[
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": user_prompt},
        ],
    )

    content = resp.choices[0].message.content.strip()
    if content.startswith("```"):
        content = content.strip("`")
        content = content.replace("json", "", 1).strip()

    spec = json.loads(content)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(spec, indent=2), encoding="utf-8")
    print(json.dumps({"status": "PASS", "output": str(out_path)}, indent=2))

if __name__ == "__main__":
    main()
