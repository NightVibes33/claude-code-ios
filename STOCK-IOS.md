# Stock iOS experimental port

This branch preserves the original DEB and its exact Claude Code 2.1.19 CLI. It does not use ClaudeStand. The original Node executable cannot be linked into UIKit, so the experimental build uses the NodeMobile iOS framework, release 18.20.4, as an explicit external runtime dependency. This is not the original Node executable.

The unsigned IPA build uses the original CLI and supporting JavaScript, native UIKit interface, API key storage in Keychain, user-selected file import, a sandbox workspace exposed through Files, and a single in-process Node launch. Desktop native modules are omitted. Use the Runtime test first, then terminate/reopen the app and try Run prompt. The runtime test checks Node only; the CLI may fail because of unavailable native modules, JITless WebAssembly limitations, unsupported subprocesses, or terminal assumptions. This is a one-shot print-mode interface, not a full interactive terminal. OAuth, Bash and ripgrep are not implemented. Node 18 is legacy and should not be treated as a production security baseline. The release asset is version pinned but its upstream checksum is not published in release metadata; review provenance before distributing.

Neither worse_query nor Airlift is included. Their source and verified compatibility were not established in this repository; normal Files access does not emulate either component. No sandbox escape, jailbreak or extra entitlements are claimed.

Build success establishes packaging, not actual CLI execution or SideStore signing compatibility. Test on a physical device before claiming iOS 27.0.1 support. Do not enter an API key into untrusted builds. The original CLI remains proprietary; respect its licensing and distribution terms.
