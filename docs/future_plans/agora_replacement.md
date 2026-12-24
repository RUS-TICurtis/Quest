For a Flutter application, LiveKit is the strongest overall alternative to Agora because it avoids vendor lock-in with standard WebRTC, offers an official livekit_client Flutter SDK, and cuts per-minute costs dramatically compared to Agora's resolution-tier billing. [1] (https://fluttergems.dev/real-time-communication/), [2] (https://www.forasoft.com/blog/article/agora-io-alternative)
Depending on whether you want a managed service, prebuilt UI kits, or zero per-minute fees, here are the top alternatives to consider:

Best Overall & Cost-Effective (Open-Source + Managed)

LiveKit• Why choose it: Built on standard WebRTC with an active official livekit_client package on pub.dev, letting you switch between LiveKit Cloud and self-hosting without rewriting your Flutter app.
• Pricing: LiveKit Cloud runs around $0.0004–$0.0005 per participant-minute plus bandwidth (roughly 8x–10x cheaper than Agora HD), or $0 in usage fees if you self-host the open-source Go server. [1] (https://www.forasoft.com/blog/article/agora-io-alternative), [2] (https://fluttergems.dev/real-time-communication/)

Best Fully Managed Alternatives (Drop-In SDKs)

• Stream Video (GetStream)
	• Why choose it: Offers an open-source stream_video_flutter SDK with prebuilt call UI components, CallKit/background audio handling, and active maintainers. Several developers on Reddit r/FlutterDev noted migrating from Agora to GetStream for reliable daily production traffic and responsive Flutter support.
	• Best for: Apps needing fast UI integration alongside chat or activity feeds. [1] (https://www.reddit.com/r/FlutterDev/comments/1jprtrz/agora_vs_100ms_for_11_video_chat_which_one_to/), [2] (https://fluttergems.dev/real-time-communication/)
• ZEGOCLOUD
	• Why choose it: Closest direct drop-in replacement for Agora with a similar architecture, global routing, and zego_uikit_prebuilt_call widgets that get 1:1 or group calls running in minutes.
	• Pricing: Includes 10,000 free minutes on signup, with ongoing per-minute rates comparable to Agora (~$0.004/min for HD video). [1] (https://dev.to/tech_tales_daa8a7eab515b3/webrtc-vs-agora-video-sdk-vs-zegocloud-for-video-calling-in-flutter-a-comprehensive-comparison-2494), [2] (https://www.youtube.com/watch?v=oYaqjmjTa1I&t=242), [3] (https://fluttergems.dev/real-time-communication/), [4] (https://www.forasoft.com/blog/article/agora-io-alternative)
• VideoSDK
	• Why choose it: Fully managed SFU, TURN, and recording infrastructure with built-in HLS/RTMP live streaming, real-time transcription, and a dedicated Flutter SDK.
	• Pricing: Lists $0.001/min for audio and $0.004/min for video (with $20 in starter credits), matching Agora's meter while adding easier server-side AI and recording hooks. [1] (https://medium.com/video-sdk/videosdk-vs-agora-vs-twilio-vs-livekit-real-time-communication-apis-for-webrtc-apps-950cae75999f), [2] (https://www.forasoft.com/blog/article/agora-io-alternative)

Best Self-Hosted & Free Alternatives (Zero Usage Fees)

• flutter_webrtc + mediasoup
	• Why choose it: Pairs the low-level flutter_webrtc plugin with a self-hosted Node.js/C++ mediasoup Selective Forwarding Unit (SFU).
	• Trade-off: You pay only for your VPS/cloud server bandwidth and CPU, with zero vendor lock-in, though you must build your own signaling, reconnection logic, and TURN server setup. [1] (https://fluttergems.dev/real-time-communication/), [2] (https://www.forasoft.com/blog/article/agora-io-alternative), [3] (https://dev.to/tech_tales_daa8a7eab515b3/webrtc-vs-agora-video-sdk-vs-zegocloud-for-video-calling-in-flutter-a-comprehensive-comparison-2494)
• Jitsi Meet
	• Why choose it: Provides jitsi_meet_flutter_sdk for embedding full video conferencing rooms quickly, backed by a free, self-hostable open-source stack.
	• Trade-off: Great if you want a ready-made meeting UI, but heavy to customize or strip down for lightweight 1:1 calls or audio-only rooms. [1] (https://stackoverflow.com/questions/77673333/webrtc-server-for-making-a-video-conference-app-in-flutter-that-scales-well), [2] (https://fluttergems.dev/real-time-communication/)

Quick Comparison


Platform	Hosting Model	Flutter SDK Quality	Pricing Model	Best Fit
LiveKit	Managed Cloud or Self-Hosted	Official, modern, modular	~$0.0004–$0.0005/min (Cloud) or Free (Self-hosted)	Best balance of cost, control, and WebRTC freedom
GetStream	Managed Cloud	Official + Prebuilt UI	Tiered MAU + participant minutes	Fast UI rollout with chat/social features
ZEGOCLOUD	Managed Cloud	Official + Prebuilt UIKits	10k free mins, then ~$0.004/min	Fastest Agora-like drop-in replacement
VideoSDK	Managed Cloud	Official SDK	$0.001/min audio, $0.004/min video	Live streaming, recording, and transcription
mediasoup	Self-Hosted Only	Raw flutter_webrtc	Server/VPS costs only	Maximum scale with zero per-minute fees

If you share a bit more about your setup, I can narrow this down to a specific pick and integration path:
• Use case (1:1 voice/video calls, group rooms, or interactive live streaming)
• Backend stack (e.g., Supabase, Firebase, Node.js, or custom server for token generation)
• Priority (lowest cost at scale vs. fastest prebuilt UI setup)



For the smallest possible app size, flutter_webrtc paired with LiveKit (livekit_client) or a self-hosted SFU (like mediasoup) is the lightest production-ready option, adding roughly 10–14 MB per CPU architecture, compared to 30–45+ MB per architecture for full proprietary engines like Agora or ZEGOCLOUD.
However, before ripping out Agora, make sure the bloat isn't coming from fat APK packaging or unused native extensions, which routinely inflate any RTC SDK by 3x.

1. Why RTC SDKs Bloat Flutter Apps (Check This First)

• Fat APKs bundle 3+ CPU architectures. By default, flutter build apk --release packs arm64-v8a, armeabi-v7a, and x86_64 into one file. Because native C++ WebRTC/RTC .so binaries are huge, a 13 MB library immediately becomes 40–60 MB in a universal APK.
	• Fix: Always measure real user download size using flutter build apk --split-per-abi or flutter build appbundle. [1] (https://github.com/flutter-webrtc/flutter-webrtc/issues/535), [2] (https://medium.com/@farhansadikgalib/flutter-app-size-optimization-how-to-reduce-apk-and-ipa-size-by-ai-c16c07b26272), [3] (https://www.appsonair.com/blogs/reducing-flutter-app-size-effectively)
• Proprietary SDKs bundle extra C++ plugins. Agora ships optional native extensions by default—such as FFmpeg (libagora_ffmpeg_extension.so), AI noise suppression, beauty filters, and screen-sharing binaries—even if you only make basic voice or video calls. [1] (https://docs.agora.io/en/realtime-media/rtc/build/optimize-and-operate/app-size-optimization)

2. App Size Comparison (Per Architecture / arm64-v8a)


SDK / Stack	Typical Size Added (arm64-v8a)	Why It's This Size
Pure flutter_webrtc (with mediasoup / custom)	~10–12 MB	Bundles only Google's core libjingle_peerconnection_so.so with zero extra vendor wrappers.
LiveKit (livekit_client)	~12–15 MB	Built directly on top of flutter_webrtc; adds only lightweight Dart signaling/room logic.
100ms (hmssdk_flutter Core)	~15 MB	Modular native WebRTC build; keeps virtual background (~15 MB extra) as a separate optional package.
Stream Video (stream_video_flutter)	~15–20 MB	Built on WebRTC, though prebuilt UI dependencies add a few megabytes on top of core WebRTC.
Agora (agora_rtc_engine)	~25–43 MB (untrimmed)	Custom C++ media engine + bundled .so extensions (FFmpeg, beauty, denoising, etc.).
ZEGOCLOUD (zego_express_engine)	~25–40+ MB	Similar to Agora; proprietary C++ engine + heavy UIKit/signaling plugin layers if using prebuilt kits.

2. App Size Comparison (Per Architecture / arm64-v8a)Export to Sheets

3. How to Pick for the Smallest App Size

• Avoid proprietary C++ engines: Proprietary SDKs (Agora, ZEGOCLOUD, Tencent TRTC) ship their own custom media engines, codecs, and effects pipelines, which always weigh more than standard WebRTC.
• Choose a thin wrapper over flutter_webrtc: SDKs like LiveKit or 100ms Core reuse standard WebRTC binaries (libwebrtc) without stacking proprietary C++ media libraries on top. [1] (https://pub.dev/packages/livekit_client), [2] (https://github.com/flutter-webrtc/flutter-webrtc/issues/535), [3] (https://www.100ms.live/docs/flutter/v2/how-to-guides/install-the-sdk/size)
• Skip Prebuilt UI Kits: Packages like agora_uikit or zego_uikit_prebuilt_call pull in extra icons, Lottie animations, and signaling plugins. Building a simple custom call screen in Flutter keeps Dart/asset overhead near zero. [1] (https://stackoverflow.com/questions/76865076/how-to-reduce-flutter-app-apk-size-when-using-agora-rtc-engine-and-agora-uikit), [2] (https://medium.com/@ambikadulal16/zegocloud-sdk-in-my-flutter-app-for-real-time-video-call-and-voice-call-features-e3900b315ed8)
• Strip unused native .so files (if staying on Agora): Per the Agora App Size Optimization Docs, you can exclude unused *extension.so libraries (like FFmpeg and beauty filters) via Gradle or packagingOptions in build.gradle to cut Agora's footprint roughly in half. [1] (https://github.com/AgoraIO-Extensions/Agora-Flutter-SDK/issues/340), [2] (https://docs.agora.io/en/realtime-media/rtc/build/optimize-and-operate/app-size-optimization)

My Recommendation

If you want to switch SDKs to keep your app as lean as possible without building a WebRTC backend from scratch, go with livekit_client. You get standard WebRTC binary sizes (~12–14 MB on arm64-v8a), full control over a lightweight custom Flutter UI, and no bundled FFmpeg/filter bloat. [1] (https://pub.dev/packages/livekit_client)
If you'd like to pinpoint what's eating your space right now, share:
• Your current APK/AAB size (and whether you built with --split-per-abi)
• Whether you need audio-only, 1:1 video, or group video
I can give you exact build.gradle stripping rules or a minimal livekit_client setup.




Soo- We go with livekit