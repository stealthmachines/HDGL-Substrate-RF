# LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
# their original licensing. All other files at time of publication of this
# repo remain property of ZCHG.org persuant but not limited to -
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# This repo does not have the authority to usurp its parent licensing, that
# of
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# same_syms.py BIOS.map UEFI.map: every symbol of the BIOS payload sits at the
# same address in the UEFI door's payload (the modules on the stick are built
# against the BIOS payload's map), the door's own two (fb_wd, fb_tick) aside.
import re, sys
def syms(p):
    d = {}
    for l in open(p, errors="replace"):
        m = re.match(r"\s*([0-9A-Fa-f]+)\s+([0-9A-Fa-f]+)\s+(\S+)\s*$", l)
        if m: d[m.group(3)] = m.group(1)
    return d
a, b = syms(sys.argv[1]), syms(sys.argv[2])
bad = [k for k in a if k in b and a[k] != b[k]]
gone = [k for k in a if k not in b and not k.startswith("ov_bios13.")]
own = [k for k in b if k not in a]
if bad or gone or not a:
    print("  UEFI payload: symbols moved", bad[:8], "missing", gone[:8]); sys.exit(1)
print("  UEFI payload: all %d symbols where the BIOS payload has them (its own: %s)" % (len(a), ", ".join(sorted(own))))
