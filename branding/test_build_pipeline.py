import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import time
import unittest
import zipfile
from generate_acknowledgements import write_notices
from make_private_pilot import ORIGIN, RESOURCE, add_activation

HERE=Path(__file__).resolve().parent


class BuildPipelineTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        for name in ('AltSourceKit','NimbleKit','Zsign','IDeviceKit','sources/demo'):
            d=self.root/name; d.mkdir(parents=True)
            (d/'LICENSE').write_text('Copyright — fixture '+name,encoding='utf-8')
        (self.root/'LICENSE').write_text('Upstream KSign fixture',encoding='utf-8')
        self.baseline=self.root/'original.json'
        self.current=self.root/'resolved.json'
        self.pin={'identity':'demo','location':'https://github.com/example/Demo.git',
                  'state':{'revision':'a'*40,'version':'1.0.0'}}
        for f in (self.baseline,self.current):
            f.write_text(json.dumps({'pins':[self.pin]}),encoding='utf-8')
        self.bundle=self.root/'Settings.bundle'

    def generate(self):
        write_notices(self.root,self.baseline,self.current,self.root/'sources',self.bundle)

    def fake_ipa(self, icon=True, notices=True):
        fake=self.root/'check.ipa'; root='Payload/Ksign.app/'
        with zipfile.ZipFile(fake,'w') as z:
            info={'CFBundleDisplayName':'Ksign','CFBundleIdentifier':'ua.pp.khoipa.sign',
                  'CFBundleExecutable':'Ksign','CFBundleSupportedPlatforms':['iPhoneOS'],
                  'CFBundleIcons':{'CFBundlePrimaryIcon':{'CFBundleIconName':'AppIcon'}}}
            z.writestr(root+'Info.plist',plistlib.dumps(info))
            z.writestr(root+'Ksign',b'synthetic-only')
            z.writestr(root+'Assets.car',b'synthetic-only')
            if icon:
                z.writestr(root+'AppIcon60x60@2x.png',b'synthetic-only')
            for f in self.bundle.glob('*.plist'):
                if notices or 'License-006' not in f.name:
                    z.write(f,root+'Settings.bundle/'+f.name)
        return subprocess.run([sys.executable,str(HERE/'verify_ipa.py'),str(fake)],
                              capture_output=True,text=True,encoding='utf-8')

    def test_generated_notices_are_packaged(self):
        self.generate()
        index=plistlib.loads((self.bundle/'KhoIPAAcknowledgements.plist').read_bytes())
        self.assertEqual(len(index['PreferenceSpecifiers']),7)
        self.assertEqual(self.fake_ipa().returncode,0)

    def test_missing_icon_or_notice_fails(self):
        self.generate()
        self.assertIn('No generated AppIcon PNG',self.fake_ipa(icon=False).stderr)
        self.assertIn('Missing acknowledgement child pane',self.fake_ipa(notices=False).stderr)

    def test_private_activation_is_rejected_by_normal_verifier(self):
        self.generate()
        self.assertEqual(self.fake_ipa().returncode, 0)
        source = self.root / "check.ipa"
        target = self.root / "private.ipa"
        config = {"version":1,"origin":ORIGIN,"expiresAt":int(time.time())+120,"uploadCode":"ab"*32}
        add_activation(source, target, json.dumps(config))
        with zipfile.ZipFile(target) as archive:
            self.assertEqual(json.loads(archive.read("Payload/Ksign.app/" + RESOURCE)), config)
            self.assertEqual(archive.read("Payload/Ksign.app/Ksign"), b"synthetic-only")
        plain = subprocess.run([sys.executable,str(HERE/"verify_ipa.py"),str(target)],capture_output=True)
        qualified = subprocess.run([sys.executable,str(HERE/"verify_ipa.py"),"--private-pilot",str(target)],capture_output=True)
        self.assertNotEqual(plain.returncode,0)
        self.assertEqual(qualified.returncode,0)
        self.assertNotIn(config["uploadCode"].encode(), plain.stderr + qualified.stdout)
        with self.assertRaises(ValueError):
            add_activation(target, self.root/"nested.ipa", json.dumps(config))

    def test_private_activation_denies_expired_and_signed(self):
        self.generate()
        self.assertEqual(self.fake_ipa().returncode, 0)
        source = self.root / "check.ipa"
        target = self.root / "private.ipa"
        config = {"version":1,"origin":ORIGIN,"expiresAt":int(time.time())-1,"uploadCode":"ab"*32}
        with self.assertRaisesRegex(ValueError,"expired"):
            add_activation(source, target, json.dumps(config))
        self.assertFalse(target.exists())
        config["expiresAt"] = int(time.time()) + 120
        with zipfile.ZipFile(source,"a") as archive:
            archive.writestr("Payload/Ksign.app/embedded.mobileprovision",b"synthetic")
        with self.assertRaisesRegex(ValueError,"unsigned"):
            add_activation(source, target, json.dumps(config))
        self.assertFalse(target.exists())

    def test_unexpected_dependency_change_fails_closed(self):
        self.pin['state']['revision']='b'*40
        self.current.write_text(json.dumps({'pins':[self.pin]}),encoding='utf-8')
        with self.assertRaisesRegex(ValueError,'Unexpected Swift dependency change'):
            self.generate()


if __name__=='__main__':
    unittest.main()
