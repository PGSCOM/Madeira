#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Madeira Converter Exception: see LICENSE-EXCEPTION.md
"""env.MADEIRA_MICROPHONE on Wine Linux: the engine records into the ring Wine reads.

mic_store and mic_callback are cut out of the engine's WsdServer.m and run on this host against a reader that follows
wineobeliskaudio.drv's rules. When the microphone opens and closes, and the app's part, are read from the sources."""
from pathlib import Path
import os, plistlib, re, shutil, subprocess, sys, tempfile

root = Path(__file__).resolve().parents[2]
engines = [root / p / "ObeliskHello/App/WsdServer.m" for p in ("obelisk/ios", "obelisk/obelisk-ios/ios")]
bad = 0


def ok(what, cond):
    global bad
    bad += not cond
    print(("PASS " if cond else "FAIL ") + what)


def cut(s, a, b):
    i = s.index(a)
    return s[i:s.index(b, i)]


STUBS = r"""
#include <assert.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef uint32_t UInt32; typedef struct AudioTimeStamp AudioTimeStamp; typedef struct AudioStreamPacketDescription AudioStreamPacketDescription;
typedef struct { void *mAudioData; UInt32 mAudioDataByteSize; } *AudioQueueBufferRef; typedef void *AudioQueueRef;
static int requeued;
static int AudioQueueEnqueueBuffer(AudioQueueRef q, AudioQueueBufferRef b, UInt32 n, void *d) { requeued++; return 0; }
struct wsd_audio_ring { uint64_t write_frames, read_frames, underrun_frames, reserved[5]; };
"""
MAIN = r"""
static void feed(struct wsd_audio_rt *rt, void *d, UInt32 n) {
  struct { void *mAudioData; UInt32 mAudioDataByteSize; } b = { d, n }; mic_callback(rt, NULL, (AudioQueueBufferRef)&b, NULL, 0, NULL);
}
int main(void) {
  struct wsd_audio_ring ring = {0}; int16_t in[441], v = 0; uint64_t want = 0; int i, k;
  struct wsd_audio_rt rt = { .ring = &ring, .ring_frames = 1000, .frame_bytes = 4, .channels = 2, .data = malloc(4000) };
  feed(&rt, in, sizeof in); assert(ring.write_frames == 0 && requeued == 1);   /* stopped: nothing is kept */
  atomic_store(&rt.running, 1);
  for (k = 0; k < 200; k++) {   /* many times round the ring: every sample once, in order, on both channels */
    for (i = 0; i < 441; i++) in[i] = v++;
    feed(&rt, in, sizeof in);
    for (; ring.read_frames < ring.write_frames; ring.read_frames++, want++) {
      int16_t *f = (int16_t *)(rt.data + ring.read_frames % 1000 * 4);
      assert(f[0] == (int16_t)want && f[1] == (int16_t)want);
    }
  }
  assert(want == 200 * 441 && ring.underrun_frames == 0);
  for (k = 0; k < 5; k++) feed(&rt, in, sizeof in);   /* nobody reads: a full ring is never written over */
  assert(ring.write_frames - ring.read_frames == 1000 && ring.underrun_frames == 5 * 441 - 1000 && requeued == 206);
  uint8_t s24[] = {1, 2, 3, 4, 5, 6}, out[6]; memset(&ring, 0, sizeof ring);
  struct wsd_audio_rt one = { .ring = &ring, .ring_frames = 2, .frame_bytes = 3, .channels = 1, .data = out };
  atomic_store(&one.running, 1); feed(&one, s24, 6); assert(!memcmp(out, s24, 6) && ring.write_frames == 2);
  puts("ok"); return 0;
}
"""
for path in engines:
    src, name = path.read_text(encoding="utf-8"), str(path.relative_to(root)).split("/ObeliskHello")[0]
    code = STUBS + cut(src, "struct wsd_audio_rt {", "static OSStatus audio_render") + cut(src, "static void mic_store(", "\n@interface WsdAudio") + MAIN
    with tempfile.TemporaryDirectory() as d:
        Path(d, "t.c").write_text(code, encoding="utf-8")
        subprocess.run([os.environ.get("CC") or shutil.which("cc") or "cc", "-std=gnu11", "-Wall", "-fsanitize=address,undefined",
                        "-fno-sanitize-recover=all", "-o", d + "/t", d + "/t.c"], check=True)
        r = subprocess.run([d + "/t"], env=dict(os.environ, ASAN_OPTIONS="detect_leaks=0"), capture_output=True, text=True, timeout=30)
    ok(f"{name}: every sample arrives once and in order; a full ring is never written over {r.stderr[-600:]}", r.stdout == "ok\n")
    opened = cut(src, "- (void)audioOpen:", "\n}\n")
    ok(f"{name}: switch off or not allowed: refused as before, and its descriptor is closed",
       "if (input && !mic_on()) {" in opened and opened.index("close(fd);") < opened.index("-ENOSYS"))
    ok(f"{name}: the microphone opens at START, not when the game only looks for it", "startInput" not in opened and "if (input) return;" in opened)
    ok(f"{name}: STOP and the end of a stream close it", "[a stopInput]; if (a.unit)" in src and "- (void)teardown {\n  [self stopInput];" in src)
    ok(f"{name}: recording again after a call", "if (audio.input && atomic_load_explicit(&audio.rt->running" in cut(src, "static void resume_audio", "\n}\n"))
    ok(f"{name}: without the switch the audio session is playback, as before",
       "BOOL mic = mic_on() &&" in src and "(mic || [session setCategory:AVAudioSessionCategoryPlayback" in src)

plist = (root / "integration/ObeliskCore/Info.plist.in").read_text()
ok("the framework says whether it records",
   plistlib.loads(plist.replace("@OBELISK_MICROPHONE@", "true").encode())["ObeliskMicrophone"] is True
   and 'REGEX "MADEIRA_MICROPHONE"' in (root / "integration/ObeliskCore/CMakeLists.txt").read_text())
app = root / "app/Madeira"
linux, lib = ((app / f).read_text(encoding="utf-8") for f in ("ObeliskLinux.swift", "Library.swift"))
ok("the switch shows for Wine Linux games only with an engine that records", "if !entry.runsOnWineLinux || ObeliskLinuxSession.recordsMicrophone {" in lib)
start = linux[linux.index("@MainActor func startGame("):]
ok("the engine knows the game's choice before it sets the audio session up", start.index('setenv("MADEIRA_MICROPHONE"') < start.index("loaded.displayStart("))
sys.exit(1 if bad else 0)
