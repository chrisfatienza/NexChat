import importlib.util,unittest,tempfile,shutil,xml.etree.ElementTree as ET,plistlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('configure',ROOT/'tools/configure_platforms.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class ConfigurationTests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup);self.root=Path(self.tmp.name)
  for n in ('android','macos','windows','platform'):
   shutil.copytree(ROOT/n,self.root/n,ignore=shutil.ignore_patterns('.gradle','local.properties','key.properties','ephemeral','Flutter-Generated.xcconfig'))
 def test_permission_configuration_is_repeatable(self):
  m.configure(self.root);before={str(p.relative_to(self.root)):p.read_bytes() for p in self.root.rglob('*') if p.is_file()};m.configure(self.root);after={str(p.relative_to(self.root)):p.read_bytes() for p in self.root.rglob('*') if p.is_file()};self.assertEqual(before,after)
 def test_android_export_and_capture_permissions(self):
  m.configure(self.root);r=ET.parse(self.root/'android/app/src/main/AndroidManifest.xml').getroot();app=r.find('application');self.assertEqual(app.get(m.attr('usesCleartextTraffic')),'false');service=next(n for n in app.findall('service') if n.get(m.attr('name'))=='.CaptureService');self.assertEqual(service.get(m.attr('exported')),'false');self.assertEqual(service.get(m.attr('foregroundServiceType')),'mediaProjection|microphone')
 def test_macos_network_client_entitlement(self):
  m.configure(self.root)
  for n in ('DebugProfile.entitlements','Release.entitlements'):
   with (self.root/'macos/Runner'/n).open('rb') as f:p=plistlib.load(f)
   self.assertTrue(p['com.apple.security.network.client']);self.assertTrue(p['com.apple.security.device.audio-input'])
if __name__=='__main__':unittest.main()
