"""Independent date-wise QA report for a local timetable. Not Flutter execution."""
import argparse
import datetime as dt
import json
from collections import Counter
from pathlib import Path
from validate_catalog import validate_timetable


def report(data):
    validate_timetable(data)
    start, end = map(dt.date.fromisoformat, (data['start'], data['end']))
    holidays = {dt.date.fromisoformat(x['date']) for x in data.get('holidays', [])}
    counts = Counter({s['code'].strip().upper(): 0 for s in data['subjects']})
    conflicts = []
    slots = data['slots']
    for i, a in enumerate(slots):
        for b in slots[i+1:]:
            if a['weekday'] == b['weekday'] and a['start'] < b['end'] and b['start'] < a['end']:
                conflicts.append(f"Day {a['weekday']}: {a['code']} {a['start']}-{a['end']} overlaps {b['code']} {b['start']}-{b['end']}")
    date = start
    while date <= end:
        if date not in holidays:
            for slot in slots:
                if slot['weekday'] == date.isoweekday():
                    counts[slot['code'].strip().upper()] += 1
        date += dt.timedelta(days=1)
    return {"semester": data['semester'], "start": str(start), "end": str(end),
            "weekly_slots": len(slots), "excluded_dates": len(holidays), "expected_total": sum(counts.values()),
            "subjects": [{"code": s['code'], "expected_classes": counts[s['code'].strip().upper()],
                          "strict_max_absences": (100-s.get('threshold',75))*counts[s['code'].strip().upper()]//100} for s in data['subjects']],
            "overlaps_for_review": conflicts, "warning": "Counts assume every remaining scheduled lecture takes place. Verify dates, holidays and courses against the official source before publishing."}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('timetable', type=Path)
    parser.add_argument('--out', type=Path)
    args = parser.parse_args()
    result = json.dumps(report(json.loads(args.timetable.read_text(encoding='utf-8-sig'))), indent=2)
    if args.out:
        args.out.write_text(result + '\n', encoding='utf-8')
    print(result)
