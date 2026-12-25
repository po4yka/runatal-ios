#!/usr/bin/env bash
set -euo pipefail

# The runner image can supply a new Xcode before its Simulator runtime. Install the runtime when it is missing.
REQUESTED_OS=$(sed -n 's/.*OS=\([0-9.]*\).*/\1/p' <<< "$DESTINATION")
REQUESTED_DEVICE=$(sed -n 's/.*name=\([^,]*\).*/\1/p' <<< "$DESTINATION")
find_runtime() {
  xcrun simctl list runtimes --json | jq -r --arg os "$REQUESTED_OS" \
    '[.runtimes[] | select(.isAvailable and .version == $os and (.identifier | contains("SimRuntime.iOS-")))][0].identifier // empty'
}
RUNTIME_ID=$(find_runtime)
if [ -z "$RUNTIME_ID" ]; then
  echo "iOS $REQUESTED_OS Simulator runtime is missing. Downloading it."
  xcodebuild -downloadPlatform iOS -buildVersion "$REQUESTED_OS"
  RUNTIME_ID=$(find_runtime)
fi
if [ -z "$RUNTIME_ID" ]; then
  echo "iOS $REQUESTED_OS Simulator runtime is not available after the download." >&2
  exit 1
fi
DEVICE_COUNT=$(xcrun simctl list devices --json | jq --arg runtime "$RUNTIME_ID" --arg name "$REQUESTED_DEVICE" \
  '[.devices[$runtime][]? | select(.isAvailable and .name == $name)] | length')
if [ "$DEVICE_COUNT" -eq 0 ]; then
  xcrun simctl create "$REQUESTED_DEVICE" "$REQUESTED_DEVICE" "$RUNTIME_ID"
fi

xcrun simctl list --json > "$RUNNER_TEMP/runatal-simulators.json"
python3 - <<'PY_SIM'
import json
import os
from pathlib import Path
from uuid import UUID

requested = dict(part.split("=", 1) for part in os.environ["DESTINATION"].split(","))
if requested.get("platform") != "iOS Simulator":
    raise SystemExit("CI requires an explicitly selected iOS Simulator destination")
inventory = json.loads(Path(os.environ["RUNNER_TEMP"], "runatal-simulators.json").read_text())
runtimes = [runtime for runtime in inventory["runtimes"]
            if runtime.get("isAvailable") and runtime.get("version") == requested["OS"]
            and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
if len(runtimes) != 1:
    raise SystemExit("The requested available iOS runtime could not be uniquely resolved")
devices = [device for device in inventory["devices"].get(runtimes[0]["identifier"], [])
           if device.get("isAvailable") and device["name"] == requested["name"]]
if len(devices) != 1:
    raise SystemExit("The requested available Simulator could not be uniquely resolved")
selected = devices[0]
identifier = str(UUID(selected["udid"])).upper()
state = selected["state"]
if state not in ("Shutdown", "Booting", "Booted"):
    raise SystemExit(f"The selected Simulator is unavailable for preparation: {state}")
Path(os.environ["RUNNER_TEMP"], "runatal-selected-simulator.txt").write_text(f"{identifier} {state}\n")
with open(os.environ["GITHUB_ENV"], "a") as environment:
    environment.write(f"CI_SIMULATOR_UDID={identifier}\n")
    environment.write(f"DESTINATION=platform=iOS Simulator,id={identifier}\n")
print(f"Selected {selected['name']} / iOS {requested['OS']} / {identifier} / {state}")
PY_SIM
read -r CI_SIMULATOR_UDID CI_SIMULATOR_STATE < "$RUNNER_TEMP/runatal-selected-simulator.txt"
if [ "$CI_SIMULATOR_STATE" = "Shutdown" ]; then
  xcrun simctl boot "$CI_SIMULATOR_UDID"
fi
xcrun simctl bootstatus "$CI_SIMULATOR_UDID" -b
