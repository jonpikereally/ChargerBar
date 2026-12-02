# ChargerBar

A menu bar app for Apple silicon MacBooks that shows every charger plugged in.

- **Menu bar:** a bolt and the watts the Mac is drawing from its charger right now. You can turn off the number.
- **Menu:** the live voltage and current, the charger's rating, what the Mac is using, and what the battery is doing.
- **Chargers by Port:** every USB-C and MagSafe port. For each one it shows whether a charger is in use, on standby or not there, the most it can give, who made it (from its USB-PD identity), and every voltage step it offers. The step the Mac negotiated is ticked.

A MacBook takes power from only one charger at a time, normally the strongest. The others show as *standby* with what they could give. The menu refreshes every second while it's open.

## Where the numbers come from

Everything is read from the `AppleSmartBattery` entry in the I/O Registry, with no special permissions:

| Shown | Registry key |
|---|---|
| Live draw (W, V, A) | `PowerTelemetryData` → `SystemPowerIn`, `SystemVoltageIn`, `SystemCurrentIn` |
| Mac is using | `PowerTelemetryData` → `SystemLoad` |
| Charger rating / negotiated level | `AdapterDetails` |
| Battery charging/discharging | `InstantAmperage` × `Voltage` |
| Each port's offers | `PortControllerInfo[i]` → `PortControllerPortPDO` (USB PD PDOs, decoded) |
| Port in use | `PortControllerInfo[i]` → `PortControllerMaxPower` > 0 |
| Port names / maker | `AppleHPMBusDevice` hpmN (sorted) → its `IOPortFeaturePowerIn` description and `SOP` vendor ID |

The order of the port controllers is matched to the physical ports by sorting the hpmN bus devices. This held on a MacBook Pro with 3 USB-C ports and MagSafe.

## Build

```bash
./build.sh                         # local build → ChargerBar.app
./ChargerBar.app/Contents/MacOS/ChargerBar --dump   # print the menu as text
./install.sh                       # install to ~/Applications and launch (run in Terminal)
UPDATE_NOTES="…" ./release.sh      # write updates/ for the in-app updater
```

Error codes: [ERRORS.md](ERRORS.md).
