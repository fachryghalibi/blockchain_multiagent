import json
import os
import sys
from pathlib import Path
from openai import OpenAI

MODEL = os.getenv("OPENAI_MODEL", "gpt-4.1-mini")

SYSTEM_PROMPT = """You are a Solidity smart contract repair planner.

You are given:
- Slither findings summary
- Failure taxonomy summary

Your task:
- Decide whether repair is needed
- Produce a STRICT structured repair plan
- Be minimal, precise, and security-aware

SECURITY AWARENESS RULES:
- Preserve contract name, public interface, and state variables unless absolutely necessary
- Maintain Foundry and OpenZeppelin compatibility
- Do not introduce relative imports
- Avoid full rewrites
- Distinguish critical security issues from style/lint issues
- If a finding is an acceptable tradeoff (e.g. timestamp for explicit deadline logic), mark it as accept_if_unavoidable=true
- If fixing one issue may introduce another issue, prefer the safer modern Solidity pattern
- For ETH transfer:
  - The ONLY acceptable ETH transfer pattern is:
    (bool success,) = payable(recipient).call{value: amount}("");
    require(success, "Transfer failed");
  - State must be updated BEFORE the ETH transfer (checks-effects-interactions)
  - The function must use nonReentrant modifier
  - do NOT use .transfer() or .send() — these are also forbidden
  - do NOT use assembly
- If a finding must truly disappear, define forbidden patterns explicitly
- If a safer replacement pattern is known, define preferred patterns explicitly

Return JSON only with this schema:
{
  "status": "PASS",
  "strategy": "no_repair | patch_security | patch_mixed",
  "priority": "none | low | medium | high",
  "repair_mode": "skip | targeted_patch | guided_patch | strict_guided_patch",
  "targets": [
    {
      "type": "<finding>",
      "severity": "low | medium | high",
      "repair_strategy": "<clear strategy sentence>",
      "exact_patch_goal": "<what code-level change is expected>",
      "location_hint": ["<function_or_area>"],
      "must_change": true,
      "accept_if_unavoidable": false,
      "forbidden_patterns": ["<pattern>"],
      "preferred_patterns": ["<pattern>"],
      "reason": "<short reason>"
    }
  ],
  "global_constraints": [
    "<constraint>"
  ],
  "instructions": [
    "<instruction>"
  ],
  "expected_outcome": [
    "<expected outcome>"
  ],
  "reason": "<summary reason>"
}
"""

GLOBAL_CONSTRAINTS = [
    "Preserve contract name, public interface, and state variables unless absolutely necessary",
    "Maintain Foundry and OpenZeppelin compatibility",
    "Do not introduce relative imports",
    "Do not remove required escrow functions",
    "Use minimal safe changes; avoid full rewrite",
    "Keep the contract compilable",
]

# FIX: Hapus .transfer( dari forbidden_patterns pada low-level-calls dan reentrancy-unlimited-gas
# FIX: Update preferred_patterns ke pola CEI yang benar
FALLBACK_RULES = {
    "low-level-calls": {
        "severity": "high",
        "repair_strategy": (
            "Replace unsafe ETH transfer patterns using checks-effects-interactions. "
            "Update state BEFORE the transfer, then use: "
            "(bool success,) = payable(recipient).call{value: amount}(\"\"); require(success, \"Transfer failed\"); "
            "Ensure nonReentrant modifier is present."
        ),
        "exact_patch_goal": (
            "All ETH transfers use explicit success-checked call pattern. "
            "State is updated before transfer. nonReentrant is applied."
        ),
        "location_hint": ["release", "refund"],
        "must_change": True,
        "accept_if_unavoidable": False,
        # FIX: .transfer( dihapus dari forbidden — transfer juga Slither-detectable
        "forbidden_patterns": [
            ".send(",
            "assembly {"
        ],
        "preferred_patterns": [
            "nonReentrant",
            "checks-effects-interactions",
            "(bool success,) = payable(recipient).call{value: amount}(\"\")",
            "require(success, \"Transfer failed\")"
        ],
        "reason": (
            "Low-level call findings should be resolved with guarded CEI pattern, "
            "not by replacing with .transfer() which introduces gas-limit issues."
        ),
    },
    "missing-zero-check": {
        "severity": "high",
        "repair_strategy": "Add explicit zero-address validation before critical address assignment or ETH transfer operations.",
        "exact_patch_goal": "Require non-zero addresses before assigning buyer/seller or using transfer recipients.",
        "location_hint": ["participant setup", "release", "refund"],
        "must_change": True,
        "accept_if_unavoidable": False,
        "forbidden_patterns": [],
        "preferred_patterns": [
            "!= address(0)",
            "Zero address not allowed"
        ],
        "reason": "Missing zero checks can cause invalid recipients or unsafe state updates.",
    },
    "uninitialized-state": {
        "severity": "medium",
        "repair_strategy": "Initialize critical state variables safely either inline or in constructor without changing semantics.",
        "exact_patch_goal": "Ensure critical state variables are initialized explicitly.",
        "location_hint": ["state variables", "constructor"],
        "must_change": True,
        "accept_if_unavoidable": False,
        "forbidden_patterns": [],
        "preferred_patterns": [
            "constructor initialization",
            "inline default initialization"
        ],
        "reason": "Uninitialized state can lead to unsafe default behavior.",
    },
    "timestamp": {
        "severity": "medium",
        "repair_strategy": "Keep only essential deadline comparisons and simplify redundant timestamp logic while preserving escrow semantics.",
        "exact_patch_goal": "Reduce duplicate or unnecessary timestamp checks, but keep required deadline logic if unavoidable.",
        "location_hint": ["deposit", "refund", "deadline"],
        "must_change": True,
        "accept_if_unavoidable": True,
        "forbidden_patterns": [],
        "preferred_patterns": [
            "single clear deadline comparison"
        ],
        "reason": "Timestamp checks may be necessary for escrow deadlines, so reduce redundancy rather than forcing removal.",
    },
    "naming-convention": {
        "severity": "low",
        "repair_strategy": "Apply style cleanup only if it does not change external interface or semantics.",
        "exact_patch_goal": "Optionally improve internal naming only where harmless.",
        "location_hint": [],
        "must_change": False,
        "accept_if_unavoidable": True,
        "forbidden_patterns": [],
        "preferred_patterns": [
            "style-only cleanup"
        ],
        "reason": "Naming convention findings are usually non-critical.",
    },
    "assembly": {
        "severity": "medium",
        "repair_strategy": "Remove unnecessary inline assembly unless it is essential and safe.",
        "exact_patch_goal": "Eliminate unnecessary assembly introduced during repair.",
        "location_hint": ["transfer logic", "helper logic"],
        "must_change": True,
        "accept_if_unavoidable": False,
        "forbidden_patterns": [
            "assembly {"
        ],
        "preferred_patterns": [
            "plain Solidity"
        ],
        "reason": "Unexpected assembly may introduce complexity and new findings.",
    },
    "reentrancy-unlimited-gas": {
        "severity": "high",
        "repair_strategy": (
            "Harden payout flow with checks-effects-interactions and nonReentrant. "
            "Update all state BEFORE external call. "
            "Use: (bool success,) = payable(recipient).call{value: amount}(\"\"); require(success, \"Transfer failed\");"
        ),
        "exact_patch_goal": (
            "State updates happen before ETH transfer. "
            "nonReentrant modifier applied. Explicit success check present."
        ),
        "location_hint": ["release", "refund"],
        "must_change": True,
        "accept_if_unavoidable": False,
        # FIX: .transfer( dihapus dari forbidden
        "forbidden_patterns": [
            ".send(",
            "assembly {"
        ],
        "preferred_patterns": [
            "nonReentrant",
            "checks-effects-interactions",
            "(bool success,) = payable(recipient).call{value: amount}(\"\")",
            "require(success, \"Transfer failed\")"
        ],
        "reason": "CEI + nonReentrant + explicit success check is the correct modern pattern.",
    },
}

def fallback_decision(slither: dict, taxonomy: dict) -> dict:
    checks = slither.get("slither_checks", [])
    filtered_count = slither.get("slither_filtered", 0)
    failure_classes = taxonomy.get("failure_classes", [])

    if "Security Failure" not in failure_classes:
        return {
            "status": "PASS",
            "strategy": "no_repair",
            "priority": "none",
            "repair_mode": "skip",
            "targets": [],
            "global_constraints": GLOBAL_CONSTRAINTS,
            "instructions": [],
            "expected_outcome": [],
            "reason": "No repair required",
        }

    targets = []
    instructions = []
    expected_outcome = []

    for check in checks:
        rule = FALLBACK_RULES.get(check, {
            "severity": "medium",
            "repair_strategy": "Apply a minimal safe patch that reduces this finding without changing the public interface.",
            "exact_patch_goal": "Reduce the reported finding without introducing new unsafe patterns.",
            "location_hint": [],
            "must_change": True,
            "accept_if_unavoidable": True,
            "forbidden_patterns": [],
            "preferred_patterns": [],
            "reason": "Unknown finding handled conservatively.",
        })

        targets.append({
            "type": check,
            "severity": rule["severity"],
            "repair_strategy": rule["repair_strategy"],
            "exact_patch_goal": rule["exact_patch_goal"],
            "location_hint": rule["location_hint"],
            "must_change": rule["must_change"],
            "accept_if_unavoidable": rule["accept_if_unavoidable"],
            "forbidden_patterns": rule["forbidden_patterns"],
            "preferred_patterns": rule["preferred_patterns"],
            "reason": rule["reason"],
            "source": "fallback-rule",
        })

        instructions.append(rule["repair_strategy"])
        expected_outcome.append(f"Reduce or fix {check}")

    return {
        "status": "PASS",
        "strategy": "patch_security",
        "priority": "high" if filtered_count > 0 else "medium",
        "repair_mode": "strict_guided_patch",
        "targets": targets,
        "global_constraints": GLOBAL_CONSTRAINTS,
        "instructions": instructions,
        "expected_outcome": expected_outcome,
        "reason": "Fallback strict repair plan generated from Slither findings and taxonomy.",
    }

def main():
    if len(sys.argv) != 3:
        print("Usage: python agent8_repair_controller.py <slither_summary.json> <taxonomy.json>")
        sys.exit(2)

    slither_path = Path(sys.argv[1])
    taxonomy_path = Path(sys.argv[2])

    slither = json.loads(slither_path.read_text(encoding="utf-8"))
    taxonomy = json.loads(taxonomy_path.read_text(encoding="utf-8"))

    out_dir = slither_path.parent
    decision_path = out_dir / "decision.json"

    try:
        client = OpenAI()

        payload = {
            "slither_summary": slither,
            "taxonomy": taxonomy,
            "global_constraints": GLOBAL_CONSTRAINTS,
            "fallback_rules": FALLBACK_RULES,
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
            content = content.replace("json", "", 1).strip()

        decision = json.loads(content)

        if not isinstance(decision, dict) or "targets" not in decision:
            raise ValueError("Invalid planner output shape")

    except Exception:
        decision = fallback_decision(slither, taxonomy)

    decision_path.write_text(json.dumps(decision, indent=2), encoding="utf-8")
    print(json.dumps(decision, indent=2))

if __name__ == "__main__":
    main()