<p align="center">
  <a href="README.md">Deutsch</a> · <a href="README.en.md">English</a> · <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <img src="docs/icon.png" width="128" alt="Omega Diagnose">
</p>

<h1 align="center">Omega Diagnose</h1>

<h3 align="center">Diagnostics for older Opels with Bosch Motronic 1.5</h3>

<p align="center"><b>Written from scratch. Mac, iPad, iPhone and CarPlay – plus Windows and Android.</b></p>

<p align="center">
  Read the engine control unit over the KW71 diagnostic line: live values, fault memory, learned values –<br>
  with an OP-COM adapter or a plain KKL cable.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/License-All%20rights%20reserved-blue" alt="License-All%20rights%20reserved">
  <img src="https://img.shields.io/badge/Platform-macOS%20%C2%B7%20iPadOS%20%C2%B7%20iOS-lightgrey" alt="macOS, iPadOS, iOS">
  <img src="https://img.shields.io/badge/Status-Experimental-orange" alt="Experimental">
  <img src="https://img.shields.io/github/stars/sanyahax/omega-diagnose?style=flat&label=stars" alt="stars">
  <a href="https://ko-fi.com/ajkdev"><img src="https://img.shields.io/badge/Ko--fi-Support-ff5e5b?logo=kofi&logoColor=white" alt="Ko-fi"></a>
</p>

<p align="center">
  <a href="#compatibility">Does it work on my car?</a> ·
  <a href="#what-it-does">Features</a> ·
  <a href="#building">Building</a> ·
  <a href="https://github.com/sanyahax/omega-diagnose/issues">Report a problem</a> ·
  <a href="https://ko-fi.com/ajkdev">☕ Support</a>
</p>

> [!WARNING]
> **Tested only on an Opel Omega A 2.0i** (C20NE, Bosch Motronic 1.5, control unit 0 261 200 368).
> Other models and control units are open: they may work, but are not verified.
> On those, live values and learned values may be wrong. Feedback is welcome.
>
> **KKL cable confirmed:** a user connected to a Vectra with the Android app and a plain KKL cable and read
> live values. Whether every value is right there has not been checked.

## Preview

<p align="center">
  <img src="docs/ipad-en.png" width="420" alt="iPad app showing live values from the built-in simulation">
</p>

<p align="center"><sub>iPad app in the simulator, values from the built-in simulation.</sub></p>

<p align="center">
  <img src="docs/windows-en.png" width="560" alt="Windows program showing live values from the simulation">
</p>

<p align="center"><sub>Windows program, started on a Mac, values from the simulation.</sub></p>

<p align="center">
  <img src="docs/android.png" width="250" alt="Android app: live values">
  &nbsp;
  <img src="docs/android-fehlerspeicher.png" width="250" alt="Android app: fault memory">
</p>

<p align="center"><sub>Android app in the emulator (shown in German): live values and fault memory of the simulation.</sub></p>

## Compatibility

| Vehicle | Engine | System | State |
|---|---|---|---|
| Omega A 2.0i | C20NE | Motronic 1.5 | **tested** (0 261 200 368, software 1 267 357 044) |
| Vectra A 2.0i | C20NE | Motronic 1.5 | should work, unverified |
| Calibra 2.0i | C20NE | Motronic 1.5 | should work, unverified |
| Kadett E 2.0i | C20NE | Motronic 1.5 | should work, unverified |
| Astra F 2.0i | C20NE | Motronic 1.5.2 | should work, unverified |
| Frontera A 2.0i / 2.4i | C20NE / C24NE | Motronic 1.5 | should work, unverified |
| Omega A 2.4i / 2.6i / 3.0i | C24NE / C26NE / C30NE | Motronic 1.5 | should work, unverified |
| Omega A 3.0 24V, Senator B | C26NE / C30NE / C30SE | Motronic 1.5 | should work, unverified |

The unverified rows come from literature, not from own measurements.
The same applies to the identical Vauxhalls (Cavalier, Carlton, Astra).

What “unverified” means:

- **Connecting, identification, reading and clearing the fault memory** use the KW71 protocol itself
  and are the same on every Motronic 1.5.
- **Live values and learned values** are read from fixed memory addresses. These are confirmed only for
  the software version of the tested Omega. On another version they may be shifted;
  the app then shows plausible-looking but wrong numbers.
- **Target values** in the display apply to the C20NE, not to the six-cylinder engines.

The control unit reports part numbers only, never the model. A unit the app does not know
therefore appears as “OPEL MOTRONIC” with a note that the live values are not verified.
If you read such a car, you can submit the reported identification as an issue.

## What it does

- Recognise the control unit and show its identification
- Read live values (engine speed, temperatures, oxygen sensor, ignition advance, injection time …) with target values for the C20NE
- Read and clear the fault memory
- Read learned values as raw bytes
- Record the communication in a log
- Simulation without a car
- Interface in German, English and Russian (follows the system language; the command line speaks German only)

## Parts

| Part | Folder | State |
|---|---|---|
| Library `KW71` (protocol, Motronic 1.5, OP-COM adapter) | `Sources/KW71` | tested on the car |
| Mac app “Omega Diagnose” | `Sources/OmegaDiagApp` | tested on the car |
| Command line `omegadiag` | `Sources/omegadiag` | tested on the car |
| iPad app with a USB driver for the OP-COM adapter | `iPad/` | checked in the simulator only |
| iPhone app “Omega Anzeige” with a CarPlay list | `iPad/Phone` | runs on the iPhone; Bluetooth link and CarPlay not verified |
| Windows program (Rust) | `Windows/` | tests and simulation verified; not yet run on Windows or at the car |
| Android app (Kotlin) for an OP-COM adapter or KKL cable on the USB port, with an Android Auto list and Bluetooth reception | `Android/` | confirmed by a user at the car with a KKL cable (connection, live values); not yet with the OP-COM adapter or on a head unit |

## Requirements

- Mac with macOS 13 or later and Xcode
- OP-COM adapter (USB, FT232) or a plain KKL cable

## Building

Mac app:

```sh
./make-app.sh
```

Command line:

```sh
swift build
.build/debug/omegadiag ports
.build/debug/omegadiag values --port /dev/cu.usbserial-…
.build/debug/omegadiag values --simulate
```

Listening in: `omegadiag --port /dev/cu.usbserial-… sniff --out capture.txt` uses a second KKL cable to
record what another diagnostic device says to the control unit on the K-line, split into KW71 blocks.
Nothing is sent. `omegadiag --simulate sniff` shows the output without a car. Not yet tried at the car.

Comparing learned values: in the Mac and iPad apps “Remember this state” stores the learned-value cells
with the time, a note and the readings. On the next read, changed cells are marked orange; “Copy all”
gives every state as text. Nothing in the control unit changes.

Mixture: below the lambda sensor the app says “rich” or “lean” with the share among the last 15 readings.
If the voltage stays at its rest value it says “Sensor not active”. The threshold (about 450 mV) comes from
measurements on one Omega A; cars without a catalytic converter have a CO potentiometer on that input, and
the line says nothing there.

Mac app only: “Start recording” on the “Learned values” page writes the cells down round after round
together with engine speed, throttle and sensor, with marks if wanted (“lights on”), and gives the result as
a table. Some cells carry names derived from that (lambda integrator, idle control, overrun fuel cut).
These assignments were measured on a single car and are not confirmed. The log is kept with times under
`~/Library/Logs/Omega Diagnose`.

Tests:

```sh
swift test
```

iPad and iPhone: see [iPad/README.md](iPad/README.md) (German).

Ready-built files for Windows and Android are under [Releases](https://github.com/sanyahax/omega-diagnose/releases) (`.exe` and `.apk`, pre-release).

Windows: see [Windows/README.md](Windows/README.md) (German).

Android: see [Android/README.md](Android/README.md) (German).

## Font

Title and numbers use the first font file in the folder `iPad/Shared/Fonts`. Eurostile Bold Extended is intended;
the file is not included for licensing reasons. Without it the apps use the system font.

## License

All rights reserved. Viewing and private use on your own vehicle are allowed; redistribution, apps based on this code and commercial use only with permission. Details in [LICENSE](LICENSE).

## Notes

- Use at your own risk. The program mostly reads; “Clear fault memory” writes to the control unit and asks first.
- The assignment of the fault codes and some conversions are not yet fully confirmed on the vehicle.
- No affiliation with Opel, Bosch or the maker of the OP-COM adapter. The code is written from scratch.
