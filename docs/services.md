# Services

Red Spice has no init system of its own - a proot guest can't be PID 1 anyway. Instead, `rs-svc` supervises long-running services runit-style, when you want them.

## Layout

```
/etc/rs/sv/<name>/run     # start script (runit 'run')
/etc/rs/sv/<name>/supervise/
/run/rs-svc/runsvdir.pid  # supervisor pid
```

## Usage

```sh
apk add rs-svc          # pulls in runit

rs-svc add web /usr/bin/busybox httpd -f -p 8080
rs-svc up               # start the supervisor (all services)
rs-svc status           # show service states
rs-svc restart web
rs-svc down             # stop the supervisor
rs-svc rm web
```

Inside a Red Spice shell the supervisor only runs while you keep it up (in proot there is no boot). For chroot/native installs you can start it from `/etc/profile.d` or your own entrypoint.

## Writing a service by hand

```sh
mkdir -p /etc/rs/sv/web
cat >/etc/rs/sv/web/run <<'EOF'
#!/bin/sh
exec 2>&1
exec /usr/bin/busybox httpd -f -p 8080
EOF
chmod +x /etc/rs/sv/web/run
rs-svc up
```

Add a `log/run` to capture output:

```sh
mkdir -p /etc/rs/sv/web/log
cat >/etc/rs/sv/web/log/run <<'EOF'
#!/bin/sh
exec svlogd -t /var/log/web
EOF
chmod +x /etc/rs/sv/web/log/run
rs-svc logs web
```
