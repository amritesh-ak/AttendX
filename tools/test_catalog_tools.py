import copy
import json
import tempfile
import unittest
from pathlib import Path
from validate_catalog import BASE, read_json, validate_calendar, validate_catalog, validate_timetable, validate_publication
from build_timetable import build
from qa_timetable import report

ROOT = Path(__file__).resolve().parents[1]


class CatalogTests(unittest.TestCase):
    def setUp(self):
        self.calendar = read_json(ROOT / 'catalog/academic-calendar-2026-27-even.json')
        self.demo = read_json(ROOT / 'examples/timetable.qa-dummy.json')
        self.entry = {'branch': 'Mining (TEST ONLY)', 'semester': 6, 'url': BASE+'timetables/demo/mining.json'}
        self.catalog = {'version': 1, 'timetables': [self.entry]}

    def test_calendar_and_demo(self):
        validate_calendar(self.calendar)
        validate_timetable(self.demo)
        self.assertEqual(report(self.demo)['expected_total'], 204)
        self.assertFalse(report(self.demo)['overlaps_for_review'])

    def test_empty_catalog_is_valid(self):
        validate_catalog({'version': 1, 'timetables': []})

    def test_duplicate_normalized_entry(self):
        self.catalog['timetables'].append(dict(self.entry, branch=' '+self.entry['branch']))
        with self.assertRaises(ValueError):
            validate_catalog(self.catalog)

    def test_reject_bad_times_and_boolean_threshold(self):
        data = copy.deepcopy(self.demo)
        data['slots'][0]['start'] = '09:00:00'
        with self.assertRaises(ValueError):
            validate_timetable(data)
        data = copy.deepcopy(self.demo)
        data['subjects'][0]['threshold'] = True
        with self.assertRaises(ValueError):
            validate_timetable(data)

    def test_demo_cannot_be_promoted(self):
        with self.assertRaises(ValueError):
            build(self.demo, self.calendar)

    def test_calendar_merge_excludes_only_explicit_days(self):
        schedule = {'version': 1, 'semester': 'Synthetic tool test', 'subjects': [{'code': 'X1', 'name': 'Fixture'}], 'slots': [{'code': 'X1', 'weekday': 5, 'start': '09:00', 'end': '10:00'}]}
        data = build(schedule, self.calendar)
        excluded = {h['date'] for h in data['holidays']}
        self.assertEqual(data['calendarStatus'], 'partial_calendar_qa_only')
        self.assertIn('2027-01-15', excluded)
        self.assertNotIn('2027-02-26', excluded)
        self.calendar['examPeriods'][0]['excludeFromTeachingForecast'] = True
        self.assertIn('2027-02-26', {h['date'] for h in build(schedule, self.calendar)['holidays']})

    def test_publication_cross_reference_and_demo_label(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            path = root/'timetables/demo/mining.json'
            path.parent.mkdir(parents=True)
            path.write_text(json.dumps(self.demo), encoding='utf-8')
            manifest = root/'catalog.json'
            manifest.write_text(json.dumps(self.catalog), encoding='utf-8')
            self.assertEqual(validate_publication(root), 1)
            partial = dict(self.demo, calendarStatus='partial_calendar_qa_only')
            path.write_text(json.dumps(partial), encoding='utf-8')
            with self.assertRaises(ValueError):
                validate_publication(root)
            path.write_text(json.dumps(self.demo), encoding='utf-8')
            self.entry['branch'] = 'Mining'
            manifest.write_text(json.dumps(self.catalog), encoding='utf-8')
            with self.assertRaises(ValueError):
                validate_publication(root)
            self.entry['branch'] = 'Mining (TEST ONLY)'
            self.entry['url'] = BASE+'timetables/demo/missing.json'
            manifest.write_text(json.dumps(self.catalog), encoding='utf-8')
            with self.assertRaises(FileNotFoundError):
                validate_publication(root)


if __name__ == '__main__':
    unittest.main()
