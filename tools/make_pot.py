#!/usr/bin/env python3
"""Write languages/openwp.pot, the translation template, from the resource
strings the compiler wrote (uistrings.rsj and corestrings.rsj).

    tools/make_pot.py [unit output folder]

The folder defaults to build/.  Each entry carries "#: unit.identifier",
which is how Lazarus' Translations unit finds the string; text that occurs
under more than one identifier also gets that as msgctxt, so that each can
be translated on its own.  Bring the .po files up to date afterwards with

    msgmerge --update --backup=none languages/openwp.xx.po languages/openwp.pot
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UNITS = ['uistrings', 'corestrings']


def po_quote(text):
    s = text.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t')
    lines = s.split('\n')
    if len(lines) == 1:
        return '"%s"' % s
    parts = ['""'] + ['"%s\\n"' % l for l in lines[:-1]]
    if lines[-1]:
        parts.append('"%s"' % lines[-1])
    return '\n'.join(parts)


def read_strings(folder):
    out = []
    for unit in UNITS:
        with open(os.path.join(folder, unit + '.rsj'), encoding='utf-8') as f:
            for s in json.load(f)['strings']:
                out.append((s['name'], bytes(s['sourcebytes']).decode('utf-8')))
    return out


def main():
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'build')
    strings = read_strings(folder)
    count = {}
    for _, text in strings:
        count[text] = count.get(text, 0) + 1
    lines = [
        'msgid ""',
        'msgstr ""',
        '"Project-Id-Version: OpenWP\\n"',
        '"MIME-Version: 1.0\\n"',
        '"Content-Type: text/plain; charset=UTF-8\\n"',
        '"Content-Transfer-Encoding: 8bit\\n"',
        '',
    ]
    for ident, text in strings:
        lines.append('#: ' + ident)
        if '%' in text:
            lines.append('#, object-pascal-format')
        if count[text] > 1:
            lines.append('msgctxt "%s"' % ident)
        lines.append('msgid ' + po_quote(text))
        lines.append('msgstr ""')
        lines.append('')
    dst = os.path.join(ROOT, 'languages', 'openwp.pot')
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines))
    print('%s: %d strings' % (dst, len(strings)))


if __name__ == '__main__':
    main()
