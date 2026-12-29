"""Compare channel metadata to the public GitHub release without downloading an APK."""
import argparse
import json
import re
from pathlib import Path
from urllib.request import Request, urlopen
from publication import validate_manifest, require

def audit(manifest, release, report=None):
    validate_manifest(manifest)
    item = manifest['release']
    if item is None:
        print('No release advertised.')
        return
    version = item['version']
    require(release.get('tag_name') == 'v'+version and release.get('draft') is False, 'Wrong or draft release')
    matches = [a for a in release.get('assets', []) if a.get('name') == 'AttendX.apk']
    require(len(matches) == 1, 'Expected exactly one AttendX.apk')
    asset = matches[0]
    require(asset.get('browser_download_url') == item['url'] and asset.get('state') == 'uploaded', 'Wrong release asset')
    digest = asset.get('digest') or ''
    require(re.fullmatch('sha256:[a-f0-9]{64}',digest) and asset.get('size',0)>0,'Missing release digest or size')
    if report is not None:
        require(report.get('package')=='in.attendx.attendx' and report.get('qaOnly') is False, 'Not a release report')
        require(report.get('version')==version and report.get('build')==item['build'], 'Build mismatch')
        require(asset['size']==report.get('bytes') and digest[7:]==report.get('apkSha256'), 'APK differs from local report')
        require(report.get('certificateSha256')=='37cb2e3a74a0426129c191d78af5262aeba20c102007be8497e12d76ce7d648c','Unexpected signer')
    print('PASS',version, item['build'], digest, 'pre-release' if release.get('prerelease') else 'stable')
    if report is None:
        print('Metadata only. Supply --report to compare the verified build, signer and local digest.')

if __name__ == '__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('manifest',type=Path)
    cli.add_argument('--report',type=Path)
    args=cli.parse_args()
    data=json.loads(args.manifest.read_text(encoding='utf-8-sig'))
    validate_manifest(data)
    release={}
    if data['release']:
        tag='v'+data['release']['version']
        req=Request('https://api.github.com/repos/amritesh-ak/AttendX/releases/tags/'+tag,headers={'User-Agent':'AttendX-channel-check'})
        with urlopen(req,timeout=20) as response:
            release=json.load(response)
    audit(data,release,json.loads(args.report.read_text(encoding='utf-8-sig')) if args.report else None)
