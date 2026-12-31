#!/bin/sh
# Custom Xray autostart + per-device transparent proxy (TCP REDIRECT).
# Required config: /etc/storage/xray.json (never shipped in firmware).
# Optional /etc/storage/xray_custom.conf overrides:
#   PHONE_IP=192.168.123.213
#   PHONE_MAC=aa:bb:cc:dd:ee:ff   (if set, match by MAC instead of IP)
#   PORT=12345
BIN=/usr/bin/v2ray
CFG=/etc/storage/xray.json
CONF=/etc/storage/xray_custom.conf
PIDF=/tmp/xray_custom.pid
WDPIDF=/tmp/xray_custom_wd.pid
FAILF=/tmp/xray_custom_fail
CHAIN=XRAY_CUSTOM
PHONE_IP=192.168.123.213
PHONE_MAC=
PORT=12345
# shellcheck disable=SC1090
[ -f "$CONF" ] && . "$CONF"

log() { logger -t xray_custom "$1"; }

xray_running() {
	[ -f "$PIDF" ] || return 1
	pid=$(cat "$PIDF" 2>/dev/null)
	[ -n "$pid" ] && [ -d "/proc/$pid" ] || return 1
	tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -q xray.json
}

start_xray() {
	xray_running && return 0
	if [ ! -f "$CFG" ]; then
		[ -f "$FAILF" ] || log "no $CFG, skip"
		touch "$FAILF"
		return 1
	fi
	if ! "$BIN" run -test -c "$CFG" >/dev/null 2>&1; then
		[ -f "$FAILF" ] || log "config test failed for $CFG"
		touch "$FAILF"
		return 1
	fi
	rm -f "$FAILF"
	"$BIN" run -c "$CFG" >/tmp/xray_custom.log 2>&1 &
	echo $! > "$PIDF"
	sleep 2
	if xray_running; then
		log "xray started, pid $(cat "$PIDF")"
	else
		log "xray failed to start, see /tmp/xray_custom.log"
		return 1
	fi
}

rules() {
	[ -f "$CFG" ] || return 0
	iptables -t nat -N "$CHAIN" 2>/dev/null
	iptables -t nat -F "$CHAIN"
	for net in 0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 \
		169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/4 240.0.0.0/4; do
		iptables -t nat -A "$CHAIN" -d "$net" -j RETURN
	done
	iptables -t nat -A "$CHAIN" -p tcp -j REDIRECT --to-ports "$PORT"
	while iptables -t nat -D PREROUTING -s "$PHONE_IP" -p tcp -j "$CHAIN" 2>/dev/null; do :; done
	if [ -n "$PHONE_MAC" ]; then
		while iptables -t nat -D PREROUTING -m mac --mac-source "$PHONE_MAC" -p tcp -j "$CHAIN" 2>/dev/null; do :; done
		iptables -t nat -I PREROUTING 1 -m mac --mac-source "$PHONE_MAC" -p tcp -j "$CHAIN"
	else
		iptables -t nat -I PREROUTING 1 -s "$PHONE_IP" -p tcp -j "$CHAIN"
	fi
}

install_hook() {
	hook=/etc/storage/post_iptables_script.sh
	[ -f "$hook" ] || printf '#!/bin/sh\n' > "$hook"
	grep -q xray_custom "$hook" 2>/dev/null || echo '/usr/bin/xray_custom.sh rules' >> "$hook"
	chmod +x "$hook"
}

watchdog() {
	if [ -f "$WDPIDF" ] && kill -0 "$(cat "$WDPIDF" 2>/dev/null)" 2>/dev/null; then
		return 0
	fi
	( while :; do start_xray; rules; sleep 60; done ) >/dev/null 2>&1 &
	echo $! > "$WDPIDF"
}

stop_all() {
	[ -f "$WDPIDF" ] && kill "$(cat "$WDPIDF" 2>/dev/null)" 2>/dev/null
	rm -f "$WDPIDF"
	if xray_running; then kill "$(cat "$PIDF")" 2>/dev/null; fi
	rm -f "$PIDF"
	while iptables -t nat -D PREROUTING -s "$PHONE_IP" -p tcp -j "$CHAIN" 2>/dev/null; do :; done
	if [ -n "$PHONE_MAC" ]; then
		while iptables -t nat -D PREROUTING -m mac --mac-source "$PHONE_MAC" -p tcp -j "$CHAIN" 2>/dev/null; do :; done
	fi
	iptables -t nat -F "$CHAIN" 2>/dev/null
	iptables -t nat -X "$CHAIN" 2>/dev/null
}

case "$1" in
	start)
		install_hook
		start_xray
		rules
		watchdog
		;;
	rules)
		rules
		;;
	stop)
		stop_all
		;;
	restart)
		stop_all
		sleep 1
		install_hook
		start_xray
		rules
		watchdog
		;;
	*)
		echo "usage: $0 {start|stop|restart|rules}"
		;;
esac
