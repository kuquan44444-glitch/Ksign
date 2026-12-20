from pathlib import Path
import json, plistlib, struct, subprocess
root=Path(__file__).resolve().parents[1]
read=lambda p:(root/p).read_text(encoding='utf-8')
project=read('Ksign.xcodeproj/project.pbxproj')
assert project.count('INFOPLIST_KEY_CFBundleDisplayName = Ksign;') == 2
assert project.count('PRODUCT_BUNDLE_IDENTIFIER = ua.pp.khoipa.sign;') == 2
assert project.count('ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;') == 2
rel=project.split('3379C1CF2DA869A3004372DA /* Release */ = {',1)[1].split('name = Release;',1)[0]
assert 'CODE_SIGN_ENTITLEMENTS' not in rel
pl=plistlib.loads((root/'Ksign/Resources/Info.plist').read_bytes())
assert pl['CFBundleURLTypes'][0]['CFBundleURLSchemes']==['khoipa-sign']
assert any(x.get('UTTypeIdentifier')=='nya.asami.ksign.cert' for x in pl['UTExportedTypeDeclarations'])
assert 'url.scheme == "khoipa-sign"' in read('Ksign/FeatherApp.swift')
support=read('Ksign/Views/Settings/KhoIPASupportSection.swift')
for url in ('https://khoipa.pp.ua/','https://t.me/khoipaviet_bot'):
    assert url in support
assert 'KhoIPASupportSection(heading: true)' in read('Ksign/Views/Settings/SettingsView.swift')
about=read('Ksign/Views/Settings/About/AboutNyaView.swift')
assert all(s in about for s in ('KhoIPASupportSection(heading: false)', "What's New", 'Source code & license'))
credits=read('Ksign/Views/Settings/About/AboutView.swift')
assert all(s in credits for s in ('Nyasami','Feather','GNU GPL v3.0','tree/khoipa-sign-semi-local'))
assert 'github.com/sponsors/' not in about + credits
strings=json.loads(read('Ksign/Resources/Localizable.xcstrings'))['strings']
for k in ('Kho IPA website','Kho IPA on Telegram',"What's New",'Source code & license'):
    assert 'vi' in strings[k]['localizations']
folder=root/'Ksign/Resources/Assets.xcassets/AppIcon.appiconset'
icons=[x['filename'] for x in json.loads((folder/'Contents.json').read_text())['images'] if x.get('filename')]
assert icons==['KhoIPASign.png']
for f in ('Ksign-default.png',icons[0]):
    d=(folder/f).read_bytes()
    assert d[:8]==b'\x89PNG\r\n\x1a\n'
    assert struct.unpack('>II',d[16:24])==(1024,1024)
assert 'publishing:' not in read('codemagic.yaml') and 'triggering:' not in read('codemagic.yaml')
assert "LicensePlistBuildTool" not in project and "Copy Acknowledgements" not in project
assert "skipPackagePluginValidation" not in (read("codemagic.yaml")+read("branding/build-template.sh"))
print('PASS: 1024px original and branded AppIcon, localized screens, app identity, release signing configuration, and manual-only workflows')
