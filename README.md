# irlp-speaktime

Spoken time, date and station ID for an [IRLP](https://www.irlp.net) node, on request by
DTMF and at the top of every hour. One Python file, standard library only. Speech comes
from [flite](http://cmuflite.org); keying and playback go through IRLP's own `wavplay`,
so an announcement behaves like any other IRLP voice prompt.

Status: 0.1.1, installed and speaking on one live node (Raspberry Pi 2, Debian 12, stock
IRLP). Not yet tried on any other node.

It is new code, written to replace the `speaktime` and `speakdate` scripts that have
circulated among node owners since the early 2000s, K6ADS in this era wrote an 
early version or the first version. It was long since broken on modern nodes, this makes it functional again. 

## What it says

| Command | Says |
|---|---|
| `speaktime time` | "The time is eight twenty two P M." |
| `speaktime date` | "Wednesday, December twenty third. This is I R L P, forty five ninety four. K six A D S." |
| `speaktime full` | time, date, then ID |
| `speaktime hourly` | time, then ID |
| `speaktime status` | prints what the hourly run would see and say right now; transmits nothing |

In 24-hour mode the time is read as "twenty oh seven hours", "zero eight thirty hours",
"twenty hundred hours".

Add `--dry-run` to any command to print the words instead of transmitting them, and
`--at "2026-12-23 20:07"` to try any moment.

## When it stays quiet

`hourly` is meant for a scheduler and says nothing when:

- it is inside the configured quiet hours,
- the node is disabled (`local/enable` is absent),
- the node is linked to a node or reflector (`local/active` exists),
- there is local activity or the node is transmitting (IRLP's `cosstate` or `pttstate`
  reports active at any point in a two-second look).

`time`, `date` and `full` always speak: someone asked for them.

## Requirements

- A working IRLP node on Debian or Raspberry Pi OS with systemd, Python 3.7 or newer.
- IRLP set to play audio with aplay (`USE_APLAY=YES` in IRLP's environment file).
- The `flite` package. The installer gets it from apt if it is missing.

## Install

On the node, from this directory:

    sudo ./install.sh --full-code CODE

`CODE` is the DTMF code you want for the full announcement, written the way IRLP writes
codes in `custom_decode` (digits, `S` for star, `P` for pound). The installer:

- installs `flite` if needed,
- puts the program and its settings in `/opt/irlp-speaktime`, with a symlink at
  `/home/irlp/custom/irlp-speaktime`,
- edits `/home/irlp/custom/custom_decode`, after saving a copy in
  `/opt/irlp-speaktime/backup/`: codes that pointed at the old
  `custom/scripts/speaktime` and `custom/scripts/speakdate` scripts are repointed here,
  `CODE` is added for the full announcement, and old `custom/scripts/speakinuse` and
  `custom/scripts/star69` paths are corrected to `${SCRIPT}/...`,
- writes a systemd service and timer for the hourly announcement, switched off.

It never prints your DTMF codes, refuses a code that is already in use, and can be run
again safely to upgrade.

If the node had no speaktime or speakdate codes before, add them to `custom_decode`
yourself, next to the full one:

    if [ "${1}" = "YOURCODE" ] ; then /home/irlp/custom/irlp-speaktime/speaktime time ; exit 1 ; fi
    if [ "${1}" = "YOURCODE" ] ; then /home/irlp/custom/irlp-speaktime/speaktime date ; exit 1 ; fi

Then check it, in this order:

    sudo -u repeater /home/irlp/custom/irlp-speaktime/speaktime status
    sudo -u repeater /home/irlp/custom/irlp-speaktime/speaktime full --dry-run
    sudo -u repeater /home/irlp/custom/irlp-speaktime/speaktime full

The last one keys the radio.

    sudo ./install.sh --timer on      # start the top-of-the-hour announcement
    sudo ./install.sh --timer off     # stop it
    sudo ./install.sh --remove-old    # delete the old custom/scripts/speaktime and speakdate
    sudo ./install.sh --uninstall     # remove irlp-speaktime and its codes

## Settings

`/opt/irlp-speaktime/speaktime.conf`, read on every run, so changes apply immediately.

| Setting | Meaning |
|---|---|
| `NODE`, `CALLSIGN` | used for the ID. A four-digit node is read as two pairs. |
| `HOUR_FORMAT` | `12` or `24` |
| `HOURLY` | `yes` or `no`: a second switch for the hourly announcement |
| `QUIET_START`, `QUIET_END` | `HH:MM`; the hourly announcement is skipped in between. Empty for none. |
| `VOICE` | a flite voice, see `flite -lv` |
| `SPEED` | above 1.0 is slower |
| `VOLUME` | 1.0 is flite's own level, 2.0 about twice as loud; peaks are rounded off, not clipped |
| `ID_TEXT` | replaces the ID sentence, for when flite needs help with a callsign |

## Checking the hourly run

    systemctl list-timers irlp-speaktime.timer
    systemctl status irlp-speaktime.service

The service log shows either nothing (it spoke) or the reason it stayed quiet.

## IRLP log

Each time it keys the transmitter it appends one line to IRLP's own log
(`$LOGFILE`, normally `/home/irlp/log/messages`), in the same format IRLP's scripts use:
`speaktime: hourly time announcement`, or `time requested`, `date requested`, `time and date requested`.
That is what lets irlp-dash (0.6.0 and later) show the reason beside a transmission.
Nothing is written when it stays quiet. `IRLP_LOG=no` in the settings switches it off.

## Tests

    python3 tests/test_phrases.py

Walks every minute of the day in both hour formats and every date of a leap year, and
checks the wording, quiet hours and the stay-quiet rules. Needs no node and no flite.

## License

MIT. See [LICENSE](LICENSE).
