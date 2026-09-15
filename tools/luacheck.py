"""luacheck — structural syntax check for the game's Luau scripts (no downloads).

`rojo build` only packages files; it never parses Lua, so a missing `end` or a
stray character sails through until Studio. This tokenizes Luau and checks:

  * block structure: function / if / do ... end, repeat ... until
    (Luau if-EXPRESSIONS — `local x = if a then b else c` — take no `end`)
  * (), {}, [] balance
  * strings, long strings and comments are terminated
  * no stray backslash or unknown character outside strings

It is not a full parser (type errors, typos in names etc. still need Studio or
luau-analyze), but it catches the edit mistakes that break a whole script.

Run:  python tools/luacheck.py [files...]      (defaults to src/**/*.lua)
      python tools/luacheck.py --selftest
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# tokens after which an `if` must be an if-expression (a value is expected)
EXPR_POSITION = {
    "=", "(", ",", "{", "[", "return", "and", "or", "not", "..", "+", "-", "*", "/", "//", "%", "^",
    "==", "~=", "<", ">", "<=", ">=", "+=", "-=", "*=", "/=", "//=", "%=", "^=", "..=",
}
PUNCT = [
    "...", "//=", "..=", "==", "~=", "<=", ">=", "+=", "-=", "*=", "/=", "%=", "^=", "//", "..", "->", "::",
    "+", "-", "*", "/", "%", "^", "#", "<", ">", "=", "(", ")", "{", "}", "[", "]", ";", ":", ",", ".", "?", "&", "|",
]
NAME = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
NUMBER = re.compile(r"0[xX][0-9a-fA-F_]+|0[bB][01_]+|(?:\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(?:[eE][+-]?\d+)?")


class LuaSyntaxError(Exception):
    def __init__(self, line: int, msg: str):
        super().__init__(f"line {line}: {msg}")
        self.line = line


def tokenize(src: str):
    """Yield (kind, value, line). kind in name|number|string|punct."""
    i, line, n = 0, 1, len(src)
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c in " \t\r\f\v":
            i += 1
            continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                end = src.find(close, i + m.end())
                if end < 0:
                    raise LuaSyntaxError(line, "unterminated long comment")
                line += src.count("\n", i, end)
                i = end + len(close)
            else:
                end = src.find("\n", i)
                i = n if end < 0 else end
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            close = "]" + m.group(1) + "]"
            end = src.find(close, i + m.end())
            if end < 0:
                raise LuaSyntaxError(line, "unterminated long string")
            start_line = line
            line += src.count("\n", i, end)
            i = end + len(close)
            yield ("string", "[[...]]", start_line)
            continue
        if c in "\"'`":
            j, start_line = i + 1, line
            while True:
                if j >= n or src[j] == "\n" and c != "`":
                    raise LuaSyntaxError(start_line, f"unterminated string starting with {c}")
                if src[j] == "\\":
                    j += 2
                    continue
                if src[j] == "\n":
                    line += 1
                if src[j] == c:
                    break
                j += 1
            i = j + 1
            yield ("string", c, start_line)
            continue
        m = NAME.match(src, i)
        if m:
            yield ("name", m.group(), line)
            i = m.end()
            continue
        m = NUMBER.match(src, i)
        if m and m.group():
            yield ("number", m.group(), line)
            i = m.end()
            continue
        for p in PUNCT:
            if src.startswith(p, i):
                yield ("punct", p, line)
                i += len(p)
                break
        else:
            raise LuaSyntaxError(line, f"unexpected character {c!r} outside a string")


def check(src: str) -> None:
    stack: list[tuple[str, int]] = []  # (opener, line)
    brackets: list[tuple[str, int]] = []
    pairs = {")": "(", "}": "{", "]": "["}
    prev = None  # previous significant token value
    expr_if_depth: list[int] = []  # bracket depth where an if-expression is pending its `else`
    toks = list(tokenize(src))
    for kind, val, line in toks:
        if kind == "punct" and val in "({[":
            brackets.append((val, line))
        elif kind == "punct" and val in ")}]":
            if not brackets or brackets[-1][0] != pairs[val]:
                raise LuaSyntaxError(line, f"unbalanced {val!r}")
            brackets.pop()
        elif kind == "name":
            if val == "function":
                stack.append(("function", line))
            elif val == "if":
                # An if-EXPRESSION only appears where a value is expected; anything
                # else (a type annotation `string?`, a name, `)`, `;` ...) ends the
                # previous statement, so this `if` starts a new statement.
                in_expr_if = bool(expr_if_depth) and expr_if_depth[-1] == len(brackets)
                if prev in EXPR_POSITION or (prev in {"then", "else"} and in_expr_if):
                    expr_if_depth.append(len(brackets))
                else:
                    stack.append(("if", line))
            elif val == "else" and expr_if_depth and expr_if_depth[-1] == len(brackets):
                # the else-branch of an if-expression; it ends with its expression
                expr_if_depth.pop()
            elif val in ("do",):
                stack.append(("do", line))
            elif val == "repeat":
                stack.append(("repeat", line))
            elif val == "end":
                if not stack or stack[-1][0] == "repeat":
                    raise LuaSyntaxError(line, "`end` without an open block")
                stack.pop()
            elif val == "until":
                if not stack or stack[-1][0] != "repeat":
                    raise LuaSyntaxError(line, "`until` without `repeat`")
                stack.pop()
        prev = val
    if brackets:
        b, line = brackets[-1]
        raise LuaSyntaxError(line, f"unclosed {b!r}")
    if stack:
        opener, line = stack[-1]
        raise LuaSyntaxError(line, f"`{opener}` opened here is never closed")


SELFTEST = {
    "ok_if_expression": ("local m = if a > 1 then x elseif a > 0 then y else z\nreturn m\n", True),
    "ok_nested": ("local function f(a)\n\tif a then\n\t\tfor i = 1, 3 do print(i) end\n\tend\n\treturn function() end\nend\n", True),
    "ok_types_and_strings": ('local t: { [string]: number } = { ["a"] = 1 }\nlocal s = "it\'s \\"q\\""\nlocal u = `x{t.a}`\n--[[ long\ncomment ]]\n', True),
    "ok_repeat": ("repeat\n\tx += 1\nuntil x > 3\n", True),
    # regressions: statements following a type annotation / semicolon / call
    "ok_if_after_type_cast": ('local j = p:GetAttribute("S") :: string?\nif j then\n\tprint(j)\nend\n', True),
    "ok_if_after_semicolon": ("local a = b;\nif a then end\n", True),
    "ok_if_after_call": ("print(1)\nif a then end\n", True),
    "ok_if_expr_in_call_args": ("f(if a then 1 else 2, 3)\nif b then end\n", True),
    "bad_missing_end": ("local function f()\n\tif x then\n\t\tprint(1)\nend\n", False),
    "bad_stray_backslash": ('local p = make(\\"GapMarker\\")\n', False),
    "bad_extra_end": ("do\nend\nend\n", False),
    "bad_paren": ("print((1)\n", False),
    "bad_unterminated_string": ('local s = "oops\nprint(s)\n', False),
}


def selftest() -> bool:
    good = True
    for name, (src, should_pass) in SELFTEST.items():
        try:
            check(src)
            passed = True
        except LuaSyntaxError:
            passed = False
        ok = passed == should_pass
        good &= ok
        print(f"{'ok  ' if ok else 'MISS'} {name}")
    return good


def main(argv: list[str]) -> int:
    if argv and argv[0] == "--selftest":
        return 0 if selftest() else 1
    files = [Path(a) for a in argv] or sorted((ROOT / "src").rglob("*.lua"))
    failures = 0
    for f in files:
        try:
            check(f.read_text(encoding="utf-8"))
        except LuaSyntaxError as e:
            failures += 1
            shown = f.relative_to(ROOT) if f.is_absolute() and f.is_relative_to(ROOT) else f
            print(f"FAIL {shown}: {e}")
    print(f"{len(files) - failures}/{len(files)} files structurally OK")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
