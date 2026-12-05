# Notes

Learning notes: what was found while building, why a choice was made, and its
limits. Contracts state promised behavior; notes explain reasoning.

These were written on 2026-11-25, after most of the repository was built, so
they are by subject, not by slice, and hold only what was still certain then.
The first slice's findings are recorded as [decisions](../docs/decisions).

| Note | What it saves you |
| --- | --- |
| [Simulators and emulators](devices.md) | Why the iOS simulator needs iOS 18, and how the Android emulator reaches 60 frames a second |
| [Testing a scene](testing-scenes.md) | Why tests run on the first frame, and the traps in driving a scene by hand |
| [Captures](captures.md) | Why a screenshot sometimes comes out the wrong shape or paused |
| [GDScript and engine traps](traps.md) | Mistakes that cost time here, each with its fix |
| [Laying out for a wide screen](wide-screen.md) | The layout every game ended up with, and why |
| [Balance by simulation](balance.md) | What a suggested player in the rules can and cannot tell you |
| [Translating](translating.md) | What a control translates by itself, what it does not, and who decides which languages a game offers |
| [Releasing](releasing.md) | Where Godot takes a signing key from and where it puts a version |
| [Starting the backend foundation](backend-foundation.md) | Shared failures, public messages versus private causes, and the planned module boundaries |
| [The backend clock leaf](backend-clock.md) | Injectable wall time, manual control, clock movement and deterministic tests |
| [Sharing HTTP failure responses](backend-http.md) | Reusable error responses with transport dependencies kept outside core shared types |
| [Bounded JSON admission](backend-json.md) | Typed request reading with endpoint-owned policy, streaming byte bounds and private rejection causes |
| [Shared path and query admission](backend-parameters.md) | Typed parameter reads, endpoint-owned rules and private input/configuration failures |
| [Server-owned request correlation](backend-request-ids.md) | Fresh request IDs, untrusted inbound headers, injected sources and future logging context |
