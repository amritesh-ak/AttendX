"""Capture real AttendX screens using ADB, with explicit review before README changes."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
START = '<!-- PORTFOLIO_GALLERY_START -->'
END = '<!-- PORTFOLIO_GALLERY_END -->'
SCREENS = [
    ('home', 'Home dashboard', 'Home, with a practice semester and sample attendance'),
    ('subjects', 'Subject insights', 'Subjects tab, showing sample subject-wise attendance'),
    ('attendance-calendar', 'Attendance calendar', 'Subject > Previous attendance > Calendar'),
    ('timetable', 'Weekly timetable', 'Timetable tab > Day or Week, showing scheduled classes'),
]

def adb_path():
    candidates = [shutil.which('adb')]
    for env in ('ANDROID_HOME', 'ANDROID_SDK_ROOT'):
        if os.environ.get(env):
            candidates.append(str(Path(os.environ[env]) / 'platform-tools' / 'adb.exe'))
            candidates.append(str(Path(os.environ[env]) / 'platform-tools' / 'adb'))
    if os.environ.get('LOCALAPPDATA'):
        candidates.append(str(Path(os.environ['LOCALAPPDATA']) / 'Android/Sdk/platform-tools/adb.exe'))
    return next((p for p in candidates if p and Path(p).is_file()), None)

def gallery():
    lines = [START, '## Screenshots', '', '<div align="center">', '<table>']
    for i in range(0, len(SCREENS), 2):
        pair = SCREENS[i:i+2]
        lines.extend(['<tr>', *[f'<td align="center"><strong>{label}</strong></td>' for _, label, _ in pair], '</tr>', '<tr>', *[f'<td><img src="docs/screenshots/{name}.png" alt="{label}" width="260" /></td>' for name, label, _ in pair], '</tr>'])
    lines.extend(['</table>', '</div>', '', 'Actual Android device captures using the practice dataset; sample attendance is for demonstration only.', END])
    return '\n'.join(lines)

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--device', help='ADB serial, required if multiple devices are connected')
    a = p.parse_args()
    adb = adb_path()
    if not adb:
        raise SystemExit('ADB not found. Set ANDROID_HOME or add platform-tools to PATH.')
    devices = subprocess.check_output([adb, 'devices'], text=True).splitlines()[1:]
    ready = [line.split()[0] for line in devices if len(line.split()) >= 2 and line.split()[1] == 'device']
    if a.device:
        if a.device not in ready: raise SystemExit('Requested device is not connected and authorized.')
        serial = a.device
    elif len(ready) == 1: serial = ready[0]
    else: raise SystemExit('Connect exactly one authorized device, or pass --device SERIAL.')
    cmd = [adb, '-s', serial]
    pkg = subprocess.check_output(cmd + ['shell', 'dumpsys', 'package', 'in.attendx.attendx'], text=True)
    if 'versionName=1.6.3' not in pkg or 'versionCode=19 ' not in pkg:
        raise SystemExit('Expected installed v1.6.3 build 19. No screenshots captured.')
    readme = ROOT / 'README.md'
    content = readme.read_text(encoding='utf-8')
    if content.count(START) != 1 or content.count(END) != 1 or content.index(START) > content.index(END):
        raise SystemExit('README gallery markers missing or invalid. No changes made.')
    target = ROOT / 'docs/screenshots'
    if any((target / f'{name}.png').exists() for name, _, _ in SCREENS):
        raise SystemExit('Gallery files already exist. Preserve or rename them before recapturing.')
    print('Use only the practice semester, preferably on a dedicated QA device. Hide private data and notifications.')
    print('Do not import over or delete your real attendance. The tool does not change app data.')
    if input('Type CAPTURE to start: ') != 'CAPTURE': return
    with tempfile.TemporaryDirectory(prefix='attendx-gallery-') as tmp:
        stage = Path(tmp)
        for name, label, instruction in SCREENS:
            print(f'\nOpen {instruction} on the phone.')
            if input(f'Type CAPTURE for {label}: ') != 'CAPTURE':
                print('Cancelled; no repository files changed.'); return
            data = subprocess.check_output(cmd + ['exec-out', 'screencap', '-p'])
            if not data.startswith(b'\x89PNG\r\n\x1a\n') or not data.endswith(b'IEND\xaeB`\x82'):
                raise SystemExit('Invalid PNG from device; no repository files changed.')
            path = stage / f'{name}.png'
            path.write_bytes(data)
            print(f'Preview this file before approving: {path}')
            if os.name == 'nt': os.startfile(path)
            if input('Type APPROVE after checking image quality and privacy: ') != 'APPROVE':
                print('Cancelled; no repository files changed.'); return
        updated = content[:content.index(START)] + gallery() + content[content.index(END)+len(END):]
        target.mkdir(parents=True, exist_ok=True)
        for name, _, _ in SCREENS:
            shutil.copyfile(stage / f'{name}.png', target / f'{name}.png')
        readme.write_text(updated, encoding='utf-8', newline='\n')
    print('Gallery ready. Review README.md and docs/screenshots before committing. Nothing uploaded.')

if __name__ == '__main__': main()
