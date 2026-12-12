"""Merge a reviewed lecture schedule with an official teaching calendar; never invent classes."""
import argparse
import datetime as dt
import json
from pathlib import Path
from validate_catalog import read_json, validate_calendar, validate_timetable, require
from qa_timetable import report


def build(schedule, calendar):
    validate_calendar(calendar)
    # Require the maintainer to supply real subject/slot rows and the intended term label.
    require(isinstance(schedule, dict) and schedule.get('version') == 1, 'Version 1 schedule required')
    require('test only' not in schedule.get('semester', '').lower() and 'fictional' not in schedule.get('semester', '').lower(), 'Do not combine fictional QA data with an official calendar')
    for s in schedule.get('subjects', []):
        require(not s.get('code', '').upper().startswith('DEMO'), 'Demo subject cannot become official')
    result = {k: schedule[k] for k in ('version', 'semester', 'subjects', 'slots')}
    result.update(start=calendar['start'], end=calendar['end'])
    complete = not calendar.get('pendingVerification') and str(calendar.get('status', '')).startswith('verified')
    result['calendarStatus'] = 'verified_calendar' if complete else 'partial_calendar_qa_only'
    result['calendarSource'] = calendar['source']['url']
    holidays = {h['date']: h['label'] for h in calendar.get('holidays', [])}
    start, end = map(dt.date.fromisoformat, (calendar['start'], calendar['end']))
    for exam in calendar.get('examPeriods', []):
        if not exam['excludeFromTeachingForecast']:
            continue
        day = max(start, dt.date.fromisoformat(exam['start']))
        last = min(end, dt.date.fromisoformat(exam['end']))
        while day <= last:
            holidays.setdefault(day.isoformat(), exam['label'])
            day += dt.timedelta(days=1)
    result['holidays'] = [{'date': k, 'label': v} for k, v in sorted(holidays.items())]
    validate_timetable(result)
    require(result['slots'], 'A real weekly lecture schedule is required')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('schedule', type=Path)
    parser.add_argument('calendar', type=Path)
    parser.add_argument('--out', required=True, type=Path)
    parser.add_argument('--allow-partial-calendar', action='store_true', help='For QA only; review missing dates before official publication')
    args = parser.parse_args()
    calendar = read_json(args.calendar)
    require(args.allow_partial_calendar or (not calendar.get('pendingVerification') and str(calendar.get('status', '')).startswith('verified')), 'Calendar not fully verified; use --allow-partial-calendar for QA only')
    require(not args.out.exists(), 'Output already exists; choose a new filename')
    data = build(read_json(args.schedule), calendar)
    result = report(data)
    require(not result['overlaps_for_review'], 'Overlapping slots: resolve sections/electives before publishing')
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n', encoding='utf-8')
    print(json.dumps(result, indent=2, ensure_ascii=False))
    print('Review against official timetable and calendar before publication.')
