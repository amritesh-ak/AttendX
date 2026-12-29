"""Prepare the public AttendX data branch; never push or upload an APK automatically."""
import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path
from urllib.parse import urlparse
from urllib.request import urlopen
from validate_catalog import BASE, read_json, validate_catalog, validate_timetable, validate_calendar

RELEASE_BASE = 'https://github.com/amritesh-ak/AttendX/releases/download/'
HEX = re.compile(r'[a-fA-F0-9]{64}')
VERSION = re.compile(r'\d+\.\d+\.\d+')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def is_demo(entry, dataset=None):
    label = ' '.join(str(entry.get(k, '')) for k in ('branch', 'section', 'label'))
    if dataset:
        label += ' ' + str(dataset.get('semester', ''))
    return bool(re.search(r'\b(?:test only|fictional|demo)\b', label, re.I) or '/demo/' in entry['url'].lower())


def clean_catalog(root, catalog):
    validate_catalog(catalog)
    kept = []
    for entry in catalog['timetables']:
        if is_demo(entry):
            continue
        url = entry['url']
        require(url.startswith(BASE), 'Timetable URL must point to the official data branch.')
        relative = url[len(BASE):]
        require(re.fullmatch(r'timetables/[A-Za-z0-9_./-]+\.json', relative) and '..' not in relative.split('/'), 'Invalid timetable path.')
        target = (root / relative).resolve()
        require(target.is_relative_to(root), 'Timetable path escapes worktree.')
        dataset = read_json(target)
        if is_demo(entry, dataset):
            continue
        validate_timetable(dataset)
        require(dataset.get('calendarStatus') != 'partial_calendar_qa_only', 'Partial calendar cannot be published.')
        kept.append(entry)
    for path in (root / 'academic-calendar').glob('*.json'):
        validate_calendar(read_json(path))
    result = dict(catalog, timetables=kept)
    validate_catalog(result)
    return result


def validate_manifest(value):
    require(isinstance(value, dict) and type(value.get('schema')) is int and value['schema'] == 1 and 'release' in value, 'Invalid manifest schema.')
    release = value['release']
    if release is None:
        return
    require(isinstance(release, dict), 'Invalid release object.')
    version, build, url, notes = (release.get(k) for k in ('version','build','url','notes'))
    require(isinstance(version,str) and VERSION.fullmatch(version) and type(build) is int and 1 <= build <= 2100000000, 'Invalid release version/build.')
    require(isinstance(notes,str) and len(notes.encode('utf-16-le'))//2 <= 4000, 'Invalid release notes.')
    require(isinstance(url,str) and url.startswith(RELEASE_BASE), 'Untrusted asset URL.')
    require(url == f"{RELEASE_BASE}v{version}/AttendX.apk", "Update URL must match release tag and filename.")
    uri = urlparse(url)
    require(uri.netloc == 'github.com' and not uri.query and not uri.fragment and re.fullmatch(r'[^/]+/[^/]+\.apk', url[len(RELEASE_BASE):]), 'Invalid asset URL.')


def hash_file(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(1024*1024), b''):
            h.update(chunk)
    return h.hexdigest()


def report_release(report_path, notes):
    report = read_json(report_path)
    require(report.get('schema') == 1 and report.get('package') == 'in.attendx.attendx' and report.get('qaOnly') is False, 'Expected a verified production release report (not a QA baseline).')
    version, build = report.get('version'), report.get('build')
    require(isinstance(version,str) and VERSION.fullmatch(version) and type(build) is int, 'Invalid build metadata.')
    require(set(report.get('abis', [])) == {'armeabi-v7a','arm64-v8a','x86_64'}, 'All three ABIs required.')
    require(isinstance(report.get('certificateSha256'),str) and HEX.fullmatch(report['certificateSha256']), 'Missing signer fingerprint.')
    apk = report_path.parent / 'AttendX.apk'
    require(apk.is_file() and apk.stat().st_size == report.get('bytes'), 'APK missing or size differs from report.')
    require(hash_file(apk) == report.get('apkSha256'), 'APK SHA-256 differs from report.')
    result = {'schema':1,'release':{'version':version,'build':build,'url':f'{RELEASE_BASE}v{version}/AttendX.apk','notes':notes}}
    validate_manifest(result)
    return result, report


def verify_download(url, report):
    # Do not advertise a missing, corrupt or different remote asset. No credentials.
    # A per-read timeout and bounded total byte count protect against oversized responses.
    import time
    deadline = time.monotonic() + 900
    expected = report['bytes']
    require(0 < expected <= 250_000_000, 'APK exceeds publication size limit.')
    digest = hashlib.sha256()
    received = 0
    with urlopen(url, timeout=15) as response:
        require(response.status == 200 and urlparse(response.url).scheme == 'https', 'Release download failed.')
        while True:
            require(time.monotonic() < deadline, 'Remote verification deadline exceeded.')
            chunk = response.read1(65536)
            if not chunk:
                break
            received += len(chunk)
            require(received <= expected, 'Remote APK larger than verified APK.')
            digest.update(chunk)
    require(received == expected and digest.hexdigest() == report['apkSha256'], 'Remote APK differs from verified release.')


def next_manifest(old, new):
    validate_manifest(old)
    validate_manifest(new)
    if old['release'] is not None and new != old:
        require(new['release'] is not None and new['release']['build'] > old['release']['build'], 'Do not decrease or reuse a published build number.')
    return new


def git(root, *args):
    return subprocess.check_output(['git','-C',str(root),*args],text=True).strip()


def write(path, value):
    temp = path.with_suffix(path.suffix + '.attendx-tmp')
    require(not temp.exists(), f'Unexpected staging file: {temp}')
    temp.write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n',encoding='utf-8')
    temp.replace(path)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--publication',type=Path,required=True)
    p.add_argument('--apply',action='store_true')
    p.add_argument('--report',type=Path)
    p.add_argument('--notes',default='Attendance, timetable and reliability improvements.')
    p.add_argument('--device-verified',action='store_true',help='Attest signed upgrade/backup and beta device checks were completed.')
    args = p.parse_args()
    root = args.publication.resolve(strict=True)
    require(git(root,'branch','--show-current') == 'timetable' and not git(root,'status','--porcelain'), 'Use a clean timetable worktree. Commit or review existing changes first.')
    catalog_path = root/'catalog.json'
    old_catalog = read_json(catalog_path)
    new_catalog = clean_catalog(root,old_catalog)
    manifest_path = root/'app-update.json'
    old_manifest = read_json(manifest_path) if manifest_path.exists() else {'schema':1,'release':None}
    validate_manifest(old_manifest)
    new_manifest = old_manifest
    if args.report:
        new_manifest,report = report_release(args.report.resolve(strict=True),args.notes)
        next_manifest(old_manifest,new_manifest)
        if args.apply:
            require(args.device_verified, 'Signed update and device verification must be completed before advertising.')
            verify_download(new_manifest['release']['url'],report)
    print(f'Remove {len(old_catalog["timetables"])-len(new_catalog["timetables"])} fictional catalog entries; retain {len(new_catalog["timetables"])} real entries.')
    print('Proposed update manifest:',json.dumps(new_manifest,ensure_ascii=True))
    if args.apply:
        if new_catalog != old_catalog:
            write(catalog_path,new_catalog)
        if not manifest_path.exists() or new_manifest != old_manifest:
            write(manifest_path,new_manifest)
        print('Local files prepared. Review git diff and push explicitly.')
    else:
        print('Dry run: no local files changed, no APK advertised.')

if __name__ == '__main__':
    main()
