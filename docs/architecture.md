# Architecture

## Request and operations flow

```text
Client
  |
  | HTTP on the configured Nginx port
  v
Nginx reverse proxy
  |
  | loopback only: configured bind host and app port
  v
Gunicorn systemd service (webapp user)
  |
  v
Flask: / and /health

UFW: permits configured SSH and Nginx ports
SSH: ED25519 key authentication; password authentication disabled
cron -> webapp-monitor -> resource thresholds, /health, timestamped log
```

```mermaid
flowchart TD
    Client -->|HTTP| UFW
    UFW --> Nginx
    Nginx -->|loopback| Gunicorn
    Gunicorn --> Flask
    Flask --> Root[/ and /health]
    Cron --> Monitor[monitor.sh]
    Monitor --> Proc[CPU, RAM, disk]
    Monitor --> Health[/health]
    Monitor --> Log[monitor log]
    SSHClient -->|key only| SSH[sshd]
```

## Components

| Component | Responsibility | Configuration |
|---|---|---|
| Flask | Returns application metadata and a health response | `/etc/webapp/app.conf`, `/etc/webapp/.env` |
| Gunicorn | Runs Flask as the unprivileged `webapp` account | `configs/webapp.service` |
| Nginx | Reverse proxies HTTP to the loopback-only Gunicorn listener | `configs/nginx-webapp.conf`; rendered from `.env` |
| UFW | Allows the configured SSH and HTTP listener ports | Provisioning rules; `iptables-legacy` backend |
| OpenSSH | Allows key authentication and rejects password authentication | `configs/sshd-hardening.conf` |
| Monitor | Checks CPU, RAM, root filesystem, and `/health` | `.env`, `/etc/webapp/monitor.conf` |
| cron | Runs the monitor at the configured interval | `/etc/cron.d/webapp-monitor` |
| systemd | Starts and restarts the app, Nginx, SSH, and cron | `webapp.service` and OS service units |

Application secrets are not required for this demo. The live environment file is host-local and excluded from Git. Gunicorn binds only to loopback; external HTTP traffic enters through Nginx and UFW.
