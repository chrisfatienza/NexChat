#!/usr/bin/env python3
"""Build complete preview bundles on the matching host."""
import argparse,os,platform,shutil,subprocess,sys,tarfile,tempfile,zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1];VERSION='0.4.11'
def run(args):subprocess.run(args,cwd=ROOT,env=dict(os.environ,CI='true',BOT='true'),check=True)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--target',required=True,choices=['android','android-tv','windows','linux','macos','ios']);p.add_argument('--release',action='store_true');a=p.parse_args()
 host={'windows':'Windows','linux':'Linux','macos':'Darwin','ios':'Darwin'}
 if a.target in host and platform.system()!=host[a.target]:raise SystemExit('Use the matching development host or CI runner.')
 flutter=shutil.which('flutter')
 if not flutter:raise SystemExit('Flutter 3.50.1 is required on PATH')
 if a.target.startswith('android') and a.release and not (ROOT/'android/key.properties').is_file():raise SystemExit('Production signing keys are not configured; default debug builds are for testing.')
 run([sys.executable,'tools/configure_platforms.py']);run([flutter,'pub','get','--enforce-lockfile']);run([flutter,'analyze']);run([flutter,'test'])
 dist=ROOT/'dist';dist.mkdir(exist_ok=True)
 if a.target.startswith('android'):
  flavor='tv' if a.target=='android-tv' else 'mobile';mode='release' if a.release else 'debug';cmd=[flutter,'build','apk','--flavor',flavor,'--'+mode,'--split-per-abi']
  if flavor=='tv':cmd+=['--dart-define=NEXCHAT_TV=true']
  run(cmd);outputs=list((ROOT/'build/app/outputs/flutter-apk').glob('app-*-'+flavor+'-'+mode+'.apk'))
  if not outputs:raise SystemExit('Expected APK outputs missing')
  for f in outputs:shutil.copy2(f,dist/('NexChat-'+VERSION+'-'+f.name.removeprefix('app-')))
 elif a.target=='ios':
  run([flutter,'build','ios','--release','--no-codesign']);run(['ditto','-c','-k','--sequesterRsrc','--keepParent',str(ROOT/'build/ios/iphoneos/Runner.app'),str(dist/('NexChat-'+VERSION+'-iPhone-iPad-UNSIGNED.app.zip'))])
  run([flutter,'build','ios','--simulator','--debug']);run(['ditto','-c','-k','--sequesterRsrc','--keepParent',str(ROOT/'build/ios/iphonesimulator/Runner.app'),str(dist/('NexChat-'+VERSION+'-iOS-SIMULATOR.app.zip'))])
 elif a.target=='macos':
  run([flutter,'build','macos','--release']);app=ROOT/'build/macos/Build/Products/Release/NexChat.app';run(['ditto','-c','-k','--sequesterRsrc','--keepParent',str(app),str(dist/('NexChat-'+VERSION+'-macOS-UNNOTARIZED.zip'))])
  with tempfile.TemporaryDirectory() as d:
   stage=Path(d);shutil.copytree(app,stage/'NexChat.app',symlinks=True);(stage/'Applications').symlink_to('/Applications');run(['hdiutil','create','-volname','NexChat','-srcfolder',str(stage),'-ov','-format','UDZO',str(dist/('NexChat-'+VERSION+'-macOS-UNNOTARIZED.dmg'))])
 elif a.target=='windows':
  run([flutter,'build','windows','--release']);source=ROOT/'build/windows/x64/runner/Release'
  with zipfile.ZipFile(dist/('NexChat-'+VERSION+'-Windows-x64-UNSIGNED.zip'),'w',zipfile.ZIP_DEFLATED) as z:
   for f in source.rglob('*'):
    if f.is_file():z.write(f,Path('NexChat')/f.relative_to(source))
  iscc=shutil.which('ISCC') or r'C:\Program Files (x86)\Inno Setup 6\ISCC.exe';run([iscc,str(ROOT/'platform/windows/nexchat.iss')])
 else:
  run([flutter,'build','linux','--release'])
  with tarfile.open(dist/('NexChat-'+VERSION+'-Linux-x64.tar.gz'),'w:gz') as t:t.add(ROOT/'build/linux/x64/release/bundle',arcname='NexChat')
 print('Build outputs:',dist)
if __name__=='__main__':main()
