"""Prepare a local timetable worktree for public distribution. Dry run by default."""
import argparse
import json
import subprocess
from pathlib import Path
from validate_catalog import read_json, validate_catalog


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args], text=True).strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--publication', type=Path, required=True)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    root = args.publication.resolve(strict=True)
    if git(root, 'branch', '--show-current') != 'timetable' or git(root, 'status', '--porcelain'):
        raise SystemExit('Use a clean timetable branch worktree.')
    catalog = root / 'catalog.json'
    data = read_json(catalog)
    validate_catalog(data)
    old = data['timetables']
    data['timetables'] = [r for r in old if 'TEST ONLY' not in (r['branch'] + ' ' + r.get('section', '')).upper() and '/demo/' not in r['url'].lower()]
    validate_catalog(data)
    manifest = root / 'app-update.json'
    print(f'Remove {len(old)-len(data["timetables"])} test entries; retain {len(data["timetables"])} other entries.')
    print('Keep existing release manifest.' if manifest.exists() else 'Initialize release manifest with no published version.')
    if args.apply:
        if old != data['timetables']:
            catalog.write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n', encoding='utf-8')
        if not manifest.exists():
            manifest.write_text('{"schema":1,"release":null}\n', encoding='utf-8')
        print('Local changes only. Review git diff before publishing.')
    else:
        print('Dry run; no files changed. Add --apply to prepare the local channel.')

if __name__ == '__main__':
    main()
