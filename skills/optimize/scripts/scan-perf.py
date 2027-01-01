#!/usr/bin/env python3
"""Deterministic static performance and Lua 5.1 hygiene scanner for WoW Forever addons.

Usage:
  scan-perf.py [--format text|json] [--no-luac] [--fail-on-error] [TARGET_DIR]

Discovers shipped .lua files via .toc manifests (root *.toc or addons/*/*.toc),
skips Libs/, tests/, node_modules/, and .git/, and checks deterministic Lua 5.1
and WoW Forever performance rules.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Set, Tuple

SKIP_DIRS = {".git", "node_modules", "tests", "test", "libs", "embeds"}
DEFAULT_LOCALE_FILES = {
    "enus.lua",
    "engb.lua",
    "base.lua",
    "core.lua",
    "init.lua",
    "locale.lua",
    "locales.lua",
}
BUILTIN_ALLOWED_GLOBAL_PREFIXES = ("SLASH_", "BINDING_HEADER_", "BINDING_NAME_")
BUILTIN_ALLOWED_GLOBALS = {"SlashCmdList", "_"}

HEAVY_FRAME_TYPES = {
    "scrollframe",
    "button",
    "checkbutton",
    "slider",
    "editbox",
    "statusbar",
    "gametooltip",
    "playermodel",
    "dressupmodel",
    "modelscene",
}

POOL_NAME_RE = re.compile(
    r"(pool|release|recycle|acquire|hideunused|clearpool|resetpool|layout|rows?|pins?|marks?|buttons?|slots?)",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class Finding:
    file: str
    line: int
    rule_id: str
    severity: str
    message: str
    snippet: str = ""


def strip_lua_comments_and_strings(source: str) -> Tuple[List[str], List[str]]:
    """Return (code_lines, nostr_lines) with identical line counts to source.

    - code_lines: Lua comments (-- and --[=[...]=]) replaced with spaces;
      strings preserved so string-argument patterns (e.g. event names) match.
    - nostr_lines: Both comments and string literals replaced with spaces
      (keeping newlines), so block/loop keyword tracking never matches inside strings.
    """
    code_chars: List[str] = []
    nostr_chars: List[str] = []
    n = len(source)
    i = 0

    def match_long_bracket(pos: int) -> Optional[int]:
        if pos >= n or source[pos] != "[":
            return None
        j = pos + 1
        while j < n and source[j] == "=":
            j += 1
        if j < n and source[j] == "[":
            return j - pos - 1
        return None

    while i < n:
        ch = source[i]

        # Comment: -- or --[=[...]=]
        if ch == "-" and i + 1 < n and source[i + 1] == "-":
            eq_count = match_long_bracket(i + 2)
            if eq_count is not None:
                close_seq = "]" + ("=" * eq_count) + "]"
                end_idx = source.find(close_seq, i + 4 + eq_count)
                end_pos = n if end_idx == -1 else end_idx + len(close_seq)
                for c in source[i:end_pos]:
                    rep = "\n" if c == "\n" else " "
                    code_chars.append(rep)
                    nostr_chars.append(rep)
                i = end_pos
                continue
            end_idx = source.find("\n", i + 2)
            end_pos = n if end_idx == -1 else end_idx
            spaces = " " * (end_pos - i)
            code_chars.append(spaces)
            nostr_chars.append(spaces)
            i = end_pos
            continue

        # Long string: [=[...]=]
        if ch == "[":
            eq_count = match_long_bracket(i)
            if eq_count is not None:
                close_seq = "]" + ("=" * eq_count) + "]"
                end_idx = source.find(close_seq, i + 2 + eq_count)
                end_pos = n if end_idx == -1 else end_idx + len(close_seq)
                segment = source[i:end_pos]
                code_chars.append(segment)
                for c in segment:
                    nostr_chars.append("\n" if c == "\n" else " ")
                i = end_pos
                continue

        # Short string: '...' or "..."
        if ch in ("'", '"'):
            quote = ch
            j = i + 1
            while j < n:
                cj = source[j]
                if cj == "\\":
                    j += 2
                    continue
                if cj == quote:
                    j += 1
                    break
                if cj == "\n":
                    break
                j += 1
            segment = source[i:j]
            code_chars.append(segment)
            for c in segment:
                nostr_chars.append("\n" if c == "\n" else " ")
            i = j
            continue

        code_chars.append(ch)
        nostr_chars.append(ch)
        i += 1

    code_lines = "".join(code_chars).splitlines()
    nostr_lines = "".join(nostr_chars).splitlines()
    return code_lines, nostr_lines


def should_skip_relpath(rel_parts: Sequence[str]) -> bool:
    return any(part.lower() in SKIP_DIRS for part in rel_parts[:-1])


def discover_addon_files(target: Path) -> Tuple[List[Path], Set[str], List[Path]]:
    """Return (lua_files, allowed_globals, toc_files) discovered under target."""
    toc_candidates: List[Path] = []
    for p in sorted(target.glob("*.toc")):
        if p.is_file():
            toc_candidates.append(p)
    addons_dir = target / "addons"
    if addons_dir.is_dir():
        for p in sorted(addons_dir.glob("*/*.toc")):
            if p.is_file():
                toc_candidates.append(p)

    allowed_globals: Set[str] = set(BUILTIN_ALLOWED_GLOBALS)
    lua_files: List[Path] = []
    seen: Set[Path] = set()

    if toc_candidates:
        for toc in toc_candidates:
            toc_dir = toc.parent
            try:
                lines = toc.read_text(encoding="utf-8", errors="replace").splitlines()
            except OSError:
                continue
            for raw in lines:
                stripped = raw.strip()
                if not stripped:
                    continue
                if stripped.startswith("##"):
                    sv_match = re.match(
                        r"^##\s*SavedVariables(?:PerCharacter)?\s*:\s*(.+)$",
                        stripped,
                        re.IGNORECASE,
                    )
                    if sv_match:
                        for token in re.split(r"[,\s]+", sv_match.group(1).strip()):
                            if token:
                                allowed_globals.add(token)
                    continue
                if stripped.startswith("#"):
                    continue
                # Strip inline comments if present and normalize Windows separators
                entry = stripped.split("#", 1)[0].strip().replace("\\", "/")
                if not entry.lower().endswith(".lua"):
                    continue
                candidate = (toc_dir / entry).resolve()
                if not candidate.is_file():
                    continue
                try:
                    rel_parts = candidate.relative_to(target.resolve()).parts
                except ValueError:
                    rel_parts = candidate.parts
                if should_skip_relpath(rel_parts):
                    continue
                if candidate not in seen:
                    seen.add(candidate)
                    lua_files.append(candidate)
    else:
        for root, dirs, files in os.walk(target):
            dirs[:] = sorted(d for d in dirs if d.lower() not in SKIP_DIRS)
            for name in sorted(files):
                if not name.lower().endswith(".lua"):
                    continue
                candidate = (Path(root) / name).resolve()
                if candidate not in seen:
                    seen.add(candidate)
                    lua_files.append(candidate)

    return lua_files, allowed_globals, toc_candidates


def find_luac_binary() -> Optional[str]:
    for name in ("luac5.1", "luac"):
        found = shutil.which(name)
        if found:
            return found
    return None


def run_luac_checks(
    luac_bin: str,
    file_path: Path,
    rel_path: str,
    allowed_globals: Set[str],
) -> List[Finding]:
    findings: List[Finding] = []
    try:
        proc = subprocess.run(
            [luac_bin, "-l", "-p", str(file_path)],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return findings

    if proc.returncode != 0:
        err_line = (proc.stderr.strip() or proc.stdout.strip() or "luac parse error").splitlines()[0]
        findings.append(
            Finding(
                file=rel_path,
                line=1,
                rule_id="LUA-SYNTAX",
                severity="error",
                message=f"luac syntax check failed: {err_line}",
            )
        )
        return findings

    in_main = False
    for line in proc.stdout.splitlines():
        if line.startswith("main <"):
            in_main = True
            continue
        if line.startswith("function <"):
            in_main = False
            continue

        if in_main:
            slot_match = re.search(r"(\d+)\s+slots,\s+\d+\s+upvalues,\s+(\d+)\s+locals", line)
            if slot_match:
                slots = int(slot_match.group(1))
                locals_count = int(slot_match.group(2))
                if slots >= 190:
                    findings.append(
                        Finding(
                            file=rel_path,
                            line=1,
                            rule_id="LUA-LOCALS",
                            severity="error",
                            message=(
                                f"Main chunk uses {slots}/200 register slots ({locals_count} total locals); "
                                "critical risk of hitting Lua 5.1's 200-local cap."
                            ),
                        )
                    )
                elif slots >= 170:
                    findings.append(
                        Finding(
                            file=rel_path,
                            line=1,
                            rule_id="LUA-LOCALS",
                            severity="warn",
                            message=(
                                f"Main chunk uses {slots}/200 register slots ({locals_count} total locals); "
                                "approaching Lua 5.1's 200-local cap (group subsystems in do ... end blocks)."
                            ),
                        )
                    )
                in_main = False

        sg_match = re.search(r"\[(\d+)\]\s+SETGLOBAL\s+\d+\s+-\d+\s*;\s*([A-Za-z_][A-Za-z0-9_]*)", line)
        if sg_match:
            line_no = int(sg_match.group(1))
            global_name = sg_match.group(2)
            if global_name in allowed_globals or global_name.startswith(BUILTIN_ALLOWED_GLOBAL_PREFIXES):
                continue
            findings.append(
                Finding(
                    file=rel_path,
                    line=line_no,
                    rule_id="LUA-GLOBAL",
                    severity="warn",
                    message=f"Unlisted global write '{global_name}' (make local or declare in .toc SavedVariables).",
                )
            )

    return findings


def analyze_block_structure(nostr_lines: List[str]) -> Tuple[List[int], List[int], List[Tuple[int, int, str]]]:
    """Track per-line function nesting depth, for-loop nesting depth, and function spans.

    Returns:
      func_depth_at_line: 0-indexed list of function nesting depth at start of each line.
      for_depth_at_line: 0-indexed list of for-loop nesting depth at each line.
      func_spans: list of (start_line_1based, end_line_1based, func_name_or_empty).
    """
    token_re = re.compile(r"\b(function|for|while|if|repeat|do|then|until|end)\b")
    func_name_re = re.compile(r"\bfunction\s+([A-Za-z0-9_.:]+)?\s*\(")

    stack: List[Tuple[str, int, str]] = []  # (kind, start_line_1based, name)
    func_depth_at_line: List[int] = []
    for_depth_at_line: List[int] = []
    func_spans: List[Tuple[int, int, str]] = []

    pending_for = False
    pending_while = False
    pending_if = False

    for idx, line in enumerate(nostr_lines):
        line_no = idx + 1
        cur_func_depth = sum(1 for k, _, _ in stack if k == "function")
        cur_for_depth = sum(1 for k, _, _ in stack if k == "for")
        func_depth_at_line.append(cur_func_depth)
        for_depth_at_line.append(cur_for_depth)

        # Grab function name if declared on this line
        fn_names = [m.group(1) or "" for m in func_name_re.finditer(line)]
        fn_name_idx = 0

        for m in token_re.finditer(line):
            tok = m.group(1)
            if tok == "function":
                name = fn_names[fn_name_idx] if fn_name_idx < len(fn_names) else ""
                fn_name_idx += 1
                stack.append(("function", line_no, name))
            elif tok == "for":
                pending_for = True
            elif tok == "while":
                pending_while = True
            elif tok == "if":
                pending_if = True
            elif tok == "repeat":
                stack.append(("repeat", line_no, ""))
            elif tok == "do":
                if pending_for:
                    stack.append(("for", line_no, ""))
                    pending_for = False
                elif pending_while:
                    stack.append(("while", line_no, ""))
                    pending_while = False
                else:
                    stack.append(("do", line_no, ""))
            elif tok == "then":
                if pending_if:
                    stack.append(("if", line_no, ""))
                    pending_if = False
            elif tok == "until":
                for pos in range(len(stack) - 1, -1, -1):
                    if stack[pos][0] == "repeat":
                        stack.pop(pos)
                        break
            elif tok == "end":
                if stack:
                    kind, start_line, name = stack.pop()
                    if kind == "function":
                        func_spans.append((start_line, line_no, name))

        # Update for-depth if single-line `for ... do select(i, ...) end`
        if for_depth_at_line[idx] == 0 and any(k == "for" for k, _, _ in stack):
            for_depth_at_line[idx] = sum(1 for k, _, _ in stack if k == "for")
        elif re.search(r"\bfor\b.*\bdo\b", line):
            for_depth_at_line[idx] = max(for_depth_at_line[idx], 1)

    return func_depth_at_line, for_depth_at_line, func_spans


def scan_lua_file(
    file_path: Path,
    rel_path: str,
    luac_bin: Optional[str],
    allowed_globals: Set[str],
) -> List[Finding]:
    findings: List[Finding] = []
    try:
        raw_source = file_path.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        findings.append(
            Finding(
                file=rel_path,
                line=1,
                rule_id="IO-ERROR",
                severity="error",
                message=f"Could not read file: {exc}",
            )
        )
        return findings

    raw_lines = raw_source.splitlines()
    code_lines, nostr_lines = strip_lua_comments_and_strings(raw_source)
    full_code = "\n".join(code_lines)

    # 1 & 2. Bytecode checks (LUA-LOCALS, LUA-GLOBAL)
    if luac_bin:
        findings.extend(run_luac_checks(luac_bin, file_path, rel_path, allowed_globals))

    # Block structure for ALLOC-SELECT-LOOP, EAGER-FRAME, HIDE-ANCHORS
    func_depth, for_depth, func_spans = analyze_block_structure(nostr_lines)

    # Precompute file-level facts
    has_unregister = bool(re.search(r"\bUnregister(?:All)?Events?\s*\(", full_code))
    has_onupdate_clear = bool(
        re.search(r"""SetScript\s*\(\s*["']OnUpdate["']\s*,\s*nil\s*\)""", full_code)
    )
    has_timer_cancel = bool(re.search(r":Cancel\s*\(", full_code))
    has_item_instant = bool(re.search(r"\bGetItemInfoInstant\s*\(", full_code))

    # 10. LOCALE-GUARD: non-default Locales/*.lua without early locale check
    lower_rel = rel_path.lower()
    if re.search(r"(?:^|/)locales?/[^/]+\.lua$", lower_rel):
        if Path(lower_rel).name not in DEFAULT_LOCALE_FILES:
            head_lines = [ln for ln in code_lines if ln.strip()][:30]
            head_text = "\n".join(head_lines)
            if not re.search(r"\b(GetLocale|shouldLoad)\s*\(", head_text):
                findings.append(
                    Finding(
                        file=rel_path,
                        line=1,
                        rule_id="LOCALE-GUARD",
                        severity="warn",
                        message=(
                            "Non-default locale file lacks an early GetLocale()/shouldLoad() guard; "
                            "inactive locale strings remain allocated in memory."
                        ),
                    )
                )

    tooltip_flagged = False

    throwaway_patterns = (
        (re.compile(r"\bipairs\s*\(\s*\{"), "ipairs({ ... }) allocates a throwaway table on every call"),
        (re.compile(r"\bpairs\s*\(\s*\{"), "pairs({ ... }) allocates a throwaway table on every call"),
        (re.compile(r"\{\s*unpack\s*\("), "{ unpack(...) } allocates a throwaway table copy"),
        (re.compile(r"\bpcall\s*\(\s*function\s*\("), "pcall(function() ...) allocates a closure on every call"),
        (re.compile(r"\bxpcall\s*\(\s*function\s*\("), "xpcall(function() ...) allocates a closure on every call"),
    )

    unit_event_re = re.compile(r"""RegisterEvent\s*\(\s*["'](UNIT_[A-Z0-9_]+)["']\s*\)""")
    oneshot_event_re = re.compile(r"""RegisterEvent\s*\(\s*["'](ADDON_LOADED|PLAYER_LOGIN)["']\s*\)""")
    onupdate_set_re = re.compile(
        r"""(?:([A-Za-z_][A-Za-z0-9_.]*)\s*:\s*)?SetScript\s*\(\s*["']OnUpdate["']\s*,\s*([^)\s][^)]*)\)"""
    )
    ticker_re = re.compile(r"\bC_Timer\.NewTicker\s*\(")
    select_re = re.compile(r"""\bselect\s*\(\s*[^"'\s#][^,]*,""")
    item_tooltip_re = re.compile(r"\b(?:C_Item\.)?GetItemInfo\s*\(|\bC_TooltipInfo\.\w+\s*\(")
    format_text_re = re.compile(r":SetText\s*\(\s*(?:string\.)?format\s*\(")
    create_frame_re = re.compile(r"""\bCreateFrame\s*\(\s*["']([A-Za-z0-9_]+)["'](.*)""")

    for idx, line in enumerate(code_lines):
        line_no = idx + 1
        snippet = raw_lines[idx].strip()[:120] if idx < len(raw_lines) else ""

        # 3. EVENT-UNIT
        m_unit = unit_event_re.search(line)
        if m_unit:
            ev = m_unit.group(1)
            findings.append(
                Finding(
                    file=rel_path,
                    line=line_no,
                    rule_id="EVENT-UNIT",
                    severity="warn",
                    message=f'RegisterEvent("{ev}") fires for all units; prefer RegisterUnitEvent("{ev}", "player", ...).',
                    snippet=snippet,
                )
            )

        # 4. EVENT-ONESHOT
        m_one = oneshot_event_re.search(line)
        if m_one and not has_unregister:
            ev = m_one.group(1)
            findings.append(
                Finding(
                    file=rel_path,
                    line=line_no,
                    rule_id="EVENT-ONESHOT",
                    severity="warn",
                    message=f'RegisterEvent("{ev}") has no matching UnregisterEvent in this file.',
                    snippet=snippet,
                )
            )

        # 5. ONUPDATE-ALWAYS
        m_ou = onupdate_set_re.search(line)
        if m_ou:
            recv = m_ou.group(1) or ""
            handler_arg = m_ou.group(2).strip()
            if handler_arg != "nil" and not has_onupdate_clear:
                recv_hidden = False
                if recv:
                    recv_hidden = bool(
                        re.search(rf"\b{re.escape(recv)}\s*:\s*Hide\s*\(", full_code)
                    ) or bool(re.search(r"\bself\s*:\s*Hide\s*\(", full_code))
                else:
                    recv_hidden = bool(re.search(r":Hide\s*\(", full_code))
                if not recv_hidden:
                    findings.append(
                        Finding(
                            file=rel_path,
                            line=line_no,
                            rule_id="ONUPDATE-ALWAYS",
                            severity="warn",
                            message=(
                                'SetScript("OnUpdate", ...) has no matching SetScript("OnUpdate", nil) '
                                "or receiver :Hide() in this file; prefer event-driven updates or AnimationGroup."
                            ),
                            snippet=snippet,
                        )
                    )

        # 6. TIMER-UNGUARDED
        m_tick = ticker_re.search(line)
        if m_tick:
            prefix = line[: m_tick.start()].strip()
            discarded = (not prefix) or (
                "=" not in prefix and not prefix.endswith("return") and "(" not in prefix
            )
            if discarded or not has_timer_cancel:
                reason = (
                    "return handle is discarded (cannot be cancelled)"
                    if discarded
                    else "file has no :Cancel() call to stop the ticker"
                )
                findings.append(
                    Finding(
                        file=rel_path,
                        line=line_no,
                        rule_id="TIMER-UNGUARDED",
                        severity="warn",
                        message=f"C_Timer.NewTicker {reason}.",
                        snippet=snippet,
                    )
                )

        # 7. ALLOC-THROWAWAY
        for pat, desc in throwaway_patterns:
            if pat.search(line):
                findings.append(
                    Finding(
                        file=rel_path,
                        line=line_no,
                        rule_id="ALLOC-THROWAWAY",
                        severity="warn",
                        message=f"{desc}; hoist constant tables/helpers to module scope.",
                        snippet=snippet,
                    )
                )

        # 8. ALLOC-SELECT-LOOP
        if for_depth[idx] > 0 and select_re.search(line):
            findings.append(
                Finding(
                    file=rel_path,
                    line=line_no,
                    rule_id="ALLOC-SELECT-LOOP",
                    severity="warn",
                    message="select(i, ...) inside a for loop is O(n^2) in Lua 5.1; unpack or reuse a table.",
                    snippet=snippet,
                )
            )

        # 11. TOOLTIP-FASTREJECT
        if not tooltip_flagged and not has_item_instant and item_tooltip_re.search(line):
            tooltip_flagged = True
            findings.append(
                Finding(
                    file=rel_path,
                    line=line_no,
                    rule_id="TOOLTIP-FASTREJECT",
                    severity="warn",
                    message=(
                        "Calls GetItemInfo/C_TooltipInfo without GetItemInfoInstant in this file; "
                        "fast-reject irrelevant items before loading full item/tooltip data."
                    ),
                    snippet=snippet,
                )
            )

        # 12. STRING-FORMAT-TEXT
        if format_text_re.search(line):
            findings.append(
                Finding(
                    file=rel_path,
                    line=line_no,
                    rule_id="STRING-FORMAT-TEXT",
                    severity="warn",
                    message="Use :SetFormattedText(fmt, ...) instead of :SetText(string.format(fmt, ...)).",
                    snippet=snippet,
                )
            )

        # 13. EAGER-FRAME (top-level heavy/templated CreateFrame outside functions)
        if func_depth[idx] == 0:
            m_cf = create_frame_re.search(line)
            if m_cf:
                frame_type = m_cf.group(1).lower()
                rest_args = m_cf.group(2)
                comma_count = rest_args.count(",")
                if frame_type in HEAVY_FRAME_TYPES or comma_count >= 3:
                    findings.append(
                        Finding(
                            file=rel_path,
                            line=line_no,
                            rule_id="EAGER-FRAME",
                            severity="warn",
                            message=(
                                f'Top-level CreateFrame("{m_cf.group(1)}", ...) builds UI eagerly at login; '
                                "defer frame construction until first shown/enabled."
                            ),
                            snippet=snippet,
                        )
                    )

    # 9. HIDE-ANCHORS: :Hide() without :ClearAllPoints() in pooled/layout functions
    hide_re = re.compile(r":Hide\s*\(")
    clear_pts_re = re.compile(r":ClearAllPoints\s*\(")
    set_pt_re = re.compile(r":SetPoint\s*\(")

    for start_line, end_line, fn_name in func_spans:
        body_lines = code_lines[start_line - 1 : end_line]
        body_text = "\n".join(body_lines)
        if not hide_re.search(body_text):
            continue
        if clear_pts_re.search(body_text):
            continue
        is_pool_or_layout = bool(POOL_NAME_RE.search(fn_name)) or bool(set_pt_re.search(body_text))
        if not is_pool_or_layout:
            continue
        # Report the first :Hide() line inside this pooled/layout helper
        for offset, ln in enumerate(body_lines):
            if hide_re.search(ln):
                line_no = start_line + offset
                snippet = raw_lines[line_no - 1].strip()[:120] if line_no - 1 < len(raw_lines) else ""
                findings.append(
                    Finding(
                        file=rel_path,
                        line=line_no,
                        rule_id="HIDE-ANCHORS",
                        severity="info",
                        message=(
                            ":Hide() inside a pooled/layout helper without :ClearAllPoints(); "
                            "dangling anchors keep hidden widgets in layout dependency graphs."
                        ),
                        snippet=snippet,
                    )
                )
                break

    return findings


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Deterministic static performance scanner for WoW Forever Lua 5.1 addons."
    )
    parser.add_argument(
        "target",
        nargs="?",
        default=".",
        help="Addon repository directory to scan (default: current directory).",
    )
    parser.add_argument(
        "--format",
        choices=("text", "json"),
        default="text",
        help="Output format (default: text).",
    )
    parser.add_argument(
        "--no-luac",
        action="store_true",
        help="Skip luac bytecode checks (LUA-LOCALS, LUA-GLOBAL).",
    )
    parser.add_argument(
        "--fail-on-error",
        action="store_true",
        help="Exit with code 1 if any finding has severity 'error'.",
    )
    args = parser.parse_args(argv)

    target = Path(args.target)
    if not target.is_dir():
        print(f"Error: target is not a directory: {args.target}", file=sys.stderr)
        return 2

    target_resolved = target.resolve()
    lua_files, allowed_globals, toc_files = discover_addon_files(target_resolved)

    luac_bin: Optional[str] = None
    if args.no_luac:
        luac_status = "SKIP (--no-luac)"
    else:
        luac_bin = find_luac_binary()
        luac_status = f"OK ({Path(luac_bin).name})" if luac_bin else "SKIP (luac not found)"

    all_findings: List[Finding] = []
    for lua_file in lua_files:
        try:
            rel_path = lua_file.relative_to(target_resolved).as_posix()
        except ValueError:
            rel_path = lua_file.name
        all_findings.extend(scan_lua_file(lua_file, rel_path, luac_bin, allowed_globals))

    # Deterministic ordering: (file, line, rule_id, message)
    all_findings.sort(key=lambda f: (f.file, f.line, f.rule_id, f.message))

    counts: Dict[str, int] = {}
    for f in all_findings:
        counts[f.rule_id] = counts.get(f.rule_id, 0) + 1
    sorted_counts = dict(sorted(counts.items()))

    if args.format == "json":
        payload = {
            "files_scanned": len(lua_files),
            "toc_files": [p.relative_to(target_resolved).as_posix() for p in toc_files],
            "luac_status": luac_status,
            "total_findings": len(all_findings),
            "counts": sorted_counts,
            "findings": [asdict(f) for f in all_findings],
        }
        print(json.dumps(payload, indent=2))
    else:
        print(
            f"Scanned {len(lua_files)} Lua file(s) "
            f"(toc={len(toc_files)}, luac={luac_status}, findings={len(all_findings)})"
        )
        if sorted_counts:
            summary_parts = [f"{rid}={cnt}" for rid, cnt in sorted_counts.items()]
            print("Summary: " + ", ".join(summary_parts))
            for f in all_findings:
                print(f"  {f.file}:{f.line} [{f.severity}] {f.rule_id}: {f.message}")
        else:
            print("Summary: 0 findings")

    if args.fail_on_error and any(f.severity == "error" for f in all_findings):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
