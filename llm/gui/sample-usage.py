"""Read AGX Xavier sensors until the SSH channel closes. Runs on the Jetson."""
import json
import os
import select
import subprocess
import sys
import time
from pathlib import Path

RAILS = {"GPU", "CPU", "SOC", "CV", "VDDRQ", "SYS5V"}


def temperatures():
    sensors = {}
    for zone in Path("/sys/class/thermal").glob("thermal_zone*"):
        try:
            name = (zone / "type").read_text().strip()
        except OSError:
            continue
        if name in ("CPU-therm", "GPU-therm"):
            sensors[name] = zone / "temp"
    return sensors


def temperature(path):
    try:
        return int(path.read_text()) / 1000 if path else None
    except (ValueError, OSError):
        return None


def used_ram_mib():
    try:
        entries = dict(line.split(":", 1) for line in Path("/proc/meminfo").read_text().splitlines())
        return (int(entries["MemTotal"].split()[0]) - int(entries["MemAvailable"].split()[0])) / 1024
    except (OSError, KeyError, IndexError, ValueError):
        return None


def power_channels():
    base = Path("/sys/bus/i2c/drivers/ina3221")
    labels = sorted(base.glob("*-004[01]/hwmon/hwmon*/in[123]_label"))
    paths = []
    for label in labels:
        channel = label.name[2]
        paths.extend([label, label.with_name("in" + channel + "_input"), label.with_name("curr" + channel + "_input")])
    return paths


def rail_watts(paths):
    if len(paths) != 3 * len(RAILS):
        return None
    try:
        if all(os.access(path, os.R_OK) for path in paths):
            values = [path.read_text().strip() for path in paths]
        else:
            # These fixed sysfs readings may be root-readable. Never prompt for a password.
            output = subprocess.run(["sudo", "-n", "/bin/cat", *paths], stdin=subprocess.DEVNULL,
                                    capture_output=True, check=True, timeout=1, text=True)
            values = output.stdout.splitlines()
        if len(values) != len(paths) or set(values[::3]) != RAILS:
            return None
        return sum(int(mv) * int(ma) for mv, ma in zip(values[1::3], values[2::3])) / 1_000_000
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def main():
    zones = temperatures()
    channels = power_channels()
    while True:
        tick = time.monotonic()
        sample = {"uptime": tick, "cpuC": temperature(zones.get("CPU-therm")),
                  "gpuC": temperature(zones.get("GPU-therm")), "ramMiB": used_ram_mib(),
                  "watts": rail_watts(channels)}
        print(json.dumps(sample), flush=True)
        wait = max(0, 1 - (time.monotonic() - tick))
        if select.select([sys.stdin], [], [], wait)[0] and not os.read(sys.stdin.fileno(), 1):
            return


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        pass
