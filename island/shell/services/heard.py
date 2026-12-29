"""Can a browser still be heard? (services/Media.qml asks after a tab pauses.)

  heard.py <desktop entry>     e.g. zen, org.mozilla.firefox

Exits 0 as soon as one of the app's audio streams has played steadily for a
moment, 1 if none does within about 15 s. A stream merely being open proves
nothing: browsers keep silent ones running for muted videos. Only the loudness
is looked at, nothing is kept.
"""
import array
import json
import subprocess
import sys
import time

ROUNDS = 8
SECONDS = 1.6
RATE = 8000
CHUNK = RATE // 2       # half a second
LOUD = 30               # peak, out of 32767


def streams(entry):
    out = subprocess.run(["pactl", "-f", "json", "list", "sink-inputs"], capture_output=True).stdout
    for s in json.loads(out.decode(errors="replace") or "[]"):
        p = s.get("properties", {})
        names = (p.get("application.name", ""), p.get("application.process.binary", ""))
        if not s.get("corked") and any(n and n.lower() in entry for n in names):
            yield s["index"]


def steady(data):
    pcm = array.array("h", data[:len(data) // 2 * 2])
    chunks = [pcm[i:i + CHUNK] for i in range(0, len(pcm) - CHUNK + 1, CHUNK)]
    return len(chunks) >= 2 and all(max(c) > LOUD or min(c) < -LOUD for c in chunks)


def main():
    entry = sys.argv[1].lower()
    for _ in range(ROUNDS):
        # "monitor" in the name keeps it out of the microphone indicator
        recs = [subprocess.Popen(["parec", f"--monitor-stream={i}", "--client-name=island-monitor", "--format=s16le",
                                  "--channels=1", f"--rate={RATE}", "--latency-msec=50"],
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) for i in streams(entry)]
        time.sleep(SECONDS)
        for r in recs:
            r.terminate()
        if any([steady(r.communicate()[0]) for r in recs]):
            return 0
    return 1


sys.exit(main())
