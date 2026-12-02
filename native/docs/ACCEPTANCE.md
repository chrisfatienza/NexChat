# Device and platform acceptance record

Run on each OS/architecture/firmware combination actually distributed. Mark unsupported combinations explicitly; do not infer universal compatibility from a successful widget test.

| Test | Expected result | Device / firmware | Result |
|---|---|---|---|
| Install / launch | Correct architecture, app identity and package signature | | Not run |
| HTTPS / WSS | Valid certificate chain; incorrect certificates rejected | | Not run |
| Account sign-in | Password absent from URLs/logs; valid account accepted | | Not run |
| Private chat isolation | Nonmember account cannot discover/read the private conversation | | Not run |
| Session reset | Sign-out and a different account reveal no previous private content | | Not run |
| Guest lobby | Guest cannot enter media before host approval | | Not run |
| Host controls | Admit/deny work without exposing employee group chat | | Not run |
| Microphone / camera | Permission prompts, capture, mute/off and release work | | Not run |
| Direct unmute | Only an opted-in participant device responds; revoke blocks commands | | Not run |
| Screen capture | A second physical device sees live capture of selected content | | Not run |
| Screen audio | Track confirmed audible remotely where OS/source permits; absent audio explained | | Not run |
| Stop capture | In-app, notification and OS stop controls end capture | | Not run |
| Rotation / resize | Capture and UI remain legible; no overflow | | Not run |
| Background / lock | Behavior documented; capture does not silently resume without consent | | Not run |
| Network recovery | Fresh token rejoin works; no stuck microphone/camera after leave | | Not run |
| Protected content | OS blocking is preserved and documented | | Not run |
| Leaving / termination | Media tracks and foreground service stop | | Not run |
| Group / meeting deletion | Correct roles only; active calls block deletion | | Not run |

For the Huawei test, record the complete model/region, HarmonyOS/Android compatibility version and security update, not just “SE11”. Pure HarmonyOS NEXT and native iPad capture are outside this release.
