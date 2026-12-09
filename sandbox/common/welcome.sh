#!/usr/bin/env bash
# TunnelD Twin Crews, in bash. Loops until Ctrl+C; --once draws the mark in place a single time and exits;
# --motd [FILE] draws it once beside a MOTD (default /etc/motd), or prints the MOTD alone when the terminal is too
# narrow or short for both.
# Any bash, macOS's 3.2 included; bash 5's $EPOCHREALTIME keeps the timing exact, and without it each frame sleeps its length.

MARK=(
	'      ########      '
	'    ####++++####    '
	'  ###+++    +++###  '
	' ###++        ++### '
	'##+++          +++##'
	'##+++   @@@@   +++##'
	'##+++   @@@@   +++##'
	'##+++  ======  +++##'
	'##+++ ======== +++##'
	'##++============++##'
	'   ==============   '
)

# The tick each cell appears at (-1: blank): the legs rise first, then the crown sweeps over, then the
# opening and floor fill in from the top down. Precomputed, as bash has no atan2.
ARRIVAL=(
	'-1 -1 -1 -1 -1 -1 21 22 23 24 24 23 22 21 -1 -1 -1 -1 -1 -1'
	'-1 -1 -1 -1 19 20 20 21 22 23 23 22 21 20 20 19 -1 -1 -1 -1'
	'-1 -1 16 17 18 18 19 20 -1 -1 -1 -1 20 19 18 18 17 16 -1 -1'
	'-1 15 15 15 16 16 -1 -1 -1 -1 -1 -1 -1 -1 16 16 15 15 15 -1'
	'13 13 13 13 13 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 13 13 13 13 13'
	'11 11 11 11 11 -1 -1 -1 24 24 24 24 -1 -1 -1 11 11 11 11 11'
	'9 9 9 9 9 -1 -1 -1 26 26 26 26 -1 -1 -1 9 9 9 9 9'
	'7 7 7 7 7 -1 -1 28 28 28 28 28 28 -1 -1 7 7 7 7 7'
	'5 5 5 5 5 -1 31 31 31 31 31 31 31 31 -1 5 5 5 5 5'
	'2 2 2 2 33 33 33 33 33 33 33 33 33 33 33 33 2 2 2 2'
	'-1 -1 -1 35 35 35 35 35 35 35 35 35 35 35 35 35 35 -1 -1 -1'
)

TICKS=48       # one loop
SETTLED=36     # the first tick with every cell drawn
FRAME_US=45000 # 45 ms a tick

# Sets rgb to a glyph's truecolor, or empty with NO_COLOR set. No subshell: render calls it per color change.
color() {
	rgb=''
	[[ -n ${NO_COLOR:-} ]] && return
	case $1 in
	'#') rgb='68;112;178' ;;
	'+') rgb='63;182;220' ;;
	'@') rgb='248;253;255' ;;
	'=') rgb='43;157;209' ;;
	'*') rgb='206;249;255' ;;
	esac
}

# Every frame rendered once up front, each a single string of lines joined by \r\n, so playback only prints.
declare -a FRAMES
render() {
	local tick y x glyph start last out line rgb
	local -a starts
	for ((tick = 0; tick < TICKS; tick++)); do
		out='' last=''
		for ((y = 0; y < ${#MARK[@]}; y++)); do
			read -ra starts <<<"${ARRIVAL[y]}"
			line=${MARK[y]}
			for ((x = 0; x < ${#line}; x++)); do
				glyph=${line:x:1} start=${starts[x]}
				if [[ $glyph == ' ' ]] || ((tick < start)); then
					glyph=' '
				elif ((tick == start)) && [[ $glyph == [#+] ]]; then
					glyph='*'
				fi
				if [[ $glyph != ' ' && $glyph != "$last" ]]; then
					color "$glyph"
					[[ -n $rgb ]] && out+=$'\e[38;2;'"${rgb}m"
					last=$glyph
				fi
				out+=$glyph
			done
			((y < ${#MARK[@]} - 1)) && out+=$'\r\n'
		done
		FRAMES[tick]=$out
	done
}

now_us() {
	if [[ -n ${EPOCHREALTIME:-} ]]; then
		local t=${EPOCHREALTIME/[.,]/}
		echo $((10#$t))
	else
		echo $(($(date +%s) * 1000000))
	fi
}

# The frame due now, by the clock; with no clock finer than a second, simply the next one.
next_step() {
	if [[ -n ${EPOCHREALTIME:-} ]]; then
		echo $((($(now_us) - $1) / FRAME_US))
	else
		echo $(($2 + 1))
	fi
}

# Sleeps until begin + (step+1) frames, or one frame's length when there's no clock to schedule on.
wait_next() {
	local begin=$1 step=$2 left
	if [[ -n ${EPOCHREALTIME:-} ]]; then
		left=$((begin + (step + 1) * FRAME_US - $(now_us)))
		((left > 0)) || return
	else
		left=$FRAME_US
	fi
	sleep "$(printf '%d.%06d' $((left / 1000000)) $((left % 1000000)))"
}

play_loop() {
	local begin step
	trap 'printf "\e[0m\e[?25h\e[?1049l"; exit 0' INT TERM
	printf '\e[?1049h\e[?25l'
	begin=$(now_us) step=0
	while :; do
		printf '\e[H%s' "${FRAMES[step % TICKS]}"
		wait_next "$begin" "$step"
		step=$(next_step "$begin" "$step")
	done
}

# Input typed while the mark plays stays queued for the shell, unechoed, so it can't land in the frames.
TTY_STATE=''
quiet() {
	TTY_STATE=$(stty -g 2>/dev/null) && stty -echo 2>/dev/null
}
unquiet() {
	[[ -n $TTY_STATE ]] && stty "$TTY_STATE" 2>/dev/null
}

# Inline, for a login: draws frames 0..SETTLED in place, rewinding over the mark's own lines, and leaves it drawn.
play_once() {
	local begin step=0 up=$((${#MARK[@]} - 1))
	trap 'unquiet; printf "\e[0m\e[?25h\n"; exit 0' INT TERM
	quiet
	printf '\e[?25l'
	begin=$(now_us)
	printf '%s' "${FRAMES[0]}"
	while ((step < SETTLED)); do
		wait_next "$begin" "$step"
		step=$(next_step "$begin" "$step")
		((step > SETTLED)) && step=$SETTLED
		printf '\r\e[%dA%s' "$up" "${FRAMES[step]}"
	done
	printf '\e[0m\e[?25h\n'
	unquiet
}

GAP='   ' # between the mark and the MOTD

# The MOTD's lines, its escapes dropped with NO_COLOR, and its widest line in columns.
declare -a MOTD
MOTD_WIDTH=0
load_motd() {
	local line plain
	while IFS= read -r line || [[ -n $line ]]; do
		plain=$(printf '%s' "$line" | sed $'s/\x1b\\[[0-9;]*m//g')
		[[ -n ${NO_COLOR:-} ]] && line=$plain
		MOTD[${#MOTD[@]}]=$line
		((${#plain} > MOTD_WIDTH)) && MOTD_WIDTH=${#plain}
	done <"$1"
}

# Every frame again, now with the MOTD's line beside each of the mark's: rows the taller of the two, the mark's
# column padded to its width where the MOTD runs longer.
side_by_side() {
	local tick y rows=${#MOTD[@]} blank line out
	local -a lines
	((rows < ${#MARK[@]})) && rows=${#MARK[@]}
	blank=$(printf '%*s' "${#MARK[0]}" '')
	for ((tick = 0; tick < TICKS; tick++)); do
		lines=()
		while IFS= read -r line; do lines[${#lines[@]}]=${line%$'\r'}; done <<<"${FRAMES[tick]}"
		out=''
		for ((y = 0; y < rows; y++)); do
			out+="${lines[y]:-$blank}"$'\e[0m'"$GAP${MOTD[y]:-}"
			((y < rows - 1)) && out+=$'\r\n'
		done
		FRAMES[tick]=$out
	done
	ROWS=$rows
}

# The terminal's rows and columns: stty, then $LINES and $COLUMNS, then 24 by 80.
terminal_size() {
	local size
	size=$(stty size 2>/dev/null) && [[ $size == [1-9]*' '[1-9]* ]] && { echo "$size"; return; }
	echo "${LINES:-24} ${COLUMNS:-80}"
}

# Inline frames 0..SETTLED of whatever FRAMES holds, ROWS lines tall, rewinding over them; the last stays drawn.
play_rows() {
	local begin step=0 up=$((ROWS - 1))
	trap 'unquiet; printf "\e[0m\e[?25h\n"; exit 0' INT TERM
	quiet
	printf '\e[?25l'
	begin=$(now_us)
	printf '%s' "${FRAMES[0]}"
	while ((step < SETTLED)); do
		wait_next "$begin" "$step"
		step=$(next_step "$begin" "$step")
		((step > SETTLED)) && step=$SETTLED
		printf '\r\e[%dA%s' "$up" "${FRAMES[step]}"
	done
	printf '\e[0m\e[?25h\n'
	unquiet
}

# A pty can start with no size, or a default one, and get its viewer's just after the shell starts. Polls stty for up
# to 100 ms until the size is at least ROWS by COLS or has held still, then answers as terminal_size does. With no
# tty there's nothing to wait for.
settled_size() {
	local need_rows=$1 need_cols=$2 size last='' rows cols begin tries=0
	begin=$(now_us)
	while size=$(stty size 2>/dev/null); do
		if [[ $size == [1-9]*' '[1-9]* ]]; then
			read -r rows cols <<<"$size"
			((rows >= need_rows && cols >= need_cols)) && break
			[[ $size == "$last" ]] && break
			last=$size
		fi
		((++tries >= 8)) && break
		[[ -n ${EPOCHREALTIME:-} ]] && (($(now_us) - begin >= 100000)) && break
		sleep 0.01
	done
	terminal_size
}

case ${1:-} in
--once)
	render
	play_once
	;;
--motd)
	file=${2:-/etc/motd}
	[[ -r $file ]] || exit 1
	load_motd "$file"
	# The mark plays only beside the MOTD. Narrower, or too short for the frames, which would scroll and miss the
	# rewind: the MOTD alone.
	need_cols=$((${#MARK[0]} + ${#GAP} + MOTD_WIDTH))
	need_rows=$((${#MOTD[@]} > ${#MARK[@]} ? ${#MOTD[@]} + 1 : ${#MARK[@]} + 1))
	read -r rows cols <<<"$(settled_size "$need_rows" "$need_cols")"
	if ((cols >= need_cols && rows >= need_rows)); then
		render
		side_by_side
		play_rows
	else
		printf '%s\n' "${MOTD[@]}"
	fi
	;;
*)
	render
	play_loop
	;;
esac
