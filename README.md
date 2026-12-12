<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="WakeOnMac icon">
</p>

<h1 align="center">WakeOnMac</h1>

<p align="center">Wake-on-LAN from your Mac: wake the computers on your network with one click from the menu bar.</p>

<p align="center">
  <a href="https://github.com/diegocancelac/WakeOnMac/releases/latest"><img src="https://img.shields.io/github/v/release/diegocancelac/WakeOnMac" alt="Latest release"></a>
  <a href="https://github.com/diegocancelac/WakeOnMac/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/diegocancelac/WakeOnMac/ci.yml?branch=main&label=CI" alt="CI status"></a>
  <a href="https://github.com/diegocancelac/WakeOnMac/releases"><img src="https://img.shields.io/github/downloads/diegocancelac/WakeOnMac/total" alt="Downloads"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="License: GPL-3.0"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black?logo=apple" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.9+">
</p>

<p align="center"><a href="README.es.md">Leer en español</a></p>

<!-- Screenshot: docs/panel.png, the panel open from the menu bar, with a few devices (made-up names and addresses). -->
![The WakeOnMac panel in the menu bar](docs/panel.png)

## Features

- **Wake with one click.** Sends a Wake-on-LAN magic packet to the device's broadcast address.
- **See what is on.** Each time you open the panel, WakeOnMac pings your devices and, for those that ignore ping (Windows does by default), tries a TCP port such as 3389. While it checks, you see the last known status.
- **Discover devices.** Sweeps your local network and reads the ARP table to find the devices that are on, with their IP and MAC address and, when available, their name (mDNS, NetBIOS or DNS). Add one with a click.
- **Native and light.** A SwiftUI menu bar app with standard macOS controls. Nothing runs while the panel is closed: no timers, no polling, 0% CPU.
- **English and Spanish.**
- **Open at Login**, from the panel.

## Requirements

- macOS 13 Ventura or later, on Apple silicon or Intel.
- Devices that support Wake-on-LAN, usually over a wired Ethernet connection, on the same local network as your Mac.

## Installation

1. Download the latest `WakeOnMac-<version>.dmg` from [Releases](https://github.com/diegocancelac/WakeOnMac/releases).
2. Open the DMG and drag **WakeOnMac** to **Applications**.
3. Open WakeOnMac from Applications. Its icon appears in the menu bar; there is no Dock icon and no window.

### Opening an app that is not notarized

WakeOnMac is signed ad hoc but not notarized by Apple, so the first time you open it macOS warns that it cannot verify the app. Click **Done** (or **OK**), never **Move to Trash**, and then:

- **macOS 15 Sequoia or later:** open **System Settings › Privacy & Security**, scroll down to the message about WakeOnMac, click **Open Anyway**, authenticate and confirm with **Open**.
- **macOS 13 Ventura and 14 Sonoma:** in Finder, Control-click (or right-click) WakeOnMac in Applications, choose **Open** and confirm with **Open**.
- **Any version, from Terminal:**

  ```sh
  xattr -dr com.apple.quarantine /Applications/WakeOnMac.app
  ```

You only need to do this once per version.

### Local Network permission

The first time WakeOnMac wakes or checks a device, macOS asks for permission to find and connect to devices on your local network. Click **Allow**. Without it, packets cannot be sent and every device appears to be off. You can change it later in **System Settings › Privacy & Security › Local Network**.

## Usage

### Adding a device

Choose **Add Device…** in the panel, or add one from **Discover Devices…** with its details already filled in.

| Field | What it is for |
| --- | --- |
| Name | How the device appears in the panel. |
| MAC address | The network card to wake. Any common format works: `AA:BB:CC:DD:EE:FF`, `aa-bb-cc-dd-ee-ff`, `aabb.ccdd.eeff`. |
| IP address | Optional. Used to show whether the device is on, and to fill in the broadcast address. Without it the status is *unknown*. |
| Broadcast address | Where the magic packet is sent, usually your network's broadcast address, such as `192.168.1.255`. Empty means `255.255.255.255`. |
| Port | UDP port of the magic packet. `9` by default; some devices use `7`. |
| TCP port | Optional. Tried when the device does not answer ping, for example `3389` (Remote Desktop) on Windows or `22` (SSH). |

The magic packet is always sent to the broadcast address, never to the device's IP address: a sleeping computer does not answer the address lookups needed to reach its IP, so a packet sent there would never leave your Mac.

Each device has a menu (**…**) to edit or delete it.

### Discovering devices

<!-- Screenshot: docs/discovery.png, the Discover Devices window with a few results (made-up names and addresses). -->
![The Discover Devices window](docs/discovery.png)

**Discover Devices…** searches your local network for about three seconds. Only devices that are on can be found, so turn a device on before searching, or add it by hand. Devices already saved show the name you gave them.

### Status

When you open the panel, WakeOnMac checks every device with an IP address: a green dot means on, a grey dot off, and an outline unknown. **Refresh Status** (⌘R) checks again. Nothing is checked while the panel is closed.

## Enabling Wake-on-LAN on the device to wake

Wake-on-LAN must be enabled on the computer you want to wake, not on your Mac. The steps vary by hardware; these are the usual ones.

**Firmware (BIOS/UEFI).** Turn on the option called *Wake on LAN*, *Power On by PCI-E*, *Resume by LAN* or similar. To wake a computer that is fully shut down, some boards also need *ErP* or *Deep Sleep* turned off.

**Windows**

1. Open **Device Manager**, expand **Network adapters** and open your Ethernet adapter.
2. On **Power Management**, check **Allow this device to wake the computer** and **Only allow a magic packet to wake the computer**.
3. On **Advanced**, enable **Wake on Magic Packet**.
4. Turn off Fast Startup: **Control Panel › Power Options › Choose what the power buttons do**, then uncheck **Turn on fast startup**. With it on, many computers do not wake from shutdown.
5. Windows blocks ping by default. Set the device's **TCP port** to `3389` if Remote Desktop is on, or allow ping in the firewall, so that WakeOnMac can show its status.

**Linux**

```sh
sudo ethtool -s eth0 wol g   # replace eth0 with your interface
```

This lasts until the next reboot. With NetworkManager, make it permanent with:

```sh
nmcli connection modify "<connection name>" 802-3-ethernet.wake-on-lan magic
```

**Mac**. Turn on **Wake for network access** in **System Settings › Energy** (desktop Macs) or **System Settings › Battery › Options** (laptops).

### Troubleshooting

- **The device does not wake.** Check the MAC address and that the device is connected by cable; most computers cannot wake over Wi-Fi. Try your network's broadcast address (for example `192.168.1.255`) instead of `255.255.255.255`, or port `7`.
- **Every device appears off.** Check the Local Network permission above.
- **The device is on another network** (for example, you are away from home). Wake-on-LAN packets do not cross routers. Waking devices from outside the network is planned for a future version.

## Privacy

WakeOnMac only talks to devices on your local network and sends nothing anywhere else. Your devices are stored in `~/Library/Application Support/WakeOnMac/devices.json`. If that file cannot be read, WakeOnMac shows a warning and never overwrites it.

## Building from source

WakeOnMac is a Swift package with no third-party dependencies. The app target is only declared on macOS, so `WakeCore` (magic packet, addresses, models and parsers) also builds and tests on Linux.

```sh
swift test                        # macOS with Xcode 16.2 or later
scripts/test-linux.sh             # WakeCore tests on Linux, in the official Swift image (Docker)
scripts/build-app.sh              # dist/WakeOnMac.app: universal binary, icon, signed ad hoc
brew install create-dmg
scripts/make-dmg.sh               # dist/WakeOnMac.dmg
python3 scripts/check-localizations.py
```

You can also open `Package.swift` in Xcode and run the `WakeOnMac` scheme. Without the app bundle it runs in English only, and Open at Login is disabled.

Every push is built by GitHub Actions, which uploads the DMG as an artifact; pushing a `v*` tag publishes a release.

## License

WakeOnMac is free software, released under the [GNU General Public License v3.0 or later](LICENSE) (`GPL-3.0-or-later`).
