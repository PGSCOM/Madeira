# Wine Linux changelog (madeira-linux)

## Not released

### Wine Linux
- **Microphone.** Games on Wine Linux can record from the device's microphone, for voice chat and voice commands. Off by
  default: the Microphone switch in the Session menu and in the game's Controls (`env.MADEIRA_MICROPHONE = 1`), from the
  next launch on. The engine now answers `WSD_AUDIO_OPEN_INPUT` (`WsdServer.m`), which Wine's audio driver already sends.
  It needs a rebuilt `ObeliskCore.framework`; with an older one the switch stays hidden for these games.
  Compiled for iOS and checked on a host only: not built as an IPA and not tested on an iPhone.

## 0.3.1-eac (local, 24 Dec 2026, not published)

camhoc's Madeira 0.3.1 (willfaust/Madeira `v0.3.1`, build 234) with our Wine Linux route of 0.2.216 carried over.
Thanks to camhoc for the 0.3.0 changelog mention.

Tested on iPhone 18 Pro Max (24 Dec 2026) with Rocket League and Easy Anti-Cheat, unmodified, in Linux mode, on a fresh
Linux prefix: window at 5 s, render swapchain at 33 s, "Press Start" screen at 53 s; 129 to 131 FPS at most; the 60
and 90 FPS limits hold steady, the 120 limit still has small drops (as on the Mac). Not tested on other iPhones.

### Wine Linux
- **Voile v26.3.0-28**, the runtime pin of 0.2.216 (0.3.1 itself pinned v26.3.0-25). An installed older runtime
  is updated in place from Settings › Runtimes › Wine Linux › Update; then Reset Linux prefix.
- Engine of 0.2.216, unchanged: voile-lkd ab14bb1, FEX ea5cd56, Neptune 852de35, DXMT d4002d6
  (`obelisk/SOURCES.md`, `obelisk/patches/2026-12-24/apply-ab14bb1.sh`).
- Own Linux Wine of the runtime (`/opt/wine`, WoW64) and `linux/guest` at `/opt/obelisk`.
- FEX code cache (Off by default) and engine profiling switch; metrics CSV and memory guard.
- Kept from camhoc's 0.3.x: per-game RAM budget (`env.MADEIRA_LINUX_RAM_BUDGET`), profile trace,
  automatic fallback to Wine iOS, and his Wine Linux texts.

### Madeira
- Touch controls: steering wheel and sliding between buttons, merged with camhoc's 8-way D-pad, Latch and
  minimum hold (Latch and minimum hold do not apply to the wheel).
- Four-finger game menu (four fingers within 0.5 s, even on a control or while sliding).
- Performance overlay: donor, swap and total memory in Wine Linux sessions too, with camhoc's "SWAP A/S" option.
- Steam Big Picture: menu beside +, and a Wine Linux test entry.

## 0.2.216 (local build 217, 19 Dec 2026, not published)

camhoc's Madeira Nightly 0.2.216 (test/build-216) with our Wine Linux of 0.2.189 merged in (Voile runtime
route, FEX code cache setting, four-finger menu, touch steering wheel and sliding between buttons,
memory overlay). The engine moves to Voile v26.3.0-28: voile-lkd ab14bb1 (fewer locks for ntsync and
futexes, #32), FEX ea5cd56 (FEX-Emu main merged), Neptune 852de35 (ring without a lock) and DXMT d4002d6.
The runtime pin is v26.3.0-28: an installed -27 runtime has to be updated in Settings › Runtimes.
Not yet tested on an iPhone.

## 0.2.189 (local build, 8 Dec 2026, not published)

camhoc's Madeira Nightly 0.2.189 (test/wine-1212) with Wine Linux merged in. Not yet tested on an iPhone.

### Wine Linux
- **Voile v26.3.0-27.** The runtime pin moves to Zagrios's v26.3.0-27 (Xbox PC games, frame-latency cap, large
  texture uploads, video fixes). The engine's Neptune render server is rebuilt from the Neptune of -27; LKD and FEX
  are unchanged. After installing, use Settings › Runtimes › Wine Linux › Update, then Reset Linux prefix.
- The runtime feed can no longer take the runtime back below the pinned release.
- FEX code cache (Off by default) and engine profiling, from the 0.2.184/0.2.185 measurement builds.

## 0.2.183-eac (5 Dec 2026)

Tested on iPhone 18 Pro Max (iOS 27.2) with Rocket League and Easy Anti-Cheat, unmodified, in Linux mode, on a fresh
Linux prefix: menu in about 62 to 70 s, 120 FPS stable in the menu (peaks around 300 without the performance overlay),
60 FPS in Free Play. Not tested on other iPhones with this build.

The IPA was rebuilt on 8 Dec 2026 without the builder's personal build paths (home folder, volume name); same code.

### Wine Linux
- **Voile v26.3.0-26.** The runtime pin moves to Zagrios's v26.3.0-26. Madeira now keeps the release's own Linux Wine
  (`linux/wine`) and uses it as `/opt/wine`: it has the 32-bit Windows DLLs, so 32-bit programs start (WoW64), and its
  Neptune client matches the runtime's guest DLLs. `linux/guest` is mounted as `/opt/obelisk`.
- **Update the runtime in place.** Settings › Runtimes › Wine Linux shows "Update to Voile …" when the installed runtime
  is not the one this build works with. The new runtime is unpacked next to the old one, which is replaced only once the
  new one is complete. Game prefixes are kept. After the update, use Reset Linux prefix in the game's details.
- **SideStore installs** (MrBouza, #1): the guest files hold no symbolic links any more; a re-signer used to turn
  `wine/bin/wine` into a text file and every Wine Linux game stopped before its first window.

### Engine (Obelisk on voile-lkd)
- FEX moves to Zagrios's `2a17283` (FEXCore merged with FEX-Emu main, FS/GS selectors in 64-bit mode, spill slots freed
  at a system call), with the iOS JIT arena, recycling, single-process mode and slices carried over.
- voile-lkd moves to `6748f96`: up to 1,048,576 mappings per process, cheaper `getrusage(RUSAGE_THREAD)`, System V
  semaphores, exit hooks at a group exit, an ntsync fix, `int $0x80 set_thread_area` for Wine's WoW64, RF in fault
  frames.
- iOS fixes: LKD made shared records and eventfd regions with `shm_open`, which the app sandbox refuses: they are now an
  unlinked file in the app's temporary folder (this is what broke WoW64). RAM budget and path cache kept.
- Neptune render server `265be8af` (a queue wait is woken by its Signal instead of polling; a fence may wait more than
  30 s before device lost), DXMT `dxgi.maxFrameLatency`, Metal shader cache path, fullscreen size.
- The iOS display server handles `WINDOW_FULLSCREEN`.

### Madeira
- Touch controls: on-screen steering wheel drawn as one piece; slide a finger between controller buttons
  (`env.MADEIRA_PAD_SLIDE = 0` turns it off); optional four-finger gesture for the game menu.
- Performance overlay: donated memory, swap and total memory in Wine Linux sessions.
- Steam Big Picture menu beside + (0.2.182).
- 0.2.183 measurement build: Wine Linux metrics CSV at 1 Hz and a memory guard (Settings › Runtimes › Wine Linux).

### Sources
Every binary of this release can be rebuilt from public upstream commits and the patches in `obelisk/`
(see `obelisk/SOURCES.md`).
