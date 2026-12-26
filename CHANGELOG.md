# Changelog

## 0.2.0 - 2026-12-26
- Each transmission now leaves one line in IRLP's own log (`log/messages`), in IRLP's
  format and marked `speaktime:`, so the log and irlp-dash show why the node keyed up.
  `IRLP_LOG=no` switches it off. Nothing is logged when it stays quiet.

## 0.1.1 - 2026-12-23
- `VOLUME` setting: raises loudness with a soft limit instead of clipping. Default 2.0.
- Default `SPEED` is now 1.15 (a little slower than flite's natural pace).
- `install.sh --uninstall`.

## 0.1.0 - 2026-12-23
- First version. `time`, `date`, `full`, `hourly` and `status` commands.
- 12 or 24 hour time, quiet hours, node and callsign ID.
- Hourly announcement by systemd timer; stays quiet when the node is disabled or
  linked and when COS or PTT is active.
- Installer: flite, `/opt/irlp-speaktime`, symlink in IRLP's custom directory,
  DTMF codes in `custom_decode` with backup.
