#!/usr/bin/env python3
"""Apply NexChat's native permission settings to Flutter-generated runners."""
import argparse,plistlib,shutil,xml.etree.ElementTree as ET
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
ANDROID='http://schemas.android.com/apk/res/android'
ET.register_namespace('android',ANDROID)
def attr(name):return '{'+ANDROID+'}'+name

def configure(root=ROOT):
    android=root/'android/app/src/main';manifest=android/'AndroidManifest.xml'
    if manifest.exists():
        tree=ET.parse(manifest);top=tree.getroot()
        permissions=['INTERNET','ACCESS_NETWORK_STATE','CAMERA','RECORD_AUDIO','MODIFY_AUDIO_SETTINGS','FOREGROUND_SERVICE','FOREGROUND_SERVICE_MEDIA_PROJECTION','FOREGROUND_SERVICE_MICROPHONE','POST_NOTIFICATIONS','BLUETOOTH_CONNECT']
        for name in permissions:
            full='android.permission.'+name
            if not any(n.get(attr('name'))==full for n in top.findall('uses-permission')):ET.SubElement(top,'uses-permission',{attr('name'):full})
        for name in ['android.hardware.camera','android.hardware.microphone']:
            node=next((n for n in top.findall('uses-feature') if n.get(attr('name'))==name),None)
            if node is None:node=ET.SubElement(top,'uses-feature',{attr('name'):name})
            node.set(attr('required'),'false')
        app=top.find('application');app.set(attr('label'),'NexChat');app.set(attr('usesCleartextTraffic'),'false')
        if not any(n.get(attr('name'))=='.CaptureService' for n in app.findall('service')):
            ET.SubElement(app,'service',{attr('name'):'.CaptureService',attr('exported'):'false',attr('foregroundServiceType'):'mediaProjection|microphone'})
        ET.indent(tree);tree.write(manifest,encoding='utf-8',xml_declaration=True)
        dest=android/'kotlin/co/nexsights/nexchat';dest.mkdir(parents=True,exist_ok=True)
        for name in ['MainActivity.kt','CaptureService.kt']:shutil.copy2(root/'platform/android'/name,dest/name)
        gradle=root/'android/app/build.gradle.kts'
        if gradle.exists():
            s=gradle.read_text().replace('minSdk = flutter.minSdkVersion','minSdk = maxOf(23, flutter.minSdkVersion)')
            # Flutter's development template otherwise signs release builds with the public debug identity.
            if '// NexChat production signing' not in s:
                s=s.replace('android {','''// NexChat production signing: supply secrets only on the build computer.
val nexchatSigning = Properties()
val nexchatSigningFile = rootProject.file("key.properties")
if (nexchatSigningFile.exists()) nexchatSigningFile.inputStream().use { nexchatSigning.load(it) }
android {''',1)
                anchor='    buildTypes {'
                if anchor not in s:raise ValueError('Unsupported Android Gradle template: buildTypes missing')
                s=s.replace(anchor,'''    signingConfigs {
        if (nexchatSigningFile.exists()) {
            create("release") {
                keyAlias = nexchatSigning.getProperty("keyAlias")
                keyPassword = nexchatSigning.getProperty("keyPassword")
                storeFile = file(nexchatSigning.getProperty("storeFile"))
                storePassword = nexchatSigning.getProperty("storePassword")
            }
        }
    }
'''+anchor,1)
                s=s.replace('// TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).','// NexChat application ID.').replace('// TODO: Add your own signing config for the release build.','// Release signing is supplied by the owner.').replace('// Signing with the debug keys for now, so `flutter run --release` works.','// No debug-key fallback for release packages.')
                s=s.replace('signingConfig = signingConfigs.getByName("debug")','signingConfig = if (nexchatSigningFile.exists()) signingConfigs.getByName("release") else null')
            if 'import java.util.Properties' not in s:s='import java.util.Properties\n'+s
            gradle.write_text(s)
    mac=root/'macos/Runner/Info.plist'
    if mac.exists():
        with mac.open('rb') as f:p=plistlib.load(f)
        p.update(CFBundleDisplayName='NexChat',NSCameraUsageDescription='Enable your camera when you choose to publish video in a NexChat meeting.',NSMicrophoneUsageDescription='Enable your microphone when you choose to speak in a NexChat meeting.',NSScreenCaptureUsageDescription='Share a screen or window after you choose a source.',NSAudioCaptureUsageDescription='Share supported device audio only when you enable Share audio.')
        with mac.open('wb') as f:plistlib.dump(p,f)
        for name in ['DebugProfile.entitlements','Release.entitlements']:
            path=mac.parent/name
            with path.open('rb') as f:p=plistlib.load(f)
            p.update({'com.apple.security.network.client':True,'com.apple.security.device.camera':True,'com.apple.security.device.audio-input':True})
            with path.open('wb') as f:plistlib.dump(p,f)
    ios=root/'ios/Runner/Info.plist'
    if ios.exists():
        with ios.open('rb') as f:p=plistlib.load(f)
        p.update(CFBundleDisplayName='NexChat',NSCameraUsageDescription='Enable camera only when you choose to publish meeting video.',NSMicrophoneUsageDescription='Enable microphone only when you choose to speak.',UIBackgroundModes=['audio'])
        with ios.open('wb') as f:plistlib.dump(p,f)
    info=root/'macos/Runner/Configs/AppInfo.xcconfig'
    if info.exists():info.write_text(info.read_text().replace('PRODUCT_NAME = nexchat','PRODUCT_NAME = NexChat'))
    win=root/'windows/runner/main.cpp'
    if win.exists():win.write_text(win.read_text().replace('L"nexchat"','L"NexChat"'))
    rc=root/'windows/runner/Runner.rc'
    if rc.exists():rc.write_text(rc.read_text().replace('"nexchat"','"NexChat"').replace('co.nexsights','NexSightS'))
    print('Configured NexChat Android capture service and macOS permissions.')
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--root',type=Path,default=ROOT);args=parser.parse_args();configure(args.root.resolve())
