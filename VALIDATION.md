# Validation 0.4.11

The restored Flutter client uses locked dependency versions and the official verified Flutter 3.50.1 SDK. Static analysis passed and all 21 Flutter tests passed locally, covering account/API isolation, responsive phone/tablet/desktop layouts, device UUIDs and TV D-pad layouts at 720p/1080p and 1,000-person lazy rendering/email search on a 375-pixel phone. Actual platform compilation results are recorded by the matching GitHub jobs. No physical device media/capture tests have been performed.

The full server 0.4.11 was previously verified with 122 isolated unittest cases and browser checks of the TV companion login, receive-only token, audio off initially, D-pad focus, 720p/1080p bounds, companion cancellation preserving the primary call and expired-session content clearing. Browser media signalling was simulated.

Android debug signatures are for preview installation. Apple device archives need owner provisioning and macOS distribution needs signing/notarization. Samsung needs the owner's certificate profile; LG needs Developer Mode and model WebRTC compatibility. Source projects do not certify every device/model/firmware or complete feature parity with the web application.
