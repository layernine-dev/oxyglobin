#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pyyaml"]
# ///
"""Turns the matches of Espanso into snippets for Oxyglobin, once.

Reads the match files, the installed packages and the rules for apps, and writes one TOML file for each match file. Texts are never
printed, because some may be passwords: the report has only counts, triggers and what could not be taken over. All files are
written so that only the user can read them.

  import-espanso.py                     shows what would happen
  import-espanso.py --write             writes the files. One that is there already is left alone, unless --replace is given
  --private NAME                        all of this match file is private, such as `--private work.yml`. Can be repeated
  --skip NAME                           leaves a match file out. Can be repeated
"""
import argparse
import json
import os
import re
import sys
import tempfile
import tomllib
from pathlib import Path

import yaml

HOLE = re.compile(r"\{\{\s*([\w.\-]+)\s*\}\}")
KNOWN = {"trigger", "triggers", "regex", "replace", "image_path", "form", "form_fields", "vars", "word", "left_word", "right_word",
         "propagate_case", "label", "force_mode", "force_clipboard", "search_terms", "comment", "paragraph"}
# What else a match can have there. Other names may be a text in the wrong place, so they are not shown.
ESPANSO = {"html", "markdown", "passive_only", "uppercase_style", "apply_to", "force_clipboard", "depends_on", "inject_vars"}
SHELLS = {"bash": "/bin/bash", "zsh": "/bin/zsh", "sh": "/bin/sh"}


class Unsupported(Exception):
    """Something that Oxyglobin has no equivalent for. The message names the feature, and never has a value in it."""


def plain(name):
    name = re.sub(r"[^a-z0-9_]", "_", str(name).lower())
    return "v" + name if name[:1].isdigit() else name


def renamed(text, names):
    """The text with the names that the variables have now. Espanso's `$|$` is where the cursor goes."""
    return HOLE.sub(lambda m: "{{%s}}" % names.get(m[1], m[1]), text).replace("$|$", "{{cursor}}")


def shell_line(line, names):
    """Espanso pastes values into the command. Here they are variables of the environment, which cannot break out of it."""
    if "ESPANSO_" in line:
        raise Unsupported("shell command with ESPANSO_ variables")
    # `$(…)` starts over with its own quotes, also inside of double ones. So there is a quote for each level.
    out, quotes, at = [], [""], 0
    while at < len(line):
        quote = quotes[-1]
        hole = HOLE.match(line, at)
        if hole:
            name = names.get(hole[1])
            if not name:
                raise Unsupported("shell command with an unknown variable")
            out.append({"": f'"${{{name}}}"', '"': f"${{{name}}}", "'": f"'\"${{{name}}}\"'"}[quote])
            at = hole.end()
            continue
        if line[at] == "#" and not quote and (not out or out[-1] in ("$(", *" \t\n;(&|")):
            end = line.find("\n", at)
            at = len(line) if end < 0 else end  # A comment is not needed, and its quotes mean nothing.
            continue
        if quote != "'" and line.startswith("$(", at):
            quotes.append("")
            out.append("$(")
            at += 2
            continue
        char = line[at]
        if char == "\\" and quote != "'" and at + 1 < len(line):
            out.append(line[at:at + 2])
            at += 2
            continue
        if char in "'\"" and quote in ("", char):
            quotes[-1] = "" if quote else char
        elif char == "(" and not quote:
            quotes.append("")
        elif char == ")" and not quote and len(quotes) > 1:
            quotes.pop()
        out.append(char)
        at += 1
    made = "".join(out)
    if HOLE.search(line) and ("`" in made or "<<" in made):
        raise Unsupported("shell command with a variable, and with backquotes or <<")
    return made


def script_words(words, names):
    """A value may be an argument, but never a part of the program itself."""
    out, interpreter, option = [], "", ""
    for at, word in enumerate(words):
        is_program = option
        if option and not word.startswith("-"):
            option = ""
        if interpreter and re.fullmatch(r"-\w*[cep]\w*|--(eval|command|print)", word):
            option = word
        name = Path(word).name
        if re.fullmatch(r"sh|bash|zsh|dash|ksh|fish|python[\d.]*|perl|ruby|node|osascript", name):
            interpreter = name
        if HOLE.search(word) and (not at or is_program):
            if not at or interpreter not in SHELLS or "c" not in is_program:
                raise Unsupported("script with a variable in the program itself")
            out.append(shell_line(word, names))
        else:
            out.append(renamed(word, names).replace("%HOME%", "~"))
    return out


def questions(layout, fields, form, names, taken):
    """The variables for the fields of a form, and its layout with their names."""
    made = []
    for field in dict.fromkeys(re.findall(r"\[\[\s*([\w\-]+)\s*\]\]", layout)):
        how = (fields or {}).get(field) or {}
        name = plain(field) if plain(field) not in taken else plain(f"{form}_{field}")
        taken.add(name)
        names[f"{form}.{field}"] = name
        one = {"name": name, "ask": str(field)}
        if how.get("type") in ("choice", "list"):
            values = how.get("values") or []
            one["choices"] = [str(v) for v in (values.splitlines() if isinstance(values, str) else values)]
        if how.get("default") not in (None, ""):
            one["normal"] = str(how["default"])
        made.append(one)
    return made, re.sub(r"\[\[\s*([\w\-]+)\s*\]\]", lambda m: "{{%s}}" % names[f"{form}.{m[1]}"], layout)


def variables(all_vars, names, taken):
    made = []
    for var in all_vars:
        kind, how = var.get("type"), var.get("params") or {}
        name = plain(var.get("name", ""))
        if kind == "form":
            made += questions(how.get("layout", ""), how.get("fields"), var["name"], names, taken)[0]
            continue
        if name in taken:
            raise Unsupported("two variables with the same name")
        if kind == "date":
            if how.get("locale"):
                raise Unsupported("date with a locale")
            unknown = set(re.findall(r"%(.)", how.get("format", ""))) - set("YymdeHMSNaAbBFTVGj%")
            if unknown:
                raise Unsupported("date with " + ", ".join("%" + u for u in sorted(unknown) if u.isalpha()))
            one = {"date": how.get("format", "")}
            if how.get("offset"):
                one["offset"] = int(how["offset"])
        elif kind == "clipboard":
            one = {"clipboard": True}
        elif kind == "choice":
            values = how.get("values") or []
            if any(isinstance(v, dict) for v in values):
                raise Unsupported("choice with ids")
            one = {"ask": str(var["name"]), "choices": [str(v) for v in values]}
        elif kind == "shell":
            line = shell_line(how.get("cmd", ""), names)
            shell = how.get("shell")
            if shell and shell not in SHELLS:
                raise Unsupported("another shell than bash, zsh or sh")
            one = {"script": [SHELLS[shell], "-c", line]} if shell and shell != "sh" else {"shell": line}
        elif kind == "script":
            one = {"script": script_words([str(a) for a in how.get("args", [])], names)}
        else:
            raise Unsupported(f"variable of the type {kind}" if kind in ("random", "echo", "match", "global") else "variable of an unknown type")
        taken.add(name)
        names[var["name"]] = name
        made.append({"name": name, **one})
    return made


def looks_secret(text):
    """One word with letters, digits and signs, which is neither an address nor a path. Better one too many."""
    if re.search(r"\s", text) or not 8 <= len(text) <= 128 or re.search(r"://|@.+\.|^[~/.]|\{\{", text):
        return False
    return sum(bool(re.search(p, text)) for p in (r"[a-z]", r"[A-Z]", r"\d", r"[^\w]")) >= 3


def scalar(value):
    """What Espanso makes of a value that is not in quotes."""
    if isinstance(value, bool):
        return "true" if value else "false"
    if not isinstance(value, (str, int)):
        raise Unsupported("a text that is something else")
    return str(value)


def with_globals(match, all_vars):
    """The variables of all files that the match uses, and those that these use."""
    used, wanted = str(match.get("replace", "")) + json.dumps(match.get("vars", [])), set()
    while True:
        more = {n for n in all_vars if n not in wanted and re.search(r"\{\{\s*%s\b" % re.escape(n), used)}
        if not more:
            return [v for n, v in all_vars.items() if n in wanted]
        wanted |= more
        used += json.dumps([all_vars[n] for n in more])


def snippet(match, global_vars):
    unknown = set(match) - KNOWN
    if unknown:
        raise Unsupported(", ".join(sorted(k for k in map(str, unknown) if k in ESPANSO)) or "a field that Espanso does not know")
    out, names, taken = {}, {}, set()
    if "regex" in match:
        out["regex"] = re.sub(r"\(\?P<([^>]+)>", lambda m: f"(?P<{plain(m[1])}>", match["regex"])
        for group in re.findall(r"\(\?P<([^>]+)>", match["regex"]):
            names[group] = plain(group)
            taken.add(plain(group))
    else:
        triggers = [scalar(t) for t in match.get("triggers") or [match["trigger"]]]
        out |= {"trigger": triggers[0]} if len(triggers) == 1 else {"triggers": triggers}
    if match.get("label"):
        out["label"] = str(match["label"])
    left, right = (match.get("word") or match.get(k) for k in ("left_word", "right_word"))
    if left or right:
        out["word"] = "both" if left and right else "left" if left else "right"
    if match.get("propagate_case"):
        out["case"] = True
    mode = match.get("force_mode") or ("clipboard" if match.get("force_clipboard") else None)
    if mode:
        out["insert"] = {"clipboard": "paste", "keys": "keys"}[mode]
    own = {v.get("name") for v in match.get("vars") or []}
    made = variables(with_globals(match, {n: v for n, v in global_vars.items() if n not in own}) + (match.get("vars") or []), names, taken)
    if "image_path" in match:
        out["image"] = str(match["image_path"]).replace("$CONFIG", str(espanso_folder()))
    elif "form" in match:
        asked, layout = questions(match["form"], match.get("form_fields"), "form", names, taken)
        made += asked
        out["text"] = renamed(layout, names)
    elif "replace" in match:
        out["text"] = renamed(scalar(match["replace"]), names)
    else:
        raise Unsupported("no text")
    if any(name not in names for name in HOLE.findall(scalar(match.get("replace", "")))):
        raise Unsupported("a variable that is not defined")
    if made:
        out["vars"] = made
    return out


def toml_text(text):
    if "\n" not in text:
        return json.dumps(text, ensure_ascii=False).replace("\x7f", "\\u007f")
    return '"""\n' + text.replace("\\", "\\\\").replace('"""', '""\\"').replace("\r", "\\r").replace("\x7f", "\\u007f") + '"""' \
        if not text.endswith('"') else json.dumps(text, ensure_ascii=False)


def toml_value(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, list):
        return "[" + ", ".join(toml_value(v) for v in value) + "]"
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{k} = {toml_value(v)}" for k, v in value.items()) + " }"
    return toml_text(value)


def toml(snippets, rules, is_private):
    parts = ["# Imported from Espanso."]
    if is_private:
        parts.append("private = true")
    for table, items in (("snippet", snippets), ("app", rules)):
        for item in items:
            lines = [f"[[{table}]]"]
            for key, value in item.items():
                if key == "vars":
                    # One line each. A text in a table on one line must not have line breaks.
                    rows = ["    { " + ", ".join(f"{k} = {json.dumps(v, ensure_ascii=False) if isinstance(v, str) else toml_value(v)}"
                                                 for k, v in var.items()) + " }," for var in value]
                    lines.append("vars = [\n" + "\n".join(rows) + "\n]")
                else:
                    lines.append(f"{key} = {toml_value(value)}")
            parts.append("\n".join(lines))
    text = "\n\n".join(parts) + "\n"
    back = tomllib.loads(text)
    if back.get("snippet", []) != snippets or back.get("app", []) != rules:
        raise SystemExit("A snippet would change on its way into TOML. Nothing was written.")
    return text


def espanso_folder():
    for folder in ("~/Library/Application Support/espanso", "~/.config/espanso"):
        if Path(folder).expanduser().is_dir():
            return Path(folder).expanduser()
    raise SystemExit("There is no Espanso configuration.")


class Loader(yaml.SafeLoader):
    """Reads YAML as Espanso does: `yes`, `1.50` and `2026-01-01` are texts."""


Loader.yaml_implicit_resolvers = {}
for tag, pattern, first in (("bool", r"true|false", "tf"), ("null", r"~|null|", ["~", "n", ""]), ("int", r"-?(0|[1-9][0-9]*)", "-0123456789"),
                            ("merge", r"<<", "<")):
    Loader.add_implicit_resolver(f"tag:yaml.org,2002:{tag}", re.compile(f"^(?:{pattern})$"), list(first))


def load(path):
    try:
        return yaml.load(path.read_text(), Loader) or {}
    except yaml.YAMLError as error:
        mark = getattr(error, "problem_mark", None)
        raise SystemExit(f"{path.name} is not valid YAML" + (f", line {mark.line + 1}" if mark else "")) from None
    except Exception as error:  # Its message may have a text in it.
        raise SystemExit(f"{path.name} cannot be read ({type(error).__name__})") from None


def app_rules(folder, notes):
    """The apps for which Espanso uses the clipboard."""
    rules = []
    for path in sorted((folder / "config").glob("*.yml")):
        config = load(path)
        mode = {"clipboard": "paste", "inject": "keys"}.get(str(config.get("backend", "")).lower())
        found = [k for k in config if k.startswith("filter_")]
        if not found:
            continue
        name = re.fullmatch(r"\^?((?:[\w-]|\\\.|\.)+)\$?", str(config.get("filter_class", "")))
        if found == ["filter_class"] and name and mode:
            rules.append({"app": name[1].replace("\\.", "."), "insert": mode})
        else:
            notes.append(f"config/{path.name}: this rule for an app is not taken over")
    return rules


def free_path(folder, title, results):
    """Two match files can have names that become the same."""
    name = plain(title).replace("_", "-")
    taken, path, number = {p for p, _ in results}, folder / f"{name}.toml", 2
    while path in taken:
        path, number = folder / f"{name}-{number}.toml", number + 1
    return path


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, name = tempfile.mkstemp(dir=path.parent, prefix=".")  # Only the user can read it.
    with os.fdopen(handle, "w") as file:
        file.write(text)
    os.replace(name, path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("--write", "--replace"):
        parser.add_argument(name, action="store_true")
    for name in ("--private", "--skip"):
        parser.add_argument(name, action="append", default=[], metavar="NAME")
    parser.add_argument("--to", type=Path, default=Path("~/.config/oxyglobin/snippets").expanduser())
    args = parser.parse_args()
    folder, notes = espanso_folder(), []
    files = [p for p in sorted((folder / "match").rglob("*.yml")) if not p.name.startswith("_") and p.name not in ("_manifest.yml", "_pkgsource.yml")]
    names = {p.name for p in files} | {p.parent.name for p in files}
    for wanted in args.private + args.skip:
        if wanted not in names:
            raise SystemExit(f"There is no match file {wanted}.")
    seen, total = {}, 0
    # Espanso knows the global variables of one file in the others too. If two have the same name, that of its own file counts.
    global_vars = {v["name"]: v for p in sorted((folder / "match").rglob("*.yml")) if p.name not in ("_manifest.yml", "_pkgsource.yml")
                   for v in load(p).get("global_vars") or []}
    results = []
    for path in files:
        title = path.parent.name if path.name == "package.yml" else path.stem
        if path.name in args.skip or title in args.skip:
            print(f"{title}: left out")
            continue
        data = load(path)
        is_private = path.name in args.private or title in args.private
        made, flagged, failed = [], [], []
        for match in data.get("matches") or []:
            triggers = [match.get("trigger")] if "trigger" in match else match.get("triggers")
            shown = ", ".join(t for t in triggers if isinstance(t, str)) if isinstance(triggers, list) else ""
            shown = shown or ("a regex" if "regex" in match else "a match")
            try:
                one = snippet(match, global_vars | {v["name"]: v for v in data.get("global_vars") or []})
            except Unsupported as error:
                failed.append(f"{shown}: {error}")
                continue
            except Exception as error:  # Its message may have a text in it.
                failed.append(f"{shown}: something in it is not as expected ({type(error).__name__})")
                continue
            if not is_private and looks_secret(one.get("text", "")):
                one["private"] = True
                flagged.append(shown)
            for trigger in one.get("triggers") or [one.get("trigger")]:
                if trigger in seen and trigger:
                    notes.append(f"{trigger} is in {seen[trigger]} and in {title}. The first one counts")
                seen.setdefault(trigger, title)
            made.append(one)
        total += len(made)
        print(f"{title}: {len(made)} snippets" + (", private" if is_private else ""))
        if made:
            print("  " + " ".join(t for s in made for t in s.get("triggers") or [s.get("trigger", "(regex)")]))
        if flagged:
            print("  look like passwords, so they are private: " + " ".join(flagged))
        for line in failed:
            print(f"  NOT taken over: {line}")
        if made:
            results.append((free_path(args.to, title, results), toml(made, [], is_private)))
    rules = app_rules(folder, notes)
    if rules:
        results.append((free_path(args.to, "apps", results), toml([], rules, False)))
        print(f"apps: {len(rules)} rules")
    for note in notes:
        print(f"Note: {note}")
    print(f"{total} snippets in all")
    if not args.write:
        print("Nothing was written. Use --write for that.")
        return
    for path, text in results:
        if path.exists() and not args.replace:
            print(f"{path.name} is there already, and stays as it is")
            continue
        write(path, text)
        print(f"wrote {path.name}")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # Without its message and the values around it, which may have a text in them.
        sys.exit(f"The import failed ({type(error).__name__}, line {error.__traceback__.tb_next.tb_lineno}).")
