import json, re, sys
from typing import Any, Dict, List

PASCAL = re.compile(r"^[A-Z][A-Za-z0-9]*$")

def E(code: str, path: str, msg: str, details: Dict[str, Any] | None = None):
    return {"code": code, "path": path, "message": msg, "details": details or {}}

def is_bool(x: Any) -> bool:
    return isinstance(x, bool)

def main():
    if len(sys.argv) != 2:
        print("Usage: python json_validator_v0_1.py <spec.json>", file=sys.stderr)
        sys.exit(2)

    path = sys.argv[1]
    try:
        spec = json.load(open(path, "r", encoding="utf-8"))
    except json.JSONDecodeError as e:
        print(json.dumps({
            "status": "FAIL",
            "errors": [E("E_JSON_PARSE_ERROR", "$", f"Invalid JSON: {e.msg}", {"line": e.lineno, "col": e.colno})],
            "warnings": [],
            "summary": {"error_count": 1, "warning_count": 0}
        }, indent=2))
        sys.exit(1)

    errors: List[Dict[str, Any]] = []
    warnings: List[Dict[str, Any]] = []

    if "spec_version" not in spec:
        errors.append(E("E_SPEC_VERSION_MISSING", "$.spec_version", "spec_version is required"))
    elif spec["spec_version"] != "0.1":
        errors.append(E("E_SPEC_VERSION_UNSUPPORTED", "$.spec_version", "spec_version must be '0.1'", {"given": spec["spec_version"]}))

    c = spec.get("contract")
    if not isinstance(c, dict):
        errors.append(E("E_CONTRACT_FIELD_MISSING", "$.contract", "contract object is required"))
        c = {}
    for k in ["name", "kind", "asset"]:
        if not isinstance(c.get(k), str) or not c.get(k).strip():
            errors.append(E("E_CONTRACT_FIELD_MISSING", f"$.contract.{k}", f"contract.{k} is required and must be non-empty string"))
    if isinstance(c.get("name"), str) and c["name"] and not PASCAL.match(c["name"]):
        errors.append(E("E_CONTRACT_NAME_NOT_PASCALCASE", "$.contract.name", "contract.name must be PascalCase", {"given": c["name"]}))

    roles = spec.get("roles")
    if not isinstance(roles, list) or len(roles) == 0:
        errors.append(E("E_ROLES_MISSING_OR_EMPTY", "$.roles", "roles must be a non-empty array of strings"))
        roles_set = set()
    else:
        roles_set = set()
        for i, r in enumerate(roles):
            if not isinstance(r, str) or not r.strip():
                errors.append(E("E_ROLES_TYPE_INVALID", f"$.roles[{i}]", "role must be non-empty string"))
                continue
            if r in roles_set:
                errors.append(E("E_ROLE_DUPLICATE", f"$.roles[{i}]", "duplicate role", {"role": r}))
            roles_set.add(r)

    st = spec.get("state")
    if not isinstance(st, dict):
        errors.append(E("E_STATE_MISSING", "$.state", "state object is required"))
        vars_ = []
        enums = []
    else:
        vars_ = st.get("variables")
        enums = st.get("enums")
        if not isinstance(vars_, list):
            errors.append(E("E_STATE_VARIABLES_MISSING", "$.state.variables", "state.variables must be an array"))
            vars_ = []
        if not isinstance(enums, list):
            errors.append(E("E_ENUMS_MISSING", "$.state.enums", "state.enums must be an array"))
            enums = []

    seen_vars = set()
    for i, v in enumerate(vars_):
        if not isinstance(v, dict):
            errors.append(E("E_STATE_VAR_TYPE_INVALID", f"$.state.variables[{i}]", "variable must be object"))
            continue
        n, t = v.get("name"), v.get("type")
        if not isinstance(n, str) or not n.strip():
            errors.append(E("E_STATE_VAR_MISSING_NAME", f"$.state.variables[{i}].name", "variable name required"))
            continue
        if n in seen_vars:
            errors.append(E("E_STATE_VAR_DUPLICATE", f"$.state.variables[{i}].name", "duplicate state variable name", {"name": n}))
        seen_vars.add(n)
        if not isinstance(t, str) or not t.strip():
            errors.append(E("E_STATE_VAR_MISSING_TYPE", f"$.state.variables[{i}].type", "variable type required"))

    seen_enums = set()
    for i, e in enumerate(enums):
        if not isinstance(e, dict):
            errors.append(E("E_ENUM_TYPE_INVALID", f"$.state.enums[{i}]", "enum must be object"))
            continue
        en, vals = e.get("name"), e.get("values")
        if not isinstance(en, str) or not en.strip():
            errors.append(E("E_ENUM_MISSING_NAME", f"$.state.enums[{i}].name", "enum name required"))
            continue
        if en in seen_enums:
            errors.append(E("E_ENUM_DUPLICATE", f"$.state.enums[{i}].name", "duplicate enum name", {"name": en}))
        seen_enums.add(en)
        if not isinstance(vals, list) or len(vals) < 2 or not all(isinstance(x, str) and x.strip() for x in vals):
            errors.append(E("E_ENUM_VALUES_INVALID", f"$.state.enums[{i}].values", "values must be array of >=2 non-empty strings"))

    fns = spec.get("functions")
    if not isinstance(fns, list) or len(fns) == 0:
        errors.append(E("E_FUNCTIONS_MISSING_OR_EMPTY", "$.functions", "functions must be a non-empty array"))
        fns = []

    seen_fn = set()
    any_transfer = False
    any_state = False

    for i, fn in enumerate(fns):
        if not isinstance(fn, dict):
            errors.append(E("E_FUNCTION_TYPE_INVALID", f"$.functions[{i}]", "function must be object"))
            continue
        name = fn.get("name")
        access = fn.get("access")
        payable = fn.get("payable")
        transfers = fn.get("transfers")
        state_changes = fn.get("state_changes")

        if not isinstance(name, str) or not name.strip():
            errors.append(E("E_FUNCTION_NAME_MISSING", f"$.functions[{i}].name", "function name required"))
        else:
            if name in seen_fn:
                errors.append(E("E_FUNCTION_DUPLICATE", f"$.functions[{i}].name", "duplicate function name", {"name": name}))
            seen_fn.add(name)

        if not isinstance(access, str) or not access.strip():
            errors.append(E("E_FUNCTION_ACCESS_MISSING", f"$.functions[{i}].access", "access required"))
        else:
            if access not in {"public", "owner"} and access not in roles_set:
                errors.append(E("E_FUNCTION_ACCESS_INVALID", f"$.functions[{i}].access", "access must be public/owner/or role", {"given": access, "allowed_roles": sorted(roles_set)}))

        if not (is_bool(payable) and is_bool(transfers) and is_bool(state_changes)):
            errors.append(E("E_FUNCTION_FLAG_TYPE_INVALID", f"$.functions[{i}]", "payable/transfers/state_changes must be boolean"))
        else:
            any_transfer = any_transfer or transfers
            any_state = any_state or state_changes

    sec = spec.get("security")
    if not isinstance(sec, dict):
        errors.append(E("E_SECURITY_FIELD_MISSING", "$.security", "security object required"))
        sec = {}
    reent = sec.get("reentrancy_required")
    evreq = sec.get("events_required_for_state_change")
    if not is_bool(reent):
        errors.append(E("E_SECURITY_FIELD_TYPE_INVALID", "$.security.reentrancy_required", "must be boolean"))
    if not is_bool(evreq):
        errors.append(E("E_SECURITY_FIELD_TYPE_INVALID", "$.security.events_required_for_state_change", "must be boolean"))

    if any_transfer and reent is False:
        errors.append(E("E_REENTRANCY_REQUIRED_BUT_FALSE", "$.security.reentrancy_required", "must be true when any function has transfers=true"))
    if any_state and evreq is False:
        errors.append(E("E_EVENTS_REQUIRED_BUT_FALSE", "$.security.events_required_for_state_change", "must be true when any function has state_changes=true"))

    has_status = any(isinstance(v, dict) and v.get("name") == "status" for v in vars_)
    if has_status and len(enums) == 0:
        warnings.append(E("W_STATUS_USED_BUT_NO_ENUM", "$.state", "status variable exists but no enums defined"))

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
