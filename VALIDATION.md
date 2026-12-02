# Validation 0.4.11

The restored Flutter client uses locked dependency versions and the official verified Flutter 3.50.1 SDK. Static analysis passed and all 21 Flutter tests passed locally, covering account/API isolation, responsive phone/tablet/desktop layouts, device UUIDs and TV D-pad layouts at 720p/1080p and 1,000-person lazy rendering/email search on a 375-pixel phone. Actual platform compilation results are recorded by the matching GitHub jobs. No physical device media/capture tests have been performed.

The full server 0.4.11 was previously verified with 122 isolated unittest cases and browser checks of the TV companion login, receive-only token, audio off initially, D-pad focus, 720p/1080p bounds, companion cancellation preserving the primary call and expired-session content clearing. Browser media signalling was simulated.

Android debug signatures are for preview installation. Apple device archives need owner provisioning and macOS distribution needs signing/notarization. Samsung needs the owner's certificate profile; LG needs Developer Mode and model WebRTC compatibility. Source projects do not certify every device/model/firmware or complete feature parity with the web application.

## Completed platform builds

Native run 46993233047 passed Android, Android TV, Windows, Linux, macOS, iOS and LG webOS jobs. Independent Apple TV run 46993951521 passed. Windows/macOS/LG preview downloads were also retained from successful jobs in native run 46991962076; native application code is unchanged between those successful builds. The later native build-script change corrected Android output filename matching.

Downloaded artifact archives were verified against GitHub-provided SHA-256 digests and ZIP integrity checks. ARM64 phone/TV APK version 0.4.11, minimum API 24, target API 36 and APK signatures were verified. The TV APK has no camera or microphone permissions. The Windows application PE machine is x64. The macOS main executable contains x86_64 and arm64 slices. Apple TV device/simulator bundle IDs, version 0.4.11 and tvOS 17 minimum were inspected. These checks do not certify real media transport, hardware capture or physical device installation.

Samsung Tizen remains a source/signing target: no owner certificate/profile was provided. Apple device archives remain unsigned and macOS remains unnotarized. The Windows package requires Microsoft's VC++ v14 x64 runtime. The live server was observed at 0.4.10; Samsung/LG hosted launchers require deploying full server 0.4.11 for /tv.
