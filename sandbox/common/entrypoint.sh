#!/bin/sh
# Experiment: whether running dockerd once at a sandbox's start makes its later runs fast. Then CMD, as before.
/usr/local/libexec/docker/dockerd --help >/dev/null 2>&1 || :
exec "$@"
