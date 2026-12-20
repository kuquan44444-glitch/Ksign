import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
import zipfile
from generate_acknowledgements import write_notices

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

    def test_pilot_activation_is_not_packaged(self):
        self.generate()
        self.assertEqual(self.fake_ipa().returncode, 0)
        source = self.root / "check.ipa"
        with zipfile.ZipFile(source, "a") as archive:
            archive.writestr("Payload/Ksign.app/KhoIPAPrivatePilot.json", b"{}")
        result = subprocess.run([sys.executable, str(HERE / "verify_ipa.py"), str(source)],
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("private pilot activation", result.stderr)

    def test_semilocal_build_keeps_upstream_install_path(self):
        repo = HERE.parent
        def read(path):
            return (repo / path).read_text(encoding="utf-8")
        startup = read("Ksign/FeatherApp.swift")
        self.assertIn("ServerInstaller.setServerMethod(1)", startup)
        self.assertNotIn("backloop.dev", startup + read("makefile"))
        server = "Ksign/Backend/Server/"
        compute = read(server + "ServerInstaller+Compute.swift")
        self.assertIn("https://api.palera.in/genPlist?", compute)
        self.assertIn(r"fetchurl=\(self.payloadEndpoint.absoluteString)", compute)
        self.assertIn("at: packageUrl.path", read(server + "ServerInstaller.swift"))
        self.assertFalse((repo / "ota-pilot").exists())
        for name in ("KhoIPAFreeHTTPSInstallView", "KhoIPAPilotAccess"):
            self.assertFalse((repo / f"Ksign/Views/Library/Install/{name}.swift").exists())

    def test_swift_sources_do_not_reference_removed_pilot(self):
        forbidden = ("KhoIPAPilotAccess", "KhoIPAFreeHTTPSInstallView",
                     "KhoIPA.freeHTTPSPilot", "KhoIPA.privatePilotOptOut",
                     "Nạp tệp kích hoạt cài qua HTTPS")
        project = HERE.parent / "Ksign"
        leftovers = []
        for path in sorted(project.rglob("*.swift")):
            source = path.read_text(encoding="utf-8")
            leftovers.extend((str(path.relative_to(project)), symbol)
                             for symbol in forbidden if symbol in source)
        self.assertEqual(leftovers, [])

    def test_compression_picker_and_zip_use_the_same_values(self):
        project = HERE.parent / "Ksign"
        archive = (project / "Utilities/Handlers/ArchiveHandler.swift").read_text()
        picker = (project / "Views/Settings/Archive & Extraction/ArchiveView.swift").read_text()
        self.assertIn('ZipCompression.DefaultCompression.rawValue', picker)
        self.assertIn('tag(level.rawValue)', picker)
        self.assertIn('ZipCompression(rawValue: rawValue)', archive)
        self.assertIn('return .DefaultCompression', archive)
        self.assertNotIn('ZipCompression.allCases[', archive)
        cases = (project / "Extensions/ZipCompression+cases.swift").read_text()
        self.assertIn('case .BestSpeed: return "Speed"', cases)

    def test_sign_prepares_and_install_reuses_the_completed_archive(self):
        project = HERE.parent / "Ksign"
        archive = (project / "Utilities/Handlers/ArchiveHandler.swift").read_text()
        sign = (project / "Utilities/Handlers/SigningHandler.swift").read_text()
        install = (project / "Views/Library/Install/InstallPreviewView.swift").read_text()
        bulk = (project / "Views/Library/Install/BulkInstallProgressView.swift").read_text()
        self.assertLess(sign.index("try await self.move()"), sign.index("try await ArchiveHandler.prepareSignedApp"))
        self.assertLess(sign.index("try await ArchiveHandler.prepareSignedApp"), sign.index("try await self.addToDatabase()"))
        self.assertLess(archive.index("try await Zip.zipFiles(paths: [payload]"), archive.index("files.moveItem(at: zip, to: output)"))
        lookup = archive.split("func packageForInstall()", 1)[1]
        self.assertLess(lookup.index("return prepared"), lookup.index("return try await archive()"))
        for source in (install, bulk):
            self.assertIn("handler.packageForInstall()", source)
        self.assertIn("if sharing {", install)

    def test_install_handoff_has_no_safari_sheet(self):
        project = HERE.parent / "Ksign"
        folder = project / "Views/Library/Install"
        for name in ("InstallPreviewView.swift", "BulkInstallProgressView.swift"):
            source = (folder / name).read_text()
            self.assertNotIn("SafariRepresentableView", source)
            self.assertIn("installer.openInstallLink()", source)
        server = (project / "Backend/Server/ServerInstaller.swift").read_text()
        self.assertIn('iTunesLinkExternal : iTunesLink', server)
        self.assertIn('url.scheme == "itms-services"', server)
        self.assertIn("UIApplication.shared.open(url, options: [:])", server)
        self.assertIn("req.fileio.streamFile", server)

    def test_unexpected_dependency_change_fails_closed(self):
        self.pin['state']['revision']='b'*40
        self.current.write_text(json.dumps({'pins':[self.pin]}),encoding='utf-8')
        with self.assertRaisesRegex(ValueError,'Unexpected Swift dependency change'):
            self.generate()


if __name__=='__main__':
    unittest.main()
