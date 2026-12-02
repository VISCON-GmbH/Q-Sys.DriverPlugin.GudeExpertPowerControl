---
name: q-less
description: Testing a Q-SYS `.qplug` plugin without Q-SYS Designer or a Core, using the local Q-Less runtime (`qless.exe`). Covers checking design time with `inspect`, running headless with `run`, driving controls over the REST API with `serve`, viewing the web UI, faking a device with a mock TCP server, and the places where Q-Less differs from real Q-SYS. Use when asked to test, run, debug or screenshot a plugin, or to check that a plugin change works.
---

# Testing plugins with Q-Less

Q-Less runs `.qplug` files outside Q-SYS. It reproduces the design-time/run-time
split, `Controls`, `Properties` and most Lua extension globals (`Timer`, `TcpSocket`,
`UdpSocket`, `HttpClient`, `rapidjson`, `Crypto` and more). It has no audio and no DSP.

Q-Less is a test tool, not the reference. When Q-Less and Q-SYS behave differently,
Q-SYS is right. See [Differences from Q-SYS](#differences-from-q-sys).

## Locations

| Item | Path |
| --- | --- |
| Repository | `C:\Users\johannes.franzen\dev\Q-Less` |
| Release binary | `C:\Users\johannes.franzen\dev\Q-Less\target\release\qless.exe` |
| Documentation | `C:\Users\johannes.franzen\dev\Q-Less\docs\` (`05-usage.md` is the CLI reference) |
| Projects | `Documents\Q-Less\<project>\` |

Use the existing release binary. Rebuild it only if it is missing:
`cargo build --release` in the repository. The web UI needs `build.ps1`, which also builds the
WebAssembly bundle.

In Git Bash, use `/c/Users/johannes.franzen/dev/Q-Less/target/release/qless.exe`.

## Workflow

1. Compile the plugin to a `.qplug` (see [Compiling the plugin](#compiling-the-plugin)).
2. Run `inspect` to check design time: properties, controls, pages.
3. If the plugin talks to a device, start a mock device (see [Mock devices](#mock-devices)).
4. Run `run` for a quick headless check, or `serve` to drive controls step by step.
5. Look at the web UI only for a layout sanity check.

## `inspect`: design time only

Runs only the `Get*` functions. No runtime block, no network traffic.

```bash
qless.exe inspect "Plugin v1.0.0.0.qplug"
qless.exe inspect "Plugin v1.0.0.0.qplug" --page Control
qless.exe inspect "Plugin v1.0.0.0.qplug" --report-api
qless.exe inspect "Plugin v1.0.0.0.qplug" --set "Preset Count=16" --json
```

- The default output lists properties, every control with its kind, count and pin style, and
  one line per page with its control count, graphic count and canvas size.
- `--report-api` lists the Q-SYS globals the plugin uses. Compare the list with the stubbed
  globals below before you expect runtime behavior.
- `--set` coerces strings to the property type. Use it to check `RectifyProperties` and
  property-dependent controls (for example a `Count` taken from a property).

## `run`: headless runtime

```bash
qless.exe run --plugin "Plugin v1.0.0.0.qplug" \
  --set "Debug Print=All" \
  --control "ip_address=127.0.0.1" \
  --control "connect=true" \
  --control "power_on=1" \
  --seconds 10 --strict-stubs --dump
```

| Flag | Effect |
| --- | --- |
| `--set NAME=VALUE` | Property value, applied before the runtime starts. |
| `--control KEY=VALUE` | Control write after start, as a user edit, so `EventHandler` runs. Key is `name` or `name index`, for example `"preset 3=1"`. Applied in the given order, all at once. |
| `--seconds N` | Run time. `0` runs until Ctrl-C. |
| `--strict-stubs` | Unimplemented Q-SYS API raises instead of warning. Use it always. |
| `--dump` | Prints every non-default control value at the end, plus the log. |
| `--trace-controls` | Prints every control change while it happens. |

- `print` output and the plugin's log lines appear in the console and in the `--dump` log.
- A trigger or toggle accepts `1`, `true` or `0`, `false` as the value.
- All `--control` writes happen at the same moment. For a sequence with delays (connect, wait,
  press a button), use `serve` and the REST API.

## `serve`: REST API and web UI

Start it in the background (Bash tool `run_in_background: true`), because it runs until stopped:

```bash
qless.exe serve --plugin "Plugin v1.0.0.0.qplug" --set "Debug Print=Function Calls" \
  --run --no-autosave --port 8099 --strict-stubs
```

- `--run` starts in run mode. Without it the instance stays in design mode.
- `--no-autosave` keeps Q-Less from writing a project to `Documents\Q-Less`.
- Choose a port other than 8080 if another server may use it.
- The background task output file holds the log. Read its tail to see the plugin's print lines.
- Do not detach it with `&` in a shell command: then no task ID exists and `TaskStop` cannot
  stop it.
- Stop the server with the `TaskStop` tool and the task ID. Do not use `taskkill` on all
  `python.exe` or `qless.exe` processes: the permission classifier blocks it, and it can kill
  the user's own processes.

### REST endpoints

Base URL: `http://127.0.0.1:<port>/api`. The instance ID of the first plugin is `instance-0`.

| Method and path | Purpose |
| --- | --- |
| `GET /instances` | Instances with `id`, `running` and `error`. Check `error` first. |
| `GET /instances/{id}/controls` | Every control element: `name`, `index`, `value`, `string`, `position`, `boolean`, `choices`, `legend`, `is_disabled`, `is_invisible`, `color`. |
| `GET /instances/{id}/controls/{name}/{index}` | One element. |
| `POST /instances/{id}/controls/{name}/{index}` | Write as a user edit, so `EventHandler` runs. Body sets exactly one of `value`, `string`, `position`, `boolean`, `trigger`. |
| `POST /mode` | `{"mode":"run"}` or `{"mode":"design"}`. |

`{index}` is 1 for a `Count = 1` control. For element 3 of a group named `preset`, use
`/controls/preset/3`, not `/controls/preset%203/1`.

```bash
B=localhost:8099/api/instances/instance-0
w(){ curl -s -X POST "$B/controls/$1/${3:-1}" -H 'content-type: application/json' -d "$2"; echo; }
w ip_address '{"string":"127.0.0.1"}'
w connect '{"boolean":true}'
sleep 2
w power_on '{"trigger":true}'
w laser_power '{"value":55}'
w preset '{"trigger":true}' 3
```

Read the state with a short Python filter instead of reading the whole JSON:

```bash
curl -s $B/controls | python -c "
import json, sys
for c in json.load(sys.stdin):
    if c['name'] in ('status', 'power_state') or c['legend']:
        print(c['name'], c['index'], repr(c['string']), c['legend'], c['choices'][:4])
"
```

### Web UI

Open `http://127.0.0.1:<port>` with the built-in browser tools (`navigate`, then `computer`
screenshots). Facts:

- The UI is drawn on a canvas. `find` and `read_page` return nothing useful. Click by
  coordinates from a screenshot.
- Set the viewport to about 1280x800 with `resize_window` before the screenshot. Reset it with
  preset `desktop` when done.
- Page tabs sit at the top left, below the toolbar. The log console is at the bottom.
- The user said rendering is not 1:1 with Q-SYS. Do not change plugin layout to fix something
  that looks wrong only in Q-Less (for example fader text boxes that overlap, or font sizes).
  Change the layout only if positions or sizes in the `inspect --page` output are wrong.

## Mock devices

A plugin that talks to hardware needs a fake device. Write a small Python server in the
scratchpad directory and start it in the background before `run` or `serve`.

[examples/mock_json_rpc_device.py](examples/mock_json_rpc_device.py) is a complete example: a
Barco Pulse JSON-RPC 2.0 projector on TCP port 9090. Reuse its structure:

- One thread per client, a property dictionary, and handlers per method.
- Notifications sent to subscribed clients when a value changes.
- State transitions on a timer thread (for example `standby`, `conditioning`, `on`).
- Errors for properties that are not available in the current state.
- Random split writes, to test the plugin's stream framing.
- A lock per client around `sendall`. Without the lock, two threads interleave partial writes
  and the plugin receives corrupt JSON. That is a mock bug, not a plugin bug.
- A log line per request and response, so the mock log shows what the plugin sent.

Run it with `python -u`, so the log is not buffered:

```bash
cd "<scratchpad>"; python -u mock_json_rpc_device.py > mock.log 2>&1
```

To test reconnect, stop the mock with `TaskStop`, read the plugin status, then start the mock
again.

## Real Device Testing
Ask the user if a real device is available for testing. If so, connect to it and verify that the plugin behaves correctly with the actual hardware.
Ask if write / set operations may be performed on the real device before attempting them.

## Compiling the plugin

Build the plugin with Q-Live from the plugin folder:

```sh
qlive build
```

The result is `<Manufacturer> <Plugin Name> v<BuildVersion>.qplug` in `dist/`. The first build
replaces `Id = "<guid>"` in `info.lua` with a new GUID. `qlive version bump` raises
`BuildVersion`.

## Differences from Q-SYS

| Area | Q-Less | Q-SYS |
| --- | --- | --- |
| `Status` indicator | Writing `.String` sets `.Value` to the number parsed from the text, usually 0. The colour code is lost. | `.Value` and `.String` are separate. Write `.Value`, then `.String`. |
| Stubbed globals | `AudioFile`, `Dns`, `EmailNotifier`, `HidProxy`, `HttpServer`, `Ldap`, `Mixer`, `NamedControl`, `PinAccess`, `Rpc`, `SerialPorts`, `Sftp`, `Snmp`, `Ssh`, `Uci` do nothing. `--strict-stubs` makes them raise. | Real. |
| Rendering | Approximate. Fonts, faders and text boxes differ. | Reference. |
| `System.IsEmulating` | `false`. | `true` in Designer emulation. |

The list of stubbed globals is in `crates/qless-lua/src/ext/stub.rs` (`STUBBED_GLOBALS`). Check
it again if Q-Less was updated.

## Checklist for a plugin test

- `inspect`: no error, expected control count per page, `--report-api` lists only implemented
  globals.
- `run --strict-stubs`: no Lua error and no stub warning in the log.
- Every control group the user can operate: one REST write, then a check of the device mock log
  and of the feedback controls.
- Connection loss and reconnect, if the plugin uses a socket.
- Wrong credentials, if the plugin authenticates.
- Tell the user what Q-Less could not check: real device behavior, real Q-SYS rendering.
