# Foundation

Addons every blueprint uses. Each lives in `addons/<id>` with its tests in
`addons/<id>/tests` and its contract in `contracts/behavior/<id>.md`.

| Addon | Purpose | Status |
| --- | --- | --- |
| kernel | Outcomes, seeded randomness, fixed-tick clock | Implemented |
| testing | Headless test runner, base class and screenshot capture | Implemented |
| data | Reading content files with every problem reported | Implemented |
| save | Versioned save slots with backup, recovery and migration | Implemented |
| modifiers | Changes to named numbers from upgrades, powers and timed effects | Implemented |
| shell | Main menu, pause, settings and results screens | Implemented |
| ui | Shared theme and safe-area insets; components still planned | Partly implemented |
| camera | Orbiting 3D camera, touch and mouse input, ground picking | Implemented |
| feel | Sound, vibration and motion feedback, with a synthesised placeholder sound kit | Implemented |
| look | Shared materials, lighting, ground, water, models, effects and quality tiers | Implemented |
| app | The wiring around a game: launch options, standard settings, saving | Implemented |
