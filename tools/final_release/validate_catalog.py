"""Validate version-1 AttendX JSON and complete timetable-branch publications."""
import argparse
import datetime as dt
import json
import re
from pathlib import Path
from urllib.parse import urlparse

BASE = 'https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/'


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def read_json(path):
    raw = Path(path).read_bytes()
    require(len(raw) <= 500_000, f'{path}: exceeds 500 KB download limit')
    return json.loads(raw.decode('utf-8-sig'))


def text(row, key, optional=False):
    v = row.get(key, '' if optional else None)
    require(isinstance(v, str) and (optional or v.strip()), f'Invalid {key}')
    return v.strip()


def rows(data, key, optional=False):
    v = data.get(key, [] if optional else None)
    require(isinstance(v, list) and all(isinstance(r, dict) for r in v), f'Invalid {key}')
    return v


def date(value):
    require(isinstance(value, str) and re.fullmatch(r'\d{4}-\d{2}-\d{2}', value), 'Expected YYYY-MM-DD')
    return dt.date.fromisoformat(value)


def time(value):
    require(isinstance(value, str) and re.fullmatch(r'\d{2}:\d{2}', value), 'Expected HH:mm')
    t = dt.time.fromisoformat(value)
    return t.hour * 60 + t.minute


def version(data):
    require(isinstance(data, dict) and type(data.get('version')) is int and data['version'] == 1, 'Expected version 1 object')


def period(data):
    start, end = date(data['start']), date(data['end'])
    require(0 <= (end-start).days <= 366, 'Invalid teaching period')
    return start, end


def holidays(data, start, end):
    seen = set()
    for row in rows(data, 'holidays', True):
        d = date(row['date'])
        require(start <= d <= end and d not in seen, 'Invalid/duplicate holiday')
        text(row, 'label')
        seen.add(d)
    return seen


def validate_catalog(data):
    version(data)
    items = rows(data, 'timetables')
    require(len(items) <= 500, 'Catalog exceeds 500 entries')
    seen = set()
    for row in items:
        semester = row.get('semester')
        require(type(semester) is int and 1 <= semester <= 12, 'Invalid semester')
        key = (text(row, 'branch'), semester, text(row, 'section', True))
        require(key not in seen, 'Duplicate catalog entry')
        seen.add(key)
        url = urlparse(text(row, 'url'))
        require(url.scheme == 'https' and url.hostname and not url.username and not url.password, 'Public HTTPS URL required')


def validate_timetable(data):
    version(data)
    start, end = period(data)
    text(data, 'semester')
    codes = set()
    for row in rows(data, 'subjects'):
        c = text(row, 'code').upper()
        text(row, 'name')
        require(c not in codes, 'Duplicate subject')
        codes.add(c)
        threshold = row.get('threshold', 75)
        require(type(threshold) is int and 1 <= threshold <= 100, 'Invalid threshold')
    require(1 <= len(codes) <= 60, 'Invalid subject count')
    slots = rows(data, 'slots')
    require(len(slots) <= 150, 'At most 150 timetable slots')
    seen = set()
    for row in slots:
        key = (text(row, 'code').upper(), row['weekday'], time(row['start']), time(row['end']))
        require(key[0] in codes and type(key[1]) is int and 1 <= key[1] <= 7 and key[2] < key[3] and key not in seen, 'Invalid/duplicate slot')
        text(row, 'room', True)
        seen.add(key)
    holidays(data, start, end)


def validate_calendar(data):
    version(data)
    start, end = period(data)
    text(data, 'academicSession')
    require(data.get('term') in ('odd', 'even'), 'Invalid term')
    source = data.get('source')
    require(isinstance(source, dict), 'Missing official source')
    u = urlparse(text(source, 'url'))
    require(u.scheme == 'https' and u.hostname in ('iitbhu.ac.in', 'www.iitbhu.ac.in') and not u.username and not u.password, 'Expected IIT BHU source URL')
    holidays(data, start, end)
    for row in rows(data, 'examPeriods', True):
        a, b = date(row['start']), date(row['end'])
        require(a <= b and (b-a).days <= 366, 'Invalid exam period')
        require(type(row.get('excludeFromTeachingForecast')) is bool, 'Explicit exam exclusion flag required')
        text(row, 'label')


def validate_publication(root):
    root = Path(root).resolve()
    catalog = read_json(root / 'catalog.json')
    validate_catalog(catalog)
    for entry in catalog['timetables']:
        url = text(entry, 'url')
        require(url.startswith(BASE), 'Timetable must be hosted in the timetable branch')
        relative = url[len(BASE):]
        require(re.fullmatch(r'timetables/[A-Za-z0-9_./-]+\.json', relative) and '..' not in relative.split('/'), 'Invalid timetable path')
        target = (root / relative).resolve()
        require(target.is_relative_to(root), 'Path outside publication')
        timetable = read_json(target)
        validate_timetable(timetable)
        require(timetable.get('calendarStatus') != 'partial_calendar_qa_only', 'Do not publish timetables generated with a partial calendar')
        # Never present fictional fixtures as official entries.
        demo = '/demo/' in relative or 'test only' in timetable['semester'].lower() or 'fictional' in timetable['semester'].lower()
        if demo:
            require('test only' in entry['branch'].lower() and 'test only' in timetable['semester'].lower(), 'Demo must be labelled TEST ONLY in catalog and dataset')
        print('Validated timetable:', relative)
    for path in sorted((root / 'academic-calendar').glob('*.json')):
        validate_calendar(read_json(path))
        print('Validated calendar:', path.name)
    return len(catalog['timetables'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('files', nargs='*', type=Path)
    parser.add_argument('--publication', type=Path)
    args = parser.parse_args()
    if not args.files and args.publication is None:
        parser.error('Provide files or --publication')
    for file in args.files:
        data = read_json(file)
        validate = validate_catalog if 'timetables' in data else validate_calendar if 'academicSession' in data else validate_timetable
        validate(data)
        print('Valid structure:', file)
    if args.publication:
        print(f'Validated {validate_publication(args.publication)} published entries')
