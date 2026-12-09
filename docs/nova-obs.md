# Xbox streaming with OBS on Nova

Nova runs OBS under the dedicated `obs` account in a headless Sway session.
The session starts at boot and survives disconnecting the iPad. It uses Nova's
Intel render device, `/dev/dri/renderD128`, without requiring a monitor or HDMI
dummy plug. PipeWire supplies the audio devices. The OBS browser-source plugin
is included for overlays.

OBS starts without automatically streaming or recording. Twitch credentials,
scenes, profiles and recordings are mutable state under `/var/lib/obs`, not in
Git or the Nix store. Keep a backup of this directory if retaining those settings
is important. `ndi.nix` is retained for reference but is no longer imported:
OBS owns the capture card instead of the NDI sender.

## Connect the hardware

Connect Xbox HDMI output to the 4K X HDMI input, its HDMI output to the TV, and
its USB output directly to a USB 3 port on Nova. Play using the TV passthrough.
Use a 10 Gbps port/cable where available. Start with SDR 1080p60 capture and
stereo HDMI audio; validate HDR/VRR and higher resolutions separately.

## First setup from the iPad

1. After deploying the configuration, connect the iPad to the same Tailscale
   network as Nova. The tailnet policy must permit TCP 4455 and 5900 to Nova.
   Neither port is opened on the LAN or public reverse proxy.
2. Install a VNC viewer supporting RSA-AES authentication (for example RealVNC
   Viewer). Connect to `nova:5900`, or `100.106.184.73:5900`, as user `obs`.
   The VNC desktop is for setup; OBS Blade handles the stream controls afterward.
3. Retrieve the generated VNC password over SSH, or have an administrator
   retrieve it. It is stored in `/var/lib/obs/.config/wayvnc/config`:

   ```sh
   ssh luna@nova "sudo sed -n 's/^password=//p' /var/lib/obs/.config/wayvnc/config"
   ```

   WayVNC uses RSA-AES encryption and a persistent host key. Verify its key on
   first connection if the viewer prompts. No password is committed or passed
   through command-line arguments. Do not enable unauthenticated VNC.
4. In OBS, finish or dismiss the first-run wizard, then configure Twitch under
   **Settings → Stream**. Enter the stream key through the private desktop.
   For the first test, set the canvas/output to 1920×1080 at 60 fps, SDR, and
   select **FFmpeg VAAPI H.264** using `/dev/dri/renderD128`. Start with CBR
   6000 Kbps and a two-second keyframe interval; adjust for available upload
   bandwidth and stream quality. Verify the encoder actually appears before
   relying on hardware encoding.
5. Add a **Video Capture Device (V4L2)** source for the Elgato 4K X, selecting
   1920×1080, 60 fps and NV12 if offered. Prefer its stable device path:

   ```text
   /dev/v4l/by-id/usb-Elgato_Elgato_4K_X_A7SNB507203FB8-video-index0
   ```

   Add an **Audio Input Capture (PulseAudio)** source for the Elgato's audio.
   Add your microphone separately. Avoid capturing the same audio twice via
   both a source and the global desktop/microphone settings.
6. Record a short local test before going live. Check video motion, both audio
   meters, lip sync, and **View → Stats** for rendering/encoding lag. Also test
   while Nova's other media services are busy. A capture card's HDMI audio does
   not automatically include your own Xbox headset microphone. Xbox party chat
   can be routed to HDMI by setting its output to **Headset & speakers**.

The capture card need not be connected for OBS and remote control to start.
If a newly plugged-in card does not appear, refresh/reselect the source in OBS.

## Pair OBS Blade

Add Nova manually in OBS Blade using host `nova` (or `100.106.184.73`), port
`4455`, and the WebSocket password. Automatic discovery may not cross Tailscale.
Use the ordinary WebSocket connection; Tailscale encrypts transport.

The WebSocket server and authentication are enabled on first startup. Find the
password in **Tools → WebSocket Server Settings → Show Connect Info**, or read
the `server_password` field from this file over SSH:

```sh
ssh luna@nova 'sudo cat /var/lib/obs/.config/obs-studio/plugin_config/obs-websocket/config.json'
```

Pair using that password, not the separate VNC password. Use OBS Blade to
start/stop streaming, switch scenes, mute inputs and change levels. Initial
source configuration and complex scene editing remain available through VNC.
The credentials are generated once; rebuilds and restarts preserve UI changes.
If WebSocket control is later disabled in OBS, re-enable it using VNC.

## Operate and diagnose

These are **user** services belonging to `obs`, not system services:

```sh
sudo systemctl --user --machine=obs@.host status obs-desktop obs-studio obs-vnc
sudo systemctl --user --machine=obs@.host restart obs-studio
sudo journalctl _UID="$(id -u obs)" --since '10 minutes ago'
sudo -u obs vainfo --display drm --device /dev/dri/renderD128
v4l2-ctl --list-devices
```

Restarting `obs-desktop` recreates the session and its OBS/VNC services. Restarting
OBS interrupts an active stream; end the stream before deployment or maintenance.
OBS restarts after exiting, but does not automatically resume a live broadcast.

To check the deployment, verify both remote connections, reboot persistence,
hardware encoding, and an actual video/audio recording. The VNC preview is a
remote desktop, not a low-latency gameplay display.

To return to NDI, replace the `obs.nix` import with `ndi.nix` and deploy. Never
enable both capture paths simultaneously. This leaves the OBS state on disk.
