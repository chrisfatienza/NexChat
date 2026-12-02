# NexChat Apps 0.4.11

Complete native client source and platform runners for Android phones/tablets, iPhone/iPad, Windows, Linux and macOS, plus Android/Google/Fire TV, Samsung Tizen, LG webOS and native Apple TV projects. Build outputs are previews until validated on the target hardware. No production signing keys are included.

## Build outputs

The root GitHub Actions workflow builds each platform on its matching OS and uploads complete artifacts. Android uses separate mobile and TV flavors and per-ABI debug APKs. Windows produces a full application ZIP and unsigned Inno Setup installer. The x64 Microsoft Visual C++ v14 runtime must be installed on the target system; Microsoft supplies it at https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist/. Linux produces a complete bundle tar.gz. macOS produces an unnotarized app ZIP and DMG. iOS produces unsigned device and simulator app archives. Apple TV produces an ARM64 simulator app for Apple Silicon Macs and an unsigned ARM64 device archive. Apple device installation needs owner provisioning. Samsung WGT packaging needs the owner's Tizen Studio certificate profile. LG IPK installation needs Developer Mode.

Run `python tools/build.py --target android`, `android-tv`, `windows`, `linux`, `macos` or `ios` from `native/` on the appropriate host with Flutter 3.50.1. The workflow installs target tooling and runs static analysis and tests before building. Scripts set CI/BOT to bypass Flutter's optional cloud metadata host detection. Android release signing refuses to proceed without the owner's key.properties. Never commit that file or its keystore.

## Meetings and device continuity

Sign in using the canonical HTTPS server origin, default https://www.nexchat.nexsights.co. The native API rejects credential redirects and pins the configured media hostname. Call devices supports an account/session-bound one-use code, receive-only companion preview and explicit activation on the receiving phone/computer. Camera/microphone start off. Codes expire after three minutes; companion leases require heartbeats. A resume hint stores only meeting ID/time scoped to the origin and account, and admission is checked again after sign-in. Permission and screen-capture grants do not move across devices.

The three-dot call menu contains presenter microphone opt-in, share-audio settings and device actions. Authorized hosts/cohosts/current connected presenters can end the session for everyone with confirmation. Server role and meeting state remain authoritative. The matching complete server release 0.4.11 is supplied separately; it contains the cumulative People/calendar responsive UI changes and the `/tv` portal used by Samsung/LG launchers.

TV is a receive-only companion with D-pad focus and audio off initially. It consumes a meeting participant slot. All TV platforms are project targets, not a guarantee of every model/firmware/codec/camera combination. Android/Google/Fire TV must match APK ABI and OS/WebRTC support. Samsung/LG launch the hosted HTTPS TV page. Apple TV uses a native SwiftUI/LiveKit tvOS 17+ app, not a WebView.

The client retains the prior native chat and meeting features with a web-workspace shortcut for features not exposed natively. No certified parity across web administration, AI or recording features is claimed. Full-device iOS screen broadcast is not included; it requires a ReplayKit extension. Actual media transport, screen/audio capture, handoff, camera and microphone need device acceptance testing.

See BUILD_STATUS.json and VALIDATION.md for actual checks and build outcomes. A workflow or source project is not proof of a compiled installer. No store publishing or live-server deployment has been performed.
