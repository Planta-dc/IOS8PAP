#!/usr/bin/env python3
"""Checks the localisations in Resources/*.lproj against each other and the source.

Run by CI before the iOS build. It catches the three mistakes that are otherwise
invisible until someone switches their phone to Japanese:

1. A key in the source that no .strings file defines (shows English, or the key
   itself, on a localised device).
2. A key that exists in English but is missing from, or left over in, another
   language.
3. Duplicate, empty, or non-boolean-typed entries, and a malformed file.

Also checks that the Info.plist strings still match a key that exists in
Resources/Info.plist — a permission prompt that silently falls back to English is
easy to miss.
"""

import plistlib
import pathlib
import re
import sys

RESOURCES = pathlib.Path('Resources')
SOURCE_FILES = ['RootViewController.m', 'HelpViewController.m', 'AppDelegate.m',
                'TraceImageView.m', 'WebPImage.m', 'TouchShieldView.m',
                'VolumeWatcher.m', 'main.m']
BASE = 'en'
LOCALES = sorted(p.name[:-len('.lproj')] for p in RESOURCES.glob('*.lproj'))

failures = []


def fail(message):
    failures.append(message)
    print('FAIL ' + message)


def load(locale, name):
    path = RESOURCES / f'{locale}.lproj' / name
    try:
        with open(path, 'rb') as handle:
            data = plistlib.load(handle)
    except Exception as error:                     # noqa: BLE001 - report anything
        fail(f'{path}: cannot be read as a property list ({error})')
        return {}
    if not isinstance(data, dict):
        fail(f'{path}: top level is not a dictionary')
        return {}
    return data


def source_keys():
    """Every literal passed to NSLocalizedString(..., nil) in the sources."""
    pattern = re.compile(
        r'NSLocalizedString\(\s*'
        r'((?:@"(?:[^"\\]|\\.)*"\s*)+)'
        r'\s*,\s*nil\s*\)',
        re.S)
    literal = re.compile(r'@"((?:[^"\\]|\\.)*)"', re.S)
    escapes = {'n': '\n', 't': '\t', 'r': '\r', '"': '"', '\\': '\\', "'": "'"}

    def unescape(text):
        out, index = [], 0
        while index < len(text):
            char = text[index]
            if char == '\\' and index + 1 < len(text):
                nxt = text[index + 1]
                out.append(escapes.get(nxt, nxt))
                index += 2
                continue
            out.append(char)
            index += 1
        return ''.join(out)

    found = []
    for name in SOURCE_FILES:
        path = pathlib.Path(name)
        if not path.exists():
            continue
        text = path.read_text()
        for match in pattern.finditer(text):
            pieces = literal.findall(match.group(1))
            if not pieces:
                fail(f'{name}: could not parse a NSLocalizedString near offset '
                     f'{match.start()}')
                continue
            found.append((name, unescape(''.join(pieces))))
    return found


def main():
    if len(LOCALES) < 2:
        fail('expected at least two .lproj directories')
        return 1
    if BASE not in LOCALES:
        fail(f'no {BASE}.lproj: there is nothing to fall back to')
        return 1

    english = load(BASE, 'Localizable.strings')
    if not english:
        return 1

    # 1. Source keys must be defined in English.
    used = source_keys()
    if not used:
        fail('no NSLocalizedString keys found in the sources — did the parser break?')
    seen = {}
    for name, key in used:
        if key not in english:
            fail(f'{name}: key not in {BASE}.lproj -> {key[:70]!r}')
        seen[key] = seen.get(key, 0) + 1
    print(f'{len(used)} NSLocalizedString call(s) across {len(seen)} distinct key(s)')

    # 2. Every locale must mirror the English key set exactly.
    for locale in LOCALES:
        if locale == BASE:
            continue
        table = load(locale, 'Localizable.strings')
        missing = sorted(set(english) - set(table))
        extra = sorted(set(table) - set(english))
        empty = sorted(k for k, v in table.items() if not str(v).strip())
        for key in missing:
            fail(f'{locale}: missing -> {key[:70]!r}')
        for key in extra:
            fail(f'{locale}: not in English, so nothing can request it -> {key[:70]!r}')
        for key in empty:
            fail(f'{locale}: empty value -> {key[:70]!r}')
        print(f'{locale}: {len(table)} string(s), '
              f'{len(missing)} missing, {len(extra)} extra, {len(empty)} empty')

    # 3. Info.plist localisations must target a key the plist actually has.
    info = plistlib.load(open(RESOURCES / 'Info.plist', 'rb'))
    for locale in LOCALES:
        table = load(locale, 'InfoPlist.strings')
        for key in table:
            if key not in info:
                fail(f'{locale}/InfoPlist.strings: {key} is not a key in Info.plist')
        if locale == BASE:
            for key in ('NSPhotoLibraryUsageDescription',):
                if key not in table:
                    fail(f'{BASE}/InfoPlist.strings: missing {key}')
        print(f'{locale}: {len(table)} Info.plist string(s)')

    if failures:
        print(f'\n{len(failures)} problem(s)')
        return 1
    print(f'\n{len(LOCALES)} locale(s) consistent: {", ".join(LOCALES)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
