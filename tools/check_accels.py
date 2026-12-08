#!/usr/bin/env python3
"""Reports menus in which two items share an accelerator letter, in English
and in every languages/openwp.*.po.

The menu structure is read from TMainForm.BuildMenus in gui/mainform.pas:
  X := Top(rsY)            a menu on the menu bar
  X := AddItem(P, rsY ...) an item of P that is itself a submenu
  AddItem(P, rsY ...)      an item of P (also Format(rsY, ...), or a
                           variable set from rsY just before)
Items whose caption is not a plain resource string are left out.

  python3 tools/check_accels.py        (exit status 1 when a clash is found)
"""
import glob, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def menus():
    src = open(os.path.join(ROOT, 'gui/mainform.pas'), encoding='utf-8').read()
    body = re.search(r'^procedure TMainForm\.BuildMenus;.*?^end;', src, re.S | re.M).group(0)
    groups = {}           # group key -> [rs ids]
    var = {}              # variable -> group key
    text = {}             # string variable -> the rs id it was set from
    for line in body.split('\n'):
        m = re.search(r'(\w+)\s*:=\s*(rs\w+)\s*;', line)
        if m:
            text[m.group(1)] = m.group(2)
            continue
        m = re.search(r'(\w+)\s*:=\s*Top\((rs\w+)\)', line)
        if m:
            groups.setdefault('(menu bar)', []).append(m.group(2))
            var[m.group(1)] = m.group(2)
            continue
        m = re.search(r'(?:(\w+)\s*:=\s*)?AddItem\((\w+),\s*(?:Format\()?(\w+)', line)
        if m:
            target, parent, rs = m.groups()
            rs = text.get(rs, rs)
            if not rs.startswith('rs'):
                continue
            key = var.get(parent, parent)
            groups.setdefault(key, []).append(rs)
            if target:
                var[target] = rs
    return groups


def accel(caption):
    """The accelerator letter of a caption, lower case, or None."""
    i = 0
    while i < len(caption) - 1:
        if caption[i] == '&':
            if caption[i + 1] == '&':
                i += 2
                continue
            return caption[i + 1].lower()
        i += 1
    return None


def english():
    src = open(os.path.join(ROOT, 'gui/uistrings.pas'), encoding='utf-8').read()
    out = {}
    for m in re.finditer(r"^\s*(rs\w+)\s*=\s*((?:'(?:[^']|'')*'\s*\+?\s*)+);", src, re.M):
        out[m.group(1).lower()] = ''.join(re.findall(r"'((?:[^']|'')*)'", m.group(2))).replace("''", "'")
    return out


def po(path):
    out = {}
    for block in open(path, encoding='utf-8').read().split('\n\n'):
        ids = re.findall(r'^#: uistrings\.(rs\w+)', block, re.M)
        m = re.search(r'^msgstr ((?:".*"\n?)+)', block, re.M)
        if ids and m:
            s = ''.join(re.findall(r'"(.*)"', m.group(1)))
            if s:
                out[ids[0]] = s.replace('\\"', '"').replace('\\\\', '\\')
    return out


def check(name, captions, groups, eng):
    bad = 0
    for key, items in groups.items():
        seen = {}
        for rs in items:
            cap = captions.get(rs.lower()) or eng.get(rs.lower())
            if cap is None:
                continue
            a = accel(cap)
            if a is None:
                continue
            if a in seen:
                print(f'{name}: {key}: "{seen[a]}" and "{cap}" both use &{a}')
                bad += 1
            else:
                seen[a] = cap
    return bad


def main():
    groups = menus()
    eng = english()
    bad = check('en', {}, groups, eng)
    for path in sorted(glob.glob(os.path.join(ROOT, 'languages/openwp.*.po'))):
        lang = os.path.basename(path)[len('openwp.'):-len('.po')]
        bad += check(lang, po(path), groups, eng)
    print(f'{sum(len(v) for v in groups.values())} menu items in {len(groups)} menus; {bad} clashes')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
