#!/system/bin/sh

## This script is designed to be run by Android's init process, after the boot is finished.
## Modified to add a boot-time NTP clock sync retry loop (see docs/WRITEUP.md, "The clock fix").
## Original behavior is unchanged except for the added block between the boot-animation check
## and launching utwatch.

IFIT_CONFIG_DIRECTORY="/system/opt/icon/etc"
APP_DIRECTORY="/system/opt/icon/bin"

print_log()
{
	log -p d -t 'iFit' $@
}

if [ -e "${IFIT_CONFIG_DIRECTORY}/server.txt" ]; then
	SERVER=$(cat "${IFIT_CONFIG_DIRECTORY}/server.txt")

	if [ "$SERVER" == "wifitest.iconfitness.com" ]; then
		export IFIT_SERVER="wifitest.iconfitness.com"
	else
		export IFIT_SERVER="www.ifit.com"
	fi
fi

print_log "Starting with iFit server: ${IFIT_SERVER}"

if [ $(getprop ifit.startup) == "false" ]; then
	print_log "Not starting UI because ifit.startup==false"
	sleep 5;
	exit 1;
fi

if [ $(getprop init.svc.bootanim) == "stopped" ]; then
	print_log "Syncing clock via NTP before launch..."
	i=0
	while [ $i -lt 6 ]; do
		${APP_DIRECTORY}/time-sync.sh
		if [ $? -eq 0 ]; then
			print_log "Clock sync succeeded on attempt $((i+1))"
			break
		fi
		print_log "Clock sync attempt $((i+1)) failed, retrying in 5s..."
		i=$((i+1))
		sleep 5
	done

	print_log "Launching utwatch..."
	cd ${APP_DIRECTORY}
	logwrapper ./utwatch
	exit 0;
else
	print_log "Waiting for boot animation to finish..."
	sleep 3;
	exit 1;
fi
