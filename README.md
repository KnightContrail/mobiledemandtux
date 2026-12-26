# MobileDemand xTablet T1550 on CachyOS

Turns a fresh CachyOS KDE install on a T1550 into a working tablet: Wi-Fi, Bluetooth, rotation, GPS, barcode scanner, speaker, cameras, touch desktop, theme and apps.

**Status:** this was rebuilt from notes after the first tablet was no longer reachable. The settings come from that tablet, but most of the scripts are new and none of them has run on a real T1550 yet. Set up one tablet completely before starting the others. See [What is proven](#what-is-proven).

## Before you start

- A T1550 with CachyOS and the KDE Plasma desktop, using the Limine boot loader. Leave Secure Boot off.
- A USB stick. Built-in Wi-Fi does not work until step 1 is done, so download this repo on another computer (green **Code** button, **Download ZIP**), unpack it on the stick and copy the folder to the tablet.
- A charger and a keyboard.
- A different password for each tablet.

## Set it up

Open Konsole on the tablet, go into the folder and run these as your normal user. Don't run them over SSH.

1. Built-in Wi-Fi. This normally works offline.

   ```
   bash install.sh wifi
   ```

   Restart and join your Wi-Fi. If it says the settings file could not be found, connect a network cable or USB Wi-Fi adapter and run it again.

2. Everything except the cameras. Keep the tablet plugged in.

   ```
   bash install.sh
   ```

   Restart when it finishes.

3. Test turning the screen off. The screen goes black for 8 seconds and comes back. Do it once off the dock, then once on it.

   ```
   bash desktop/tablet-setup.sh screen-test
   ```

   Answer `y` only if the screen came back by itself. That lets the screen turn off after 10 minutes and makes the power button switch it off. Until then the screen stays on.

4. In System Settings, search for **Location** and turn it on. GPS needs this. Then open Organic Maps, download your area and check your position near a window or outside.

5. Cameras, if you want them. The driver is experimental and takes several minutes to build.

   ```
   bash install.sh cameras
   ```

To see what is working at any time: `bash install.sh check`

## Check each tablet

| Try this | Expected |
|---|---|
| Turn the tablet all four ways | The picture follows and is never upside down |
| Tap a text box | The keyboard appears |
| Swipe down from the top centre | Quick settings open |
| Play a video | Sound comes from the speaker |
| Put it on the dock, then lift it off | Two short beeps each time |
| Open a text editor, swipe down, tap **Scan barcode**, point at a barcode | The code is typed |
| Pair a Bluetooth device | It connects |
| Leave it docked overnight | It wakes normally and the battery charged |

## Good to know

- **Don't use Sleep.** Automatic sleep is turned off because an earlier install went black on the dock. The tablet also runs with a guard against processor freezes, which costs some battery life.
- **Headphones:** the tablet always thinks headphones are plugged in, so sound is sent to the speaker at login. To use real headphones, pick them from the volume icon.
- **Beeps:** the tablet notices the dock by its power, so a plain charger beeps too.
- **Brave** is the default browser. The first tablet also had dark mode, Memory Saver on and usage reporting off. Set those by hand in Brave's settings.
- **ODINv2** works but uses a lot of the 4 GB of memory.
- **Technical apps** such as Vim are hidden from the start menu, not removed. The list is `desktop/hidden-apps.txt`. To show one again, delete its file from `~/.local/share/applications`.
- **Remote access** is off. `bash install.sh remote` installs SSH and Remote Desktop and opens them in the firewall. Use a strong password first.

## Cameras

The cameras are off at startup. Turn them on in the Camera app or in the swipe-down menu. **Ask people before taking pictures of them.**

If the back camera's colours are wrong, run this and pick the best of four pictures. It takes pictures only after you press Enter and deletes them when you have chosen:

```
t1550-camera colour-test
```

If the colours are still weak, or blue and yellow are swapped, edit the `[back]` part of `/etc/t1550-camera.conf`, then run `t1550-camera restart`. Try `saturation = 3.0` and `swap_blue_yellow = yes`, which is close to what the first tablet needed. If a camera's picture is upside down, change `rotate180` in the same file.

After a kernel update the drivers rebuild themselves in the background. If a new kernel changes the driver too much, the cameras stop working until the patch is updated. Nothing else is affected.

If a camera is not found, send the output of these two commands to whoever is helping you:

```
bash install.sh check
sudo dmesg | grep -iE 'atomisp|ov[0-9]{4}|ipu'
```

## What is proven

"First tablet" means the setting or method worked there. "Rebuilt" means the script here was written again from notes.

| Part | On the first tablet | In this package |
|---|---|---|
| Wi-Fi settings file | Worked | Same file, checked by fingerprint |
| Bluetooth file | Loaded and found, pairing not recorded | Same file, checked by fingerprint |
| Freeze guard, rotation correction, screen and lock times | Worked | Same values, script rebuilt |
| Touch desktop settings | Worked | Original script, lightly changed |
| Theme, start menu, swipe-down menu | Worked | Rebuilt. Tested on a KDE desktop in the cloud, so details may look different |
| Speaker default | Worked | Rebuilt. Tested with a stand-in |
| Dock beeps | Beeps heard, real docking not confirmed | Rebuilt. Tested with a stand-in |
| GPS in Organic Maps | Worked | Rebuilt. The way it connects to KDE is a best guess |
| Barcode scanner | Read barcodes | Rebuilt. Assumes the scanner appears as a serial device |
| Hidden apps | 29 apps | The exact list was lost. This is a new list |
| Camera drivers | Both cameras worked | Rebuilt. They compile, but have never been loaded. The back sensor (OV5648) and front sensor (OV2680) were worked out from notes |
| Camera colours | Acceptable after tuning | Lost. Starting values only, so expect to tune them |
| Camera app | Worked | Rebuilt. Tested with a test pattern |
| Brave settings | Set | Not included, set by hand |

The cloud tests used Plasma 6.7. The tablet had Plasma 6.8. Camera drivers were compiled against the CachyOS 7.4.0 source.

Nothing personal from the first tablet is here: no passwords, Wi-Fi names, network or hardware addresses, or photos.

## Undo

- Desktop settings: `bash desktop/tablet-setup.sh undo`, then choose another theme in System Settings.
- Swipe-down menu, speaker or beeps: `systemctl --user disable --now t1550-panel` (or `t1550-speaker`, `t1550-dock-beep`).
- Cameras: `sudo bash camera/install.sh --remove`
- Freeze guard: the original boot settings are saved as `/etc/default/limine.before-t1550`. Copy them back and run `sudo limine-mkinitcpio`.
- GPS: `sudo systemctl disable --now t1550-gps` and delete `/etc/geoclue/conf.d/90-t1550.conf`.

## Where things come from

Downloaded during setup, not stored here: Wi-Fi settings from [linux-firmware](https://gitlab.com/kernel-firmware/linux-firmware), Bluetooth firmware from [LibreELEC](https://github.com/LibreELEC/brcmfmac_sdio-firmware), camera drivers from the [Linux kernel](https://github.com/gregkh/linux) (GPL-2.0), [ChromeOS-kde](https://github.com/vinceliuice/ChromeOS-kde) and [Tela](https://github.com/vinceliuice/Tela-icon-theme) themes (GPL-3.0), [ODINv2](https://github.com/syncpoint/ODINv2), Organic Maps from Flathub, and Brave from the CachyOS repositories.
