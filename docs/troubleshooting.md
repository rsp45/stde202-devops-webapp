# Troubleshooting Exercise

## Deliberate failure

To model an application outage, `webapp.service` was deliberately stopped while Nginx remained active. The configured health URL goes through Nginx, so it tests both the reverse proxy and the Gunicorn upstream.

## Diagnostics and observed evidence

The transcript in `command-outputs.log` records the live sequence:

```text
Health HTTP status while stopped: 502
Service state: inactive
WARN health check failed: curl: (22) The requested URL returned error: 502
```

The failure was isolated to the application service. UFW, Nginx, SSH, and cron remained active; the `/health` request reached Nginx but no upstream listener was available. The monitoring script recorded CPU, RAM, disk, and health results and returned non-zero on the failed health probe.

Useful diagnostic commands:

```bash
sudo systemctl status webapp.service nginx.service --no-pager
sudo journalctl -u webapp.service -u nginx.service -n 30 --no-pager
ss -ltnp
curl -i http://127.0.0.1/health
sudo ufw status verbose
```

## Root cause and recovery

Root cause: the systemd-managed Gunicorn process had been intentionally stopped for the exercise. Recovery was `systemctl start webapp.service`, followed by a bounded readiness retry. The first immediate curl raced worker startup and still saw a 502; the next bounded probe returned `{"app":"STDE202 DevOps Web Application","status":"ok"}` and systemd reported the service active. This demonstrates why a service start should be followed by a health check rather than trusting the start command alone.

The app was restored immediately after the exercise. No persistent configuration was changed during the failure test.

## Diagnostic map

- `systemctl status webapp nginx ssh`: unit state
- `journalctl -u webapp -u nginx`: recent service errors
- `ss -ltnp`: listeners and bound addresses
- `nginx -t`: reverse-proxy syntax
- `ufw status verbose`: firewall rules
- `sshd -t` and `sshd -T`: SSH syntax and effective security settings
