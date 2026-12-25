# Sakina roadmap

Spec: `docs/superpowers/specs/2026-12-22-sakina-design.md`

The spec covers many independent subsystems, so it ships as one plan per
phase. Each phase ends in a working, signed build. Plans after Phase 1 are
written when the phase before them is done, against the code as it is then.

| Phase | Plan | NotchAR features covered |
|---|---|---|
| 1 | Foundation + prayer core (`2026-12-22-sakina-phase1-foundation-prayer.md`) | 7 (prayer times), 12 (Hijri only), 14 (adhan alert) |
| 2 | Worship: adhkar, tasbeeh, dhikr reminder, wird, fard/sunnah/Duha marks, custom adhkar (`2026-12-24-sakina-phase2-worship.md`) | 7, 11 (tasbeeh), 15, 21 |
| 3 | Quran radio + verses/lyrics alongside playback | 1, 8 |
| 4 | Notch slot arbiter (priority engine for the closed notch) + productivity: timed tasks + start alert, focus (Pomodoro/timer/stopwatch/goal), habits + charts + streaks, daily history, Today view | 4, 5, 6, 9, 10, 19, 20 |
| 5 | Utilities: clipboard + link cleaning, system monitor, keep-awake, one-tap shortcuts, selective alerts | 11, 14, 17, 18 |
| 6 | Look: island styles, 11 clock styles, companion, YouTube panel | 2, 3, 12, 22 |
| 7 | Lock screen: extend upstream's SkyLightWindow lock-screen support to radio, timer, headphones, charging | 13 |
| 8 | Release 1.0 (`2026-12-24-sakina-phase8-release.md`): "adhan respects Focus" (after checking the INFocusStatusCenter entitlement), Arabic/English pass, performance budget, Homebrew cask, religious-content review by the user | — |

Feature 16 (files + AirDrop) already exists upstream.
