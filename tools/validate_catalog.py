"""Validate the static catalog structure and optionally local timetable JSON files."""
import json, sys, datetime
from pathlib import Path
from urllib.parse import urlparse

def require(ok, msg):
    if not ok:
        raise ValueError(msg)

def validate_catalog(data):
    require(data.get('version') == 1, 'Catalog version must be 1')
    rows = data.get('timetables')
    require(isinstance(rows, list) and 1 <= len(rows) <= 500, 'Catalog needs 1–500 real entries')
    seen = set()
    for row in rows:
        key = (row['branch'], row['semester'], row.get('section', ''))
        require(isinstance(key[0], str) and key[0].strip(), 'Missing department')
        require(type(key[1]) is int and 1 <= key[1] <= 12, 'Invalid semester')
        require(key not in seen, 'Duplicate catalog entry'); seen.add(key)
        url = urlparse(row['url'])
        require(url.scheme == 'https' and url.hostname and not url.username and not url.password, 'Public HTTPS URL required')

def validate_timetable(data):
    require(data.get('version') == 1, 'Timetable version must be 1')
    start, end = map(datetime.date.fromisoformat, (data['start'], data['end']))
    require(0 <= (end-start).days <= 366, 'Invalid teaching period')
    require(data['semester'].strip(), 'Missing semester name')
    codes = set()
    for row in data['subjects']:
        c = row['code'].strip().upper()
        require(c and c not in codes and row['name'].strip(), 'Missing/duplicate subject'); codes.add(c)
        require(type(row.get('threshold',75)) is int and 1 <= row.get('threshold',75) <= 100, 'Invalid threshold')
    require(1 <= len(codes) <= 60, 'Invalid subject count')
    seen=set()
    for row in data['slots']:
        a,b = (datetime.time.fromisoformat(row[k]) for k in ('start','end'))
        key = (row['code'].strip().upper(),row['weekday'],a,b)
        require(key[0] in codes and type(key[1]) is int and 1 <= key[1] <= 7 and a<b and key not in seen, 'Invalid/duplicate slot'); seen.add(key)
    holidays=set()
    for row in data.get('holidays',[]):
        d=datetime.date.fromisoformat(row['date'])
        require(start<=d<=end and d not in holidays and row['label'].strip(), 'Invalid/duplicate holiday'); holidays.add(d)
if __name__ == '__main__':
    for file in sys.argv[1:]:
        data=json.loads(Path(file).read_text(encoding='utf-8'))
        (validate_catalog if 'timetables' in data else validate_timetable)(data)
        print('Valid structure:', file)
