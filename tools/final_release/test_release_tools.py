import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from publication import BASE, clean_catalog, next_manifest, report_release, validate_manifest, verify_download
from compare_backups import KEYS, compare, read_backup

class ReleaseToolsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.empty = {'schema':1,'release':None}

    def put(self, filename, value):
        path = self.root/filename
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_text(json.dumps(value),encoding='utf-8')
        return path

    def report(self, **changes):
        apk = b'fixture-not-an-actual-apk'
        (self.root/'AttendX.apk').write_bytes(apk)
        return self.put('release-report.json',dict({'schema':1,'package':'in.attendx.attendx','version':'1.6.1','build':17,'qaOnly':False,'abis':['armeabi-v7a','arm64-v8a','x86_64'],'certificateSha256':'a'*64,'apkSha256':hashlib.sha256(apk).hexdigest(),'bytes':len(apk)},**changes))

    def test_demo_removed_without_modifying_source_file(self):
        data={'version':1,'timetables':[{'branch':'TEST ONLY - Mining','semester':5,'url':BASE+'timetables/demo/qa.json'}]}
        self.assertEqual(clean_catalog(self.root,data)['timetables'],[])
        self.assertEqual(len(data['timetables']),1)
    def test_preserves_valid_official_entries(self):
        url=BASE+'timetables/mining.json'
        self.put('timetables/mining.json',{'version':1,'semester':'Mining','start':'2027-01-05','end':'2027-04-30','subjects':[{'code':'MN321','name':'Example'}],'slots':[]})
        data={'version':1,'timetables':[{'branch':'Mining','semester':5,'url':url}]}
        self.assertEqual(clean_catalog(self.root,data),data)
    def test_fictional_payload_removed_even_without_label(self):
        self.put('timetables/mining.json',{'semester':'Fictional semester'})
        data={'version':1,'timetables':[{'branch':'Mining','semester':5,'url':BASE+'timetables/mining.json'}]}
        self.assertEqual(clean_catalog(self.root,data)['timetables'],[])
    def test_path_traversal_rejected(self):
        with self.assertRaises(ValueError): clean_catalog(self.root,{'version':1,'timetables':[{'branch':'Mining','semester':5,'url':BASE+'timetables/../mining.json'}]})
    def test_asset_must_match_version(self):
        value,_=report_release(self.report(),'QA')
        value['release']['version']='1.9.0'
        with self.assertRaises(ValueError): validate_manifest(value)
    def test_null_release_vs_missing(self):
        validate_manifest(self.empty)
        with self.assertRaises(ValueError): validate_manifest({'schema':1})
    def test_report_and_monotonic_build(self):
        result,_=report_release(self.report(),'QA')
        self.assertEqual(next_manifest(self.empty,result),result)
        self.assertEqual(next_manifest(result,result),result)
        with self.assertRaises(ValueError): next_manifest(result,self.empty)
        with self.assertRaises(ValueError): next_manifest(result,{'schema':1,'release':dict(result['release'],build=16)})
    def test_qa_baseline_cannot_be_advertised(self):
        with self.assertRaises(ValueError): report_release(self.report(qaOnly=True),'QA')
    def test_corrupt_local_apk_rejected(self):
        r=self.report()
        (self.root/'AttendX.apk').write_bytes(b'x')
        with self.assertRaises(ValueError): report_release(r,'QA')
    def test_wrong_remote_asset_rejected(self):
        import io
        result,report=report_release(self.report(),'QA')
        class Response(io.BytesIO):
            status=200
            url='https://release-assets.githubusercontent.com/example'
        with patch('publication.urlopen',return_value=Response(b'x')):
            with self.assertRaises(ValueError): verify_download(result['release']['url'],report)
        with patch('publication.urlopen',return_value=Response((self.root/'AttendX.apk').read_bytes())):
            verify_download(result['release']['url'],report)
    def test_backup_order_independence_and_changed_attendance(self):
        data={'format':'attendx-backup','version':3,**{k:[] for k in KEYS}}
        data['lectures']=[{'id':1,'status':'present'},{'id':2,'status':'absent'}]
        a=read_backup(self.put('before.json',data))
        data['lectures'].reverse()
        b=read_backup(self.put('after.json',data))
        self.assertEqual(compare(a,b),[])
        data['lectures'][0]['status']='present'
        b=read_backup(self.put('after.json',data))
        self.assertEqual(compare(a,b),['lectures'])

if __name__=='__main__': unittest.main()
