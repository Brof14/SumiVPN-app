# Third-party notices

## flutter_singbox_client

SumiVPN uses the Android implementation and Dart API from
[flutter_singbox_client](https://github.com/amir-zr/flutter_singbox_client),
pinned to commit `c8538b7bd3eca2d8618fc5dae495215cc535a9e4`.

Copyright (C) 2026 Amir Ziari. The upstream pubspec declares GPL-3.0-only.
See [LICENSE](LICENSE).

SumiVPN applies documented, build-time source changes to the pinned plugin
checkout using `tool/patch_flutter_singbox_android.sh` (modified by SumiVPN
on 2026-12-15). The patch updates the Android DNS bridge to the current
sing-box `StringIterator` API, emits the VPN `STOPPING` state immediately
when a disconnect is requested, and explicitly disables unused Tailscale SSH,
platform shell and platform bridge capabilities that are not part of SumiVPN.
The patch script is part of this repository; the upstream Git commit remains
unchanged.

## sing-box

The VPN engine is [sing-box](https://github.com/SagerNet/sing-box), built from
the stable `v1.14.9` tag (commit
`45705f2fd5aaece9b64ee55802b5ec04e658c6a0`) as Android `libbox.aar` by
`tool/build_android_singbox.sh`. The upstream plugin's bundled prerelease AAR
is replaced before app, emulator, and release builds. sing-box is licensed
under GPL-3.0.

## sing-box-for-android

The upstream plugin's Android service lifecycle, network monitor, and
platform integration are based on or inspired by
[sing-box-for-android](https://github.com/SagerNet/sing-box-for-android),
licensed under GPL-3.0.

## SumiVPN

SumiVPN's own application code is distributed under GPL-3.0-only.
The current Sora release repository was consulted only for product-flow
inspiration. No Sora source code or assets are included because its current
license does not permit copying or redistribution.

ByMeVPN-app was reviewed as a reference for Android product conventions.
Its Xray runtime is not included in SumiVPN.
