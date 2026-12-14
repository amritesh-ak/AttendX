"""Local comparison only. Never print attendance contents or upload backups."""
import argparse
import json
from pathlib import Path

KEYS = ('semesters','subjects','slots','lectures','holidays','preferences')

def read_backup(path):
    data = json.loads(Path(path).read_text(encoding='utf-8-sig'))
    if data.get('format') != 'attendx-backup' or data.get('version') != 3:
        raise ValueError('Expected schema-3 backup exported from both signed QA builds.')
    result = {}
    for key in KEYS:
        rows = data.get(key)
        if not isinstance(rows,list) or not all(isinstance(row,dict) for row in rows):
            raise ValueError(f'Invalid backup table: {key}')
        result[key] = sorted(json.dumps(row,sort_keys=True,separators=(',',':')) for row in rows)
    return result

def compare(a,b):
    return [key for key in KEYS if a[key] != b[key]]

if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('before'); p.add_argument('after')
    args = p.parse_args()
    a,b = read_backup(args.before),read_backup(args.after)
    diff = compare(a,b)
    if diff:
        raise SystemExit('DIFFERENT: '+', '.join(diff)+'. Review locally; date-boundary generation can add rows. No pass claimed.')
    if not a['semesters'] or not a['lectures']:
        raise SystemExit('Identical but fixture is empty. Test with attendance records.')
    print('PASS: all six backup tables identical; no attendance data printed.')
