#!/usr/bin/env bash
# Checks a built sandbox image the way a microVM runs it: ENTRYPOINT and CMD, stdin closed. It answers the ready hook
# but never posts run, so tunneld mints no tunnel. Usage: check-image.sh <image>
set -euo pipefail

image=$1
name="check-image-$$"

fail() {
  echo "::error title=check-image::$*"
  exit 1
}

# tunneld's stderr, where hook lines go, and its log in the cache dir.
log() {
  docker logs "$name" 2>&1
  docker exec "$name" find /root/.cache/tunneld -name '*.log' -exec cat {} + 2>/dev/null || true
}

cfg=$(docker image inspect "$image" --format '{{json .Config}}')
jq -e '.Entrypoint == ["/usr/local/bin/tunneld", "--"]' <<<"$cfg" >/dev/null ||
  fail "Entrypoint is $(jq -c .Entrypoint <<<"$cfg")"
jq -e '.Cmd == ["/usr/local/bin/sandbox"]' <<<"$cfg" >/dev/null || fail "Cmd is $(jq -c .Cmd <<<"$cfg")"
for kv in TUNNELD_HOOKS_ADDR=0.0.0.0:32768 SHELL=/bin/bash TUNNELD_SILENT=1 TUNNELD_ORIGINS=-; do
  jq -e --arg kv "$kv" '.Env | index($kv)' <<<"$cfg" >/dev/null || fail "Env has no $kv"
done
# tunneld's default provider stands, and nothing of libtunnel's is left.
stale=$(jq -r '.Env[] | select(test("^(TUNNELD_PROVIDER|TUNNELD_RECORD_ID|TUNNELD_READY_ON_CONNECT|LIBTUNNEL_[A-Z_]*)="))' <<<"$cfg")
[ -z "$stale" ] || fail "Env still sets: $(tr '\n' ' ' <<<"$stale")"
echo "config: Entrypoint, Cmd, TUNNELD_HOOKS_ADDR, SHELL, TUNNELD_SILENT and TUNNELD_ORIGINS as intended; no provider or LIBTUNNEL_* set"

s3fs=$(docker run --rm --entrypoint s3fs "$image" --version | head -1)
grep -q "V1\.95" <<<"$s3fs" || fail "s3fs is $s3fs"
echo "s3fs: $s3fs"

out=$(docker run --rm "$image" echo ok)
[ "$out" = ok ] || fail "docker run <image> echo ok printed: $out"
echo "docker run <image> <cmd>: runs the command"

trap 'docker stop -t 1 "$name" >/dev/null 2>&1 || true' EXIT
docker run -d --rm --name "$name" "$image" </dev/null >/dev/null

code=000
for _ in $(seq 30); do
  code=$(docker exec "$name" curl -s -o /dev/null -w '%{http_code}' -X POST \
    http://127.0.0.1:32768/aws/lambda-microvms/runtime/v1/ready || true)
  [ "$code" = 200 ] && break
  sleep 1
done
[ "$code" = 200 ] || fail "POST ready answered $code; tunneld's log: $(log | tail -20)"
log | grep -q 'hooks.d/50-tunneld ready: TUNNELD_HOOK=ready' || fail "hooks.d/50-tunneld didn't run: $(log | tail -20)"
log | grep -q 'hook=ready status=200 scripts=1' || fail "ready wasn't answered by one script: $(log | tail -20)"
echo "ready hook: 200, answered by hooks.d/50-tunneld"

# TUNNELD_ORIGINS=-: no origin served and no fallback to the shell as one; the shell runs as the agent shell.
log | grep -q 'tunneld starting.* origins=0' || fail "tunneld didn't start with no origins: $(log | grep 'tunneld starting')"
if log | grep -q "exposing this machine's shell"; then
  fail "tunneld fell back to serving the shell"
fi
log | grep -q 'serving the agent shell' || fail "tunneld runs no agent shell"
echo "origins: none served, no shell fallback; agent shell running"

sleep 5
[ "$(docker inspect -f '{{.State.Running}}' "$name")" = true ] || fail "the container exited"
pid1=$(docker exec "$name" cat /proc/1/comm)
[ "$pid1" = tini ] || fail "PID 1 is $pid1, not tini"
if docker exec "$name" pgrep -x bash >/dev/null; then
  fail "bash is running"
fi
echo "ENTRYPOINT and CMD, stdin closed: still up, PID 1 is tini, no bash"

docker exec "$name" bash -c '(sleep 1 &)'
sleep 4
zombies=$(docker exec "$name" ps -eo stat= | grep -c '^Z' || true)
[ "$zombies" = 0 ] || fail "$zombies zombie(s) left after an orphan exited"
echo "orphan: reaped"

# Before any run hook, tunneld must not have started a tunnel: libtunnel's first lines, or the cloudflared engine's
# (its supervisor's, bridged at debug, and the tunnel's cache).
if log | grep -E 'fetching tunnel spec|fetched tunnel spec|starting tunnel|minting|"component":"tunnel"|Connecting via http2|cached the tunnel'; then
  fail "tunneld minted a tunnel before a run hook"
fi
echo "minted: nothing"

start=$(date +%s)
docker stop -t 10 "$name" >/dev/null
trap - EXIT
secs=$(($(date +%s) - start))
[ "$secs" -le 5 ] || fail "docker stop took ${secs}s"
echo "docker stop: ${secs}s"
