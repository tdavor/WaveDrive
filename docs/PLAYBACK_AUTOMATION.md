# Playback automation

## Smart Car Mode

Pair the audio device in Android, then open Settings → Smart Car Mode. Grant Nearby devices access if requested. Select the car, enable playback and choose a station or **Last station in this car**. Stop on disconnect is optional. Configure each device separately before connecting. The original Bluetooth auto-play selection is preserved with stop on disconnect off.

The first connection can fall back to the current or most recent station. If neither exists, play a station first. A fixed station always wins at connection time. Only the most recently connected configured device controls disconnect behavior. Bluetooth audio connections trigger this feature. A USB cable alone does not.

## Scheduled radio

Open Settings → Scheduled radio → Add event. Choose the local time, weekdays and station or **Stop playback**. Grant exact alarm access when prompted, then return and save. Tap an event to edit or delete it. Use its switch to pause or reactivate it. Two enabled actions cannot share a minute on the same day.

Playback uses media volume. A scheduled stop ends the current radio session, including manually selected music. An active radio alarm takes priority. The schedule is recalculated after a reboot, clock change or time-zone change. A missing spring-forward time is skipped. Starts delayed over five minutes are skipped. Background limits, force stop, unavailable network and device power management can prevent playback.

## Device checks before release

1. Upgrade with an existing Bluetooth selection. Verify the device and disconnect preference.
2. Connect car A, choose another station, disconnect, play a different station on the phone and reconnect A. Verify its saved station.
3. Set a fixed station for B. Verify a disconnect from another device cannot stop B. Repeat with automatic stop off.
4. Schedule play, switch and stop. Check media volume with the phone locked. Verify exact alarm access denial, overlapping days, disabled events and deletion.
5. Restart the phone and verify the next event. Test a schedule during a radio alarm and verify the alarm keeps its audio route.
