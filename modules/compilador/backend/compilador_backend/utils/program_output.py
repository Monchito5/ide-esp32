# Archivo: modules/compilador/backend/compilador_backend/utils/program_output.py
"""Validacion estructural C/C++ y evaluacion segura de salida estandar para SALIDA."""

import ast
import operator
import re

_MAX_LOOP_ITERS = 64
_MAX_OUTPUT_LINES = 100

_BINARY_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
}

_UNARY_OPS = {
    ast.UAdd: operator.pos,
    ast.USub: operator.neg,
}

_LOG_LEVEL_PREFIX = {
    "ESP_LOGI": "I",
    "ESP_LOGW": "W",
    "ESP_LOGE": "E",
    "ESP_LOGD": "D",
    "ESP_LOGV": "V",
}

_DECL_RE = re.compile(
    r"^(?:const\s+|static\s+|volatile\s+)*"
    r"(?:unsigned\s+|signed\s+)?"
    r"(?:int|float|double|bool|char|long|short|uint8_t|uint16_t|uint32_t|int8_t|int16_t|int32_t|size_t|String)"
    r"(?:\s*\*|\s*\[\s*\])?\s+([A-Za-z_]\w*)(?:\s*\[\s*\])?\s*=\s*(.+)$"
)
_ASSIGN_RE = re.compile(r"^([A-Za-z_]\w*)\s*=\s*(.+)$")
_FOR_RE = re.compile(
    r"^for\s*\(\s*(?:(?:int|size_t|uint\d+_t)\s+)?([A-Za-z_]\w*)\s*=\s*([A-Za-z_]\w*|-?\d+)\s*;\s*"
    r"([A-Za-z_]\w*)\s*(<=|<|>=|>)\s*([A-Za-z_]\w*|-?\d+)\s*;\s*([^)]+)\)$"
)
_FORMAT_SPEC_RE = re.compile(r"%(%|(?:\.\d+)?[diufsxXceg]|l[duix]|zu)")


def _strip_comments_and_strings(source: str) -> tuple[str, bool]:
    """Reemplaza comentarios y literales string/char por espacios conservando saltos de linea."""
    out: list[str] = []
    i = 0
    n = len(source)
    unclosed_comment = False

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            out.append("  ")
            i += 2
            while i < n and source[i] != "\n":
                out.append(" ")
                i += 1
            continue
        if ch == "/" and nxt == "*":
            out.append("  ")
            i += 2
            closed = False
            while i < n:
                if source[i] == "*" and i + 1 < n and source[i + 1] == "/":
                    out.append("  ")
                    i += 2
                    closed = True
                    break
                out.append("\n" if source[i] == "\n" else " ")
                i += 1
            if not closed:
                unclosed_comment = True
            continue
        if ch in ('"', "'"):
            quote = ch
            out.append(" ")
            i += 1
            while i < n:
                if source[i] == "\\":
                    out.append(" ")
                    if i + 1 < n:
                        out.append("\n" if source[i + 1] == "\n" else " ")
                    i += 2
                    continue
                if source[i] == quote:
                    out.append(" ")
                    i += 1
                    break
                out.append("\n" if source[i] == "\n" else " ")
                i += 1
            continue
        out.append(ch)
        i += 1

    return "".join(out), unclosed_comment


def _check_balance(masked: str, filename: str) -> list[dict]:
    diagnostics: list[dict] = []
    pairs = {"(": ")", "{": "}", "[": "]"}
    closing = {")": "(", "}": "{", "]": "["}
    stack: list[tuple[str, int, int]] = []
    line = 1
    col = 0

    for ch in masked:
        if ch == "\n":
            line += 1
            col = 0
            continue
        col += 1
        if ch in pairs:
            stack.append((ch, line, col))
        elif ch in closing:
            if not stack or stack[-1][0] != closing[ch]:
                diagnostics.append(
                    {
                        "file": filename,
                        "line": line,
                        "column": max(col, 1),
                        "severity": "error",
                        "message": f"'{ch}' inesperado sin apertura.",
                    }
                )
            else:
                stack.pop()

    for opener, open_line, open_col in stack:
        diagnostics.append(
            {
                "file": filename,
                "line": open_line,
                "column": max(open_col, 1),
                "severity": "error",
                "message": f"Falta cierre '{pairs[opener]}' para '{opener}'.",
            }
        )
    return diagnostics


def _check_missing_semicolons(masked: str, filename: str) -> list[dict]:
    diagnostics: list[dict] = []
    lines = masked.splitlines()
    brace_depth = 0
    paren_depth = 0

    for idx, raw in enumerate(lines):
        stripped = raw.strip()
        if not stripped:
            continue

        # Calcular profundidades antes/despues de la linea
        open_b = raw.count("{")
        close_b = raw.count("}")
        paren_depth_before = paren_depth
        paren_depth += raw.count("(") - raw.count(")")
        brace_depth_before = brace_depth
        brace_depth = max(0, brace_depth + open_b - close_b)

        if stripped.startswith("#"):
            continue
        if brace_depth_before == 0 and "(" in stripped:
            # Firma o definicion de funcion en nivel superior
            continue
        if paren_depth_before != 0 or paren_depth != 0:
            continue
        if stripped.endswith((";", "{", "}", ":", ",", "\\")):
            continue
        if re.match(r"^(if|else|for|while|switch|do)\b", stripped):
            continue

        next_non_empty = ""
        for next_raw in lines[idx + 1 :]:
            cand = next_raw.strip()
            if cand:
                next_non_empty = cand
                break

        if next_non_empty.startswith(
            ("{", "(", "[", ".", "->", "+", "-", "*", "/", "&", "|", "?", ":", ",", ";")
        ):
            continue

        col = max(len(raw.rstrip()), 1)
        diagnostics.append(
            {
                "file": filename,
                "line": idx + 1,
                "column": col,
                "severity": "error",
                "message": "Falta ';' al final de la instrucción.",
            }
        )
    return diagnostics


def _unescape_c_string(text: str) -> str:
    result: list[str] = []
    i = 0
    while i < len(text):
        ch = text[i]
        if ch == "\\" and i + 1 < len(text):
            nxt = text[i + 1]
            escapes = {
                "n": "\n",
                "t": "\t",
                "r": "\r",
                "\\": "\\",
                '"': '"',
                "'": "'",
                "0": "",
            }
            if nxt in escapes:
                result.append(escapes[nxt])
                i += 2
                continue
        result.append(ch)
        i += 1
    return "".join(result)


def _split_args(arg_str: str) -> list[str]:
    args: list[str] = []
    cur: list[str] = []
    depth = 0
    in_quote: str | None = None
    i = 0
    while i < len(arg_str):
        ch = arg_str[i]
        if in_quote:
            cur.append(ch)
            if ch == "\\" and i + 1 < len(arg_str):
                cur.append(arg_str[i + 1])
                i += 2
                continue
            if ch == in_quote:
                in_quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_quote = ch
            cur.append(ch)
        elif ch in "([{":
            depth += 1
            cur.append(ch)
        elif ch in ")]}":
            depth = max(0, depth - 1)
            cur.append(ch)
        elif ch == "," and depth == 0:
            args.append("".join(cur).strip())
            cur.clear()
        else:
            cur.append(ch)
        i += 1
    tail = "".join(cur).strip()
    if tail:
        args.append(tail)
    return args


def _eval_expr(expr: str, env: dict[str, object]) -> object:
    expr = expr.strip()
    if not expr:
        return ""
    if len(expr) >= 2 and expr[0] == '"' and expr[-1] == '"':
        return _unescape_c_string(expr[1:-1])
    if len(expr) >= 2 and expr[0] == "'" and expr[-1] == "'":
        return _unescape_c_string(expr[1:-1])
    if expr in env:
        return env[expr]
    if expr == "true":
        return 1
    if expr == "false":
        return 0
    # Remover sufijos numericos C (100UL, 3.14f) fuera de comillas
    cleaned = re.sub(r"\b(\d+(?:\.\d+)?)[fFuUlL]+\b", r"\1", expr)
    try:
        tree = ast.parse(cleaned, mode="eval")
    except SyntaxError:
        return expr

    def _visit(node: ast.AST) -> object:
        if isinstance(node, ast.Expression):
            return _visit(node.body)
        if isinstance(node, ast.Constant):
            return node.value
        if isinstance(node, ast.Name):
            if node.id in env:
                return env[node.id]
            raise ValueError(node.id)
        if isinstance(node, ast.UnaryOp) and type(node.op) in _UNARY_OPS:
            val = _visit(node.operand)
            if isinstance(val, (int, float)):
                return _UNARY_OPS[type(node.op)](val)
        if isinstance(node, ast.BinOp) and type(node.op) in _BINARY_OPS:
            left = _visit(node.left)
            right = _visit(node.right)
            if isinstance(left, (int, float)) and isinstance(right, (int, float)):
                if (
                    isinstance(node.op, ast.Div)
                    and isinstance(left, int)
                    and isinstance(right, int)
                ):
                    return left // right if right != 0 else 0
                return _BINARY_OPS[type(node.op)](left, right)
        raise ValueError(expr)

    try:
        return _visit(tree)
    except Exception:
        return expr


def _format_c_string(fmt: str, args: list[object]) -> str:
    idx = 0

    def _repl(match: re.Match) -> str:
        nonlocal idx
        spec = match.group(1)
        if spec == "%":
            return "%"
        if idx >= len(args):
            return match.group(0)
        val = args[idx]
        idx += 1
        if spec in ("d", "i", "u", "ld", "lu", "zu"):
            try:
                return str(int(float(val)))
            except Exception:
                return str(val)
        if spec.endswith("f"):
            prec = 2 if "." not in spec else int(spec[1 : spec.index("f")])
            try:
                return f"{float(val):.{prec}f}"
            except Exception:
                return str(val)
        if spec == "x":
            try:
                return format(int(float(val)), "x")
            except Exception:
                return str(val)
        if spec == "X":
            try:
                return format(int(float(val)), "X")
            except Exception:
                return str(val)
        if spec == "c":
            if isinstance(val, int):
                return chr(val)
            return str(val)[:1]
        return str(val)

    return _FORMAT_SPEC_RE.sub(_repl, fmt)


def _find_matching_brace(text: str, open_idx: int) -> int:
    depth = 0
    in_quote: str | None = None
    i = open_idx
    while i < len(text):
        ch = text[i]
        if in_quote:
            if ch == "\\" and i + 1 < len(text):
                i += 2
                continue
            if ch == in_quote:
                in_quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_quote = ch
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i
        elif ch == "/" and i + 1 < len(text):
            if text[i + 1] == "/":
                nl = text.find("\n", i)
                i = len(text) if nl == -1 else nl + 1
                continue
            if text[i + 1] == "*":
                end_c = text.find("*/", i + 2)
                i = len(text) if end_c == -1 else end_c + 2
                continue
        i += 1
    return -1


def _extract_function_body(code: str, fn_name: str) -> str | None:
    pattern = re.compile(rf"\b{re.escape(fn_name)}\s*\([^)]*\)\s*\{{", re.MULTILINE)
    m = pattern.search(code)
    if not m:
        return None
    brace_idx = code.find("{", m.start())
    end_idx = _find_matching_brace(code, brace_idx)
    if brace_idx == -1 or end_idx == -1:
        return None
    return code[brace_idx + 1 : end_idx]


def _extract_statements(block: str) -> list[tuple[str, str | None]]:
    """Extrae pares (header, subblock_si_bloque) al nivel superior de un bloque."""
    items: list[tuple[str, str | None]] = []
    cur: list[str] = []
    in_quote: str | None = None
    paren_depth = 0
    i = 0
    n = len(block)

    while i < n:
        ch = block[i]
        if in_quote:
            cur.append(ch)
            if ch == "\\" and i + 1 < n:
                cur.append(block[i + 1])
                i += 2
                continue
            if ch == in_quote:
                in_quote = None
            i += 1
            continue
        if ch == "/" and i + 1 < n:
            if block[i + 1] == "/":
                nl = block.find("\n", i)
                i = n if nl == -1 else nl + 1
                continue
            if block[i + 1] == "*":
                end_c = block.find("*/", i + 2)
                i = n if end_c == -1 else end_c + 2
                continue
        if ch in ('"', "'"):
            in_quote = ch
            cur.append(ch)
            i += 1
            continue
        if ch == "(":
            paren_depth += 1
            cur.append(ch)
            i += 1
            continue
        if ch == ")":
            paren_depth = max(0, paren_depth - 1)
            cur.append(ch)
            i += 1
            continue
        if ch == ";" and paren_depth == 0:
            stmt = "".join(cur).strip()
            if stmt:
                items.append((stmt, None))
            cur.clear()
            i += 1
            continue
        if ch == "{" and paren_depth == 0:
            header = "".join(cur).strip()
            end_idx = _find_matching_brace(block, i)
            if end_idx == -1:
                break
            sub = block[i + 1 : end_idx]
            items.append((header, sub))
            cur.clear()
            i = end_idx + 1
            continue
        cur.append(ch)
        i += 1

    return items


def _emit_text(buf: list[str], text: str) -> None:
    if not text:
        return
    buf.append(text)


def _execute_block(block: str, env: dict[str, object], buf: list[str]) -> None:
    for header, sub in _extract_statements(block):
        if len("".join(buf).splitlines()) >= _MAX_OUTPUT_LINES:
            return
        if sub is not None:
            m_for = _FOR_RE.match(header)
            if m_for:
                var_name, start_s, _, op, end_s, step_s = m_for.groups()
                start_raw = _eval_expr(start_s, env)
                end_raw = _eval_expr(end_s, env)
                start_v = int(start_raw) if isinstance(start_raw, (int, float)) else 0
                end_v = int(end_raw) if isinstance(end_raw, (int, float)) else 0
                step = 1
                if "--" in step_s:
                    step = -1
                elif "+=" in step_s:
                    try:
                        step = int(step_s.split("+=")[-1].strip())
                    except ValueError:
                        step = 1
                elif "-=" in step_s:
                    try:
                        step = -int(step_s.split("-=")[-1].strip())
                    except ValueError:
                        step = -1

                val = start_v
                count = 0
                while count < _MAX_LOOP_ITERS:
                    cond = (
                        (val < end_v)
                        if op == "<"
                        else (
                            (val <= end_v)
                            if op == "<="
                            else (val > end_v) if op == ">" else (val >= end_v)
                        )
                    )
                    if not cond:
                        break
                    env[var_name] = val
                    _execute_block(sub, env, buf)
                    val += step
                    count += 1
                continue

            # while(1), while(true), for(;;) u otro bloque se ejecuta 1 pasada
            _execute_block(sub, env, buf)
            continue

        stmt = header.strip()
        if not stmt:
            continue

        m_decl = _DECL_RE.match(stmt)
        if m_decl:
            env[m_decl.group(1)] = _eval_expr(m_decl.group(2), env)
            continue

        m_call = re.match(
            r"^(printf|puts|ESP_LOG[IWEDV]|Serial\.(?:println|print|printf))\s*\((.*)\)$",
            stmt,
            re.DOTALL,
        )
        if m_call:
            fn = m_call.group(1)
            raw_args = _split_args(m_call.group(2))
            vals = [_eval_expr(a, env) for a in raw_args]
            if fn == "printf" and vals:
                _emit_text(buf, _format_c_string(str(vals[0]), vals[1:]))
            elif fn == "puts" and vals:
                _emit_text(buf, f"{vals[0]}\n")
            elif fn.startswith("ESP_LOG") and len(vals) >= 2:
                lvl = _LOG_LEVEL_PREFIX.get(fn, "I")
                tag = str(vals[0])
                msg = _format_c_string(str(vals[1]), vals[2:])
                _emit_text(buf, f"{lvl} ({tag}): {msg}\n")
            elif fn == "Serial.println":
                text = str(vals[0]) if vals else ""
                _emit_text(buf, f"{text}\n")
            elif fn == "Serial.print" and vals:
                _emit_text(buf, str(vals[0]))
            elif fn == "Serial.printf" and vals:
                _emit_text(buf, _format_c_string(str(vals[0]), vals[1:]))
            continue

        m_assign = _ASSIGN_RE.match(stmt)
        if m_assign and "(" not in m_assign.group(1):
            env[m_assign.group(1)] = _eval_expr(m_assign.group(2), env)


def validate_and_evaluate_c(files: list[dict]) -> dict:
    """Valida sintaxis basica C/C++ y evalua la salida de printf/ESP_LOG/Serial."""
    diagnostics: list[dict] = []
    combined_sources: list[str] = []
    has_entry_point = False

    for file_item in files:
        name = str(file_item.get("name") or "main.c")
        content = str(file_item.get("content") or "")
        combined_sources.append(content)
        masked, unclosed_comment = _strip_comments_and_strings(content)
        if unclosed_comment:
            diagnostics.append(
                {
                    "file": name,
                    "line": max(len(content.splitlines()), 1),
                    "column": 1,
                    "severity": "error",
                    "message": "Comentario /* sin cerrar.",
                }
            )
        if name.endswith((".c", ".cpp", ".cc", ".ino", ".h", ".hpp")):
            diagnostics.extend(_check_balance(masked, name))
            diagnostics.extend(_check_missing_semicolons(masked, name))
        if re.search(r"\b(app_main|setup)\s*\(", masked):
            has_entry_point = True

    if not has_entry_point:
        diagnostics.append(
            {
                "file": str((files[0] if files else {}).get("name") or "main.c"),
                "line": 1,
                "column": 1,
                "severity": "error",
                "message": "Falta punto de entrada app_main() o setup().",
            }
        )

    if any(d["severity"] == "error" for d in diagnostics):
        return {"diagnostics": diagnostics, "program_output": []}

    full_code = "\n".join(combined_sources)
    env: dict[str, object] = {}
    for m_def in re.finditer(r"^\s*#define\s+([A-Za-z_]\w*)\s+(.+)$", full_code, re.M):
        env[m_def.group(1)] = _eval_expr(m_def.group(2), env)

    for m_global in re.finditer(
        r"^(?:const\s+|static\s+)*(?:int|float|double|bool|char\s*\*|char|String|uint\d+_t)\s+"
        r"([A-Za-z_]\w*)(?:\s*\[\s*\])?\s*=\s*([^;\n]+);",
        full_code,
        re.M,
    ):
        env[m_global.group(1)] = _eval_expr(m_global.group(2), env)

    buf: list[str] = []
    app_main_body = _extract_function_body(full_code, "app_main")
    if app_main_body is not None:
        _execute_block(app_main_body, env, buf)
    else:
        setup_body = _extract_function_body(full_code, "setup")
        loop_body = _extract_function_body(full_code, "loop")
        if setup_body is not None:
            _execute_block(setup_body, env, buf)
        if loop_body is not None:
            _execute_block(loop_body, env, buf)

    raw_output = "".join(buf)
    lines = [ln for ln in raw_output.splitlines() if ln != ""]
    return {
        "diagnostics": diagnostics,
        "program_output": lines[:_MAX_OUTPUT_LINES],
    }
