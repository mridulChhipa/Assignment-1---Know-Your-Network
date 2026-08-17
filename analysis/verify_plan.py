"""
B2 completeness check - RUN THIS LAST.

netlab_gen.py picks its plants deterministically from sha256(ROLL + salt), so
the set of classes in your seed is derivable without looking at any packet.
That is exactly why you should not start here: "working out how many is part of
the job", and the viva asks you to point at a frame in your own capture.

Use it the honest way - after you have hunted with analysis/hunt.py and written
your table, run this to answer one question: did I miss one? If it lists a class
you did not find, go back to the capture and find it. If it lists fewer than you
found, you have found something real that the generator did not plant, which is
a more interesting result.

Usage:
    python analysis/verify_plan.py --roll 2024CS10411
"""

import argparse
import importlib.util
import os
import sys

from _util import REPO

DESCRIPTION = {
    "beacon": "fixed-interval UDP to a high port (the INTERVAL answer)",
    "dns_token": "over-long DNS label under probe.col334.lab (the TOKEN answer)",
    "cleartext_cred": "HTTP POST with username/password in the clear",
    "port_sweep": "burst of SYNs across a contiguous port range",
    "ttl_anomaly": "UDP with a TTL far below its neighbours'",
    "wrong_port": "plaintext HTTP on a TLS port",
}


def load_generator():
    path = os.path.join(REPO, "netlab_gen.py")
    if not os.path.isfile(path):
        sys.exit("netlab_gen.py not found in %s" % REPO)
    spec = importlib.util.spec_from_file_location("netlab_gen", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--roll", required=True)
    ap.add_argument("--found", nargs="*", default=[],
                    help="class names you found by hunting, to diff against")
    args = ap.parse_args()

    gen = load_generator()
    plan = gen.make_plan(args.roll, gen.COURSE_SALT)

    print("\nroll     : %s" % plan["roll"])
    print("SEED_TAG : %s   (must match what the generator printed and what is in your .log)"
          % plan["seed_tag"])
    print("planted  : %d of the 6 possible classes\n" % len(plan["classes"]))

    for cls in plan["classes"]:
        print("  %-16s %s" % (cls, DESCRIPTION[cls]))

    missing = [c for c in plan["classes"] if c not in args.found]
    extra = [c for c in args.found if c not in plan["classes"]]

    if args.found:
        print("")
        if missing:
            print("  MISSED: %s" % ", ".join(missing))
            print("  Go back to the capture and find these before writing the table.")
        if extra:
            print("  You reported %s, which the generator did not plant." % ", ".join(extra))
            print("  Either a false positive, or genuinely something else on your network.")
            print("  Both are worth a sentence.")
        if not missing and not extra:
            print("  Your hunt matches the seed exactly.")
    else:
        print("\n  (Pass --found beacon dns_token ... to diff against what you found.)")

    print("\nThe report block for this roll:")
    print("  ROLL: %s" % plan["roll"])
    print("  SEED_TAG: %s" % plan["seed_tag"])
    print("  TOKEN: <decode it from YOUR capture's DNS query, not from here>")
    print("  INTERVAL: <measure it from YOUR capture's frame timestamps, not from here>")
    print("\nMeasure those two from the packets. The viva is open-submission and you")
    print("will be asked to show the frame.")


if __name__ == "__main__":
    main()
