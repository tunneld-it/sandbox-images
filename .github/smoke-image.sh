# What sandbox:nix carries, run in it: docker run --rm -i --entrypoint /bin/bash <image> -s < smoke-image.sh. Each
# tool answers, the users, groups, setuid helpers and shims are as the image makes them, and an interactive shell
# shows the MOTD once.
set -e
python3 --version; python --version; pip --version | cut -c1-40; node --version; npm --version; git --version | head -1
curl --version | head -1; ps --version; jq --version; ss --version | head -1; ip -V; lsof -v 2>&1 | grep -q revision
file --version | head -1; s3fs --version | head -1; bindfs --version | head -1; fusermount3 --version
test -u /usr/bin/fusermount3; test -u /usr/bin/newuidmap; test -u /usr/bin/newgidmap
test "$(id -u node):$(id -g node):$(id -u python):$(id -g python):$(id -u docker):$(id -g docker)" = 1000:1000:1001:1001:1002:1002
id -nG node | grep -qw docker; id -nG python | grep -qw docker
iptables --version; nft --version; docker --version; dockerd --version; docker buildx version | cut -c1-40; docker compose version
podman --version; criu --version | head -1; pasta --version | head -1; tini --version; nix --version
test "$(/usr/local/bin/sandbox echo ok)" = ok
test "$(TUNNELD_HOOK=run TUNNELD_HOOK_RUN_HOOK_PAYLOAD=c2VjcmV0 /etc/tunneld/hooks.d/50-tunneld run 2>&1)" = 'TUNNELD_HOOK=run TUNNELD_HOOK_MICROVM_ID= TUNNELD_HOOK_RUN_HOOK_PAYLOAD=8 bytes'
test "$(readlink -f "$(command -v dockerd)")" = /usr/local/bin/dockerd; test "$(readlink -f "$(command -v podman)")" = /usr/local/bin/podman
for user in node python docker; do grep -q "^$user:" /etc/subuid && grep -q "^$user:" /etc/subgid; done
! grep -qE '@[A-Z]+@|\{[A-Z]\}' /etc/motd
test -z "$(bash -c true)"; test -z "$(ENV=/etc/shrc sh -c true)"
bash -i -c true 2>/dev/null | grep -q 'tunneld.it sandbox'
ENV=/etc/shrc sh -i -c true 2>/dev/null | grep -q 'tunneld.it sandbox'
test "$(bash -l -i -c true 2>/dev/null | grep -c 'tunneld.it sandbox')" = 1
test -z "$(MOTD_SHOWN=1 bash -i -c true 2>/dev/null)"
su node -c 'ls /home/python/.local/bin'; su python -c 'ls /home/node/.local/bin'
curl -fsS -o /dev/null https://cache.nixos.org/nix-cache-info && echo tls-ok
nix eval --expr '1 + 1'
# What the MOTD says installs more: nix profile add, as root, then the program by name, as root and as a user.
nix profile add nixpkgs#hello
hello | grep -q 'Hello, world!'
su node -c hello | grep -q 'Hello, world!'
echo smoke: everything answers
