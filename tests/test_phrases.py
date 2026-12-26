#!/usr/bin/env python3
"""Off-node checks: every minute and every date produces clean, speakable text."""
import datetime, importlib.machinery, importlib.util, os, re, sys

path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "speaktime")
loader = importlib.machinery.SourceFileLoader("speaktime", path)
st = importlib.util.module_from_spec(importlib.util.spec_from_loader("speaktime", loader))
loader.exec_module(st)

def at(h, m, d="2026-12-23"):
    return datetime.datetime.strptime("%s %02d:%02d" % (d, h, m), "%Y-%m-%d %H:%M")

cfg = dict(st.DEFAULTS)
clean = re.compile(r"^[A-Za-z' ,.]+$")
n = 0
for fmt in ("12", "24"):
    seen = set()
    for h in range(24):
        for m in range(60):
            t = st.time_text(at(h, m), fmt); n += 1
            assert clean.match(t), t
            seen.add(t)
    assert len(seen) == 1440, (fmt, len(seen))   # every minute sounds different
day = datetime.date(2028, 1, 1)                    # leap year
for i in range(366):
    t = st.date_text(datetime.datetime.combine(day + datetime.timedelta(i), datetime.time())); n += 1
    assert clean.match(t), t

eq = lambda a, b: (_ for _ in ()).throw(AssertionError("%r != %r" % (a, b))) if a != b else None
eq(st.time_text(at(20, 22), "12"), "The time is eight twenty two P M.")
eq(st.time_text(at(8, 7), "12"), "The time is eight oh seven A M.")
eq(st.time_text(at(20, 0), "12"), "The time is eight o'clock P M.")
eq(st.time_text(at(0, 5), "12"), "The time is twelve oh five A M.")
eq(st.time_text(at(12, 0), "12"), "The time is twelve o'clock P M.")
eq(st.time_text(at(20, 7), "24"), "The time is twenty oh seven hours.")
eq(st.time_text(at(20, 0), "24"), "The time is twenty hundred hours.")
eq(st.time_text(at(8, 30), "24"), "The time is zero eight thirty hours.")
eq(st.time_text(at(0, 15), "24"), "The time is zero zero fifteen hours.")
eq(st.time_text(at(0, 0), "24"), "The time is zero hundred hours.")
eq(st.date_text(at(0, 0)), "Wednesday, December twenty third.")
eq(st.date_text(at(0, 0, "2027-01-01")), "Friday, January first.")
eq(st.date_text(at(0, 0, "2027-01-30")), "Saturday, January thirtieth.")
eq(st.date_text(at(0, 0, "2027-01-12")), "Tuesday, January twelfth.")
eq(st.id_text(cfg), "This is I R L P, forty five ninety four. K six A D S.")
eq(st.node_words("4500"), "forty five hundred"); eq(st.node_words("4505"), "forty five oh five")
eq(st.node_words("9990"), "ninety nine ninety"); eq(st.node_words("123"), "one two three")
eq(st.phrase("time", at(20, 22), cfg), "The time is eight twenty two P M.")
eq(st.phrase("date", at(20, 22), cfg), "Wednesday, December twenty third. This is I R L P, forty five ninety four. K six A D S.")
eq(st.phrase("hourly", at(20, 0), cfg), "The time is eight o'clock P M. This is I R L P, forty five ninety four. K six A D S.")
assert st.phrase("full", at(20, 22), cfg).count(".") == 4

q = dict(cfg, QUIET_START="22:00", QUIET_END="07:00")
assert st.in_quiet_hours(at(23, 0), q) and st.in_quiet_hours(at(6, 0), q) and st.in_quiet_hours(at(22, 0), q)
assert not st.in_quiet_hours(at(7, 0), q) and not st.in_quiet_hours(at(21, 0), q)
q2 = dict(cfg, QUIET_START="01:00", QUIET_END="05:00")
assert st.in_quiet_hours(at(1, 0), q2) and not st.in_quiet_hours(at(5, 0), q2)
assert not st.in_quiet_hours(at(3, 0), cfg)

ok = {"enabled": True, "linked": False, "cos": False, "ptt": False}
assert st.hourly_block(at(9, 0), cfg, ok) is None
assert "disabled" in st.hourly_block(at(9, 0), cfg, dict(ok, enabled=False))
assert "linked" in st.hourly_block(at(9, 0), cfg, dict(ok, linked=True))
assert "COS" in st.hourly_block(at(9, 0), cfg, dict(ok, cos=True))
assert "PTT" in st.hourly_block(at(9, 0), cfg, dict(ok, ptt=True))
assert "cannot" in st.hourly_block(at(9, 0), cfg, dict(ok, cos=None))
assert "quiet" in st.hourly_block(at(23, 0), q, ok)
assert "off" in st.hourly_block(at(9, 0), dict(cfg, HOURLY="no"), ok)
assert "cannot" in st.hourly_block(at(9, 0), cfg, dict(ok, enabled=None))

# IRLP log line: IRLP's own format, appended, never created, can be switched off
import tempfile
with tempfile.TemporaryDirectory() as t:
    os.makedirs(os.path.join(t, "log")); os.makedirs(os.path.join(t, "local"))
    logf = os.path.join(t, "log", "messages")
    open(logf, "w").write("Dec 01 2026 08:08:49 -0500 decode: DTMF = 9050\n")
    st.irlp_log(cfg, {"LOCAL": "/nowhere/local", "LOGFILE": logf}, st.LOG_WHY["hourly"])
    st.irlp_log(cfg, {"LOCAL": os.path.join(t, "local"), "LOGFILE": ""}, st.LOG_WHY["time"])
    st.irlp_log(dict(cfg, IRLP_LOG="no"), {"LOCAL": "x", "LOGFILE": logf}, "not written")
    st.irlp_log(cfg, None, "no environment")
    st.irlp_log(cfg, {"LOCAL": "x", "LOGFILE": logf + ".missing"}, "x")
    assert not os.path.exists(logf + ".missing")
    got = open(logf).read().splitlines()
    assert len(got) == 3, got
    stamp = r"^\w{3} \d\d \d{4} \d\d:\d\d:\d\d [+-]\d{4} speaktime: "
    assert re.match(stamp + "hourly time announcement$", got[1]), got[1]
    assert re.match(stamp + "time requested$", got[2]), got[2]
assert set(st.LOG_WHY) == {"hourly", "time", "date", "full"}
print("OK - %d phrases checked" % n)
