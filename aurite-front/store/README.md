# Store screenshots

Six 1920x1080 landscape shots (16:9, accepted by Google Play phone and tablet listings):

1. `1_campaigns.png`: the campaign menu (Iron Tide, Embers of the Pact).
2. `2_broadcast.png`: Meridian News opening Campaign I.
3. `3_iron_tide.png`, `4_pact.png`, `5_choir.png`: a close fight for each army.
4. `6_chorus.png`: the Choir's Chorus Well singing on a Vanguard column.

Made in the engine, nothing touched up afterwards. To redo them from `aurite-front/godot`:

```
AF_SHOT=../store/screenshots AF_MODE=store xvfb-run -a -s "-screen 0 1920x1080x24" \
  godot --path . --rendering-method gl_compatibility --resolution 1920x1080
```

(it also writes a `00_start.png` to delete). The App Store wants its own sizes (for example 2796x1290 for 6.7"
iPhones): run the same command at that resolution.
