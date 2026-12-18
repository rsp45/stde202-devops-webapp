# Architecture

## Request and operations flow

![System architecture and request path](assets/architecture.png)

```mermaid
flowchart LR
    Client[Client / Browser] --> DNS[nip.io DNS]
    DNS -->|IPv4 address| Client
    Client -->|TCP port 80| UFW[UFW: allow 22, 80, 443]
    UFW --> Nginx[Nginx reverse proxy :80]
    Nginx -->|127.0.0.1:8000| Gunicorn[Gunicorn, systemd, webapp]
    Gunicorn --> Flask[Flask: / and /health]
    Config[/etc/webapp config/] --> Gunicorn
    Config --> Monitor[monitor.sh]
    Cron[Cron, 5 min] --> Monitor
    Monitor --> Log[/var/log/webapp/monitor.log]
    Monitor --> Health[/health]
    SSHClient[Admin client] -->|ED25519 key| SSH[sshd]
```

## Components

| Component | Responsibility | Configuration |
|---|---|---|
| Flask | Returns application metadata and a health response | `/etc/webapp/app.conf`, `/etc/webapp/.env` |
| Gunicorn | Runs Flask as the unprivileged `webapp` account | `configs/webapp.service` |
| Nginx | Reverse proxies HTTP to the loopback-only Gunicorn listener | `configs/nginx-webapp.conf`; rendered from `.env` |
| UFW | Allows SSH TCP/22, HTTP TCP/80, and HTTPS TCP/443 | Provisioning rules using the host backend |
| OpenSSH | Allows key authentication and rejects password authentication | `configs/sshd-hardening.conf` |
| Monitor | Checks CPU, RAM, root filesystem, and `/health` | `.env`, `/etc/webapp/monitor.conf` |
| cron | Runs the monitor every five minutes | `/etc/cron.d/webapp-monitor` |
| systemd | Starts and restarts application and operating system services | `webapp.service` and OS service units |

The firewall defaults to deny inbound traffic and allow outbound traffic. TCP/443
is permitted for HTTPS readiness, but this WSL deployment has no TLS certificate
or Nginx TLS listener. Application secrets are not required for this demo. The
live environment file is host-local and excluded from Git. Gunicorn binds only
to loopback; external HTTP traffic enters through Nginx and UFW.
