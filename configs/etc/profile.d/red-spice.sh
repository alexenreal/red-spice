# Red Spice shell defaults

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export EDITOR="${EDITOR:-vi}"
export PS1='redspice:\w\# '

alias apk-up='apk update && apk upgrade'

# show the banner on interactive shells
case $- in
*i*)
	[ -s /etc/motd ] && cat /etc/motd
	;;
esac
