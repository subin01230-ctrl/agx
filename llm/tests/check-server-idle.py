"""On-device integration check for the AGX-patched llama-server; uses a separate port."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
from urllib.error import URLError
from urllib.request import Request, urlopen


def check(server, model):
    timeout = 4
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    url = f"http://127.0.0.1:{port}"

    def healthy():
        try:
            with urlopen(url + "/health", timeout=2) as res:
                return json.load(res).get("status") == "ok"
        except (URLError, OSError):
            return False

    def complete(tokens):
        payload = {"prompt": "List numbers in order:", "n_predict": tokens, "ignore_eos": True, "stream": True}
        req = Request(url + "/completion", data=json.dumps(payload).encode(), headers={"Content-Type": "application/json"})
        with urlopen(req, timeout=120) as res:
            for line in res:
                if line.startswith(b"data: ") and line[6:].strip() != b"[DONE]":
                    part = json.loads(line[6:])
                    if part.get("stop"):
                        assert part["tokens_predicted"] == tokens, part.get("tokens_predicted")
                        return
        raise AssertionError("stream ended without its final result")

    with tempfile.TemporaryFile() as log:
        proc = subprocess.Popen([server, "-m", model, "-ngl", "99", "-c", "1024", "-np", "1",
                                 "--host", "127.0.0.1", "--port", str(port), "--sleep-idle-seconds", str(timeout)],
                                env=dict(os.environ, AGX_EXIT_ON_IDLE="1"), stdout=log, stderr=log)
        try:
            deadline = time.monotonic() + 90
            while not healthy():
                if proc.poll() is not None or time.monotonic() > deadline:
                    raise AssertionError("model did not become ready")
                time.sleep(.2)

            started = time.monotonic()
            with ThreadPoolExecutor(max_workers=2) as pool:
                first = pool.submit(complete, 64)
                time.sleep(.2)
                second = pool.submit(complete, 12)
                first.result()
                second.result()
            assert time.monotonic() - started > timeout, "test workload was shorter than the idle limit"
            time.sleep(timeout / 2)
            complete(2)  # A new request during the countdown starts a fresh full window.
            last = time.monotonic()
            # Keep polling just as the app does, including across the idle deadline.
            while healthy():
                if time.monotonic() - last > timeout + 8:
                    raise AssertionError("health checks kept the server alive")
                time.sleep(.15)
            elapsed = time.monotonic() - last
            assert elapsed >= timeout - .35, f"premature exit after {elapsed:.2f}s"
            assert proc.wait(timeout=15) == 0
            log.seek(0)
            assert b"shutting down" in log.read()
            print(f"Long stream and queued request completed; port closed after {elapsed:.2f}s with /health polling.")
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=30)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--server", type=Path, required=True)
    p.add_argument("--model", type=Path, required=True)
    args = p.parse_args()
    check(args.server, args.model)
