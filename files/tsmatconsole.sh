#!/bin/sh

INITFILE=/etc/init.d/tsmatconsole
SERVICE_PID_FILE=/var/run/tsmatconsole.pid
APP=$0

usage() {
    echo "Usage: $APP [ COMMAND ]"
    doexit
}

callinit() {
    [ -x "$INITFILE" ] || {
        echo "No init file '$INITFILE'"
        return 1
    }
    "$INITFILE" "$1"
    RETVAL=$?
}

run() {
    uci set tsmatconsole.debug.enable='0'
    uci commit
    /usr/bin/lua /usr/lib/lua/tsmatconsole/app.lua
    RETVAL=$?
}

debug() {
    /etc/init.d/tsmatconsole stop

    uci set tsmatconsole.debug.enable='1'
    uci commit

    echo "----------------------------"
    echo "|  Tsmatconsole debug started |"
    echo "----------------------------"

    /usr/bin/lua /usr/lib/lua/tsmatconsole/app.lua
    RETVAL=$?
}

doexit() {
    exit $RETVAL
}

[ -n "$INCLUDE_ONLY" ] && return

CMD="$1"
[ -z "$CMD" ] && {
    run
    doexit
}
shift

case "$CMD" in
    start|stop|restart|reload)
        callinit "$CMD"
        ;;
    debug)
        debug
        ;;
    help)
        usage
        ;;
    *)
        RETVAL=1
        usage
        ;;
esac

doexit