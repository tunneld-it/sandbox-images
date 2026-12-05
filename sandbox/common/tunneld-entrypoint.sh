#!/bin/sh
# What tunneld hands its process to, in a sandbox image and in a local microVM alike:
# ENTRYPOINT ["/usr/local/bin/tunneld", "--", "/tunneld-entrypoint.sh"]. PID 1 from here on, so what it runs must reap
# the orphans it's given and never exit: PID 1's exit ends the machine. It runs its arguments, the image's CMD, or bash.
[ "$#" -gt 0 ] || set -- /bin/bash
exec "$@"
