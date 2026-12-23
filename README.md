<div align="center">

<img src="https://capsule-render.vercel.app/api?type=waving&amp;color=gradient&amp;customColorList=12,20,25&amp;height=210&amp;text=STDE202%20DevOps&amp;fontSize=48&amp;fontAlignY=35&amp;desc=Production-style%20Flask%20deployment&amp;descAlignY=55&amp;fontColor=ffffff" width="100%" />

</div>

<!-- readme-gen:start:badges -->
<p align="center">
  <a href="https://github.com/rsp45/stde202-devops-webapp"><img alt="GitHub Repo" src="https://img.shields.io/badge/GitHub-stde202--devops--webapp-181717?style=plastic&amp;logo=github"></a>
  <a href="https://github.com/rsp45/stde202-devops-webapp/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/rsp45/stde202-devops-webapp?style=plastic&amp;logo=github&amp;label=release"></a>
  <img alt="Ubuntu" src="https://img.shields.io/badge/Ubuntu-24.04-E95420?style=plastic&amp;logo=ubuntu&amp;logoColor=white">
  <img alt="Python" src="https://img.shields.io/badge/Python-3-3776AB?style=plastic&amp;logo=python&amp;logoColor=white">
  <img alt="Flask" src="https://img.shields.io/badge/Flask-3.1.2-000000?style=plastic&amp;logo=flask&amp;logoColor=white">
  <img alt="Nginx" src="https://img.shields.io/badge/Nginx-009639?style=plastic&amp;logo=nginx&amp;logoColor=white">
</p>
<!-- readme-gen:end:badges -->

A reproducible Ubuntu deployment that turns a small Flask application into a
service system: Gunicorn serves the app, Nginx exposes it, systemd owns the
process, UFW limits network access, and scripts verify every operational layer.

<p align="center">
  <img src="docs/app-screenshot.png" alt="Flask application served through Nginx" width="620">
</p>

<img src="https://capsule-render.vercel.app/api?type=rect&amp;color=gradient&amp;customColorList=12,20,25&amp;height=2" width="100%" />

## What it provides

- **Secure separation**: Gunicorn binds to loopback and runs as the dedicated `webapp` account.
- **Controlled exposure**: UFW denies inbound traffic by default and allows configured SSH, HTTP, and HTTPS ports.
- **Operational verification**: checks HTTP, listeners, DNS, firewall rules, SSH policy, and systemd services.
- **Scheduled monitoring**: cron runs health and resource checks every five minutes.
- **Evidence-based reporting**: includes architecture, captured command output, and illustrated PDF/DOCX reports.

## Quick start

Use an Ubuntu 24.04 VM with systemd and internet access, and sign in as a
non-root administrator with `sudo`. Before provisioning, confirm that the
administrator's public key is in `~/.ssh/authorized_keys`; keep the current SSH
session open until key-based login is verified from a second session.

Clone the repository on the VM and run:

```bash
git clone https://github.com/rsp45/stde202-devops-webapp.git
cd stde202-devops-webapp
sudo bash scripts/setup.sh
sudo bash scripts/verify.sh
```

Setup uses the user who invoked `sudo`. If running from a root console, set
`ADMIN_USER` to the enrolled administrator. The script preserves the live
environment file and application/monitor logs on reruns. Review
[`configs/.env.example`](configs/.env.example) before deployment; never commit
`/etc/webapp/.env`, private keys, or credentials.

## Architecture

<!-- readme-gen:start:architecture -->
<p align="center">
  <img src="docs/assets/architecture.png" alt="STDE202 deployment architecture" width="780">
</p>

```mermaid
flowchart LR
    Client[Client / Browser] --> DNS[nip.io DNS]
    DNS -->|TCP 80| UFW[UFW firewall]
    UFW --> Nginx[Nginx reverse proxy]
    Nginx -->|127.0.0.1:8000| Gunicorn[Gunicorn]
    Gunicorn --> Flask[Flask application]
    Config[/etc/webapp/] --> Gunicorn
    Cron[Cron, every 5 minutes] --> Monitor[monitor.sh]
    Monitor --> Health[/health]
    Monitor --> Log[/var/log/webapp/monitor.log]
    SSH[SSH public-key login] --> Host[Ubuntu host]
```
<!-- readme-gen:end:architecture -->

| Component | Responsibility |
|---|---|
| Flask | Returns application metadata at `/` and health status at `/health` |
| Gunicorn | Runs Flask on a loopback-only socket as `webapp` |
| Nginx | Accepts HTTP traffic and proxies requests to Gunicorn |
| systemd | Starts and restarts the application service |
| UFW | Applies the configured inbound firewall policy |
| OpenSSH | Requires public-key authentication and rejects password/root login |
| cron + monitor.sh | Records health and host resource checks |

TCP/443 is permitted for HTTPS readiness, but this deployment does not install
a TLS certificate or configure an Nginx TLS listener.

## Application endpoints

| Method | Path | Response |
|---|---|---|
| `GET` | `/` | Application name, version, environment, and running message |
| `GET` | `/health` | JSON health status and application name |

## Verify and monitor

The verification script reads protected live configuration, so run it with
`sudo`:

```bash
sudo bash scripts/verify.sh
sudo -u webapp /usr/local/bin/webapp-monitor --check
```

Verification checks:

- Active `webapp`, Nginx, SSH, and cron services
- HTTP 200 responses and expected network listeners
- DNS resolution and ping reachability
- UFW allowed-port policy
- SSH configuration, key login, and password-only rejection

## Build the report

Install the dependencies and export the report:

```bash
sudo apt-get install python3-reportlab python3-docx python3-pil fonts-lato fonts-dejavu-core poppler-utils
bash scripts/export-report.sh
```

The export regenerates the six-page PDF, editable Word report and matching
Markdown from `scripts/build-report.py` using the genuine terminal captures
in `docs/assets/terminal/`. To regenerate the separate architecture and
metrics charts, install Matplotlib and run `python3 scripts/generate-visuals.py`.


<img src="https://capsule-render.vercel.app/api?type=rect&amp;color=gradient&amp;customColorList=12,20,25&amp;height=2" width="100%" />

## Project structure

<!-- readme-gen:start:tree -->
```text
stde202-devops/
├── app/
│   ├── app.py
│   ├── requirements.txt
│   └── wsgi.py
├── configs/
│   ├── .env.example
│   ├── app.conf
│   ├── monitor.conf
│   ├── nginx-webapp.conf
│   ├── sshd-hardening.conf
│   └── webapp.service
├── docs/
│   ├── assets/
│   ├── architecture.md
│   ├── troubleshooting.md
│   ├── merge-conflict.md
│   ├── report.md
│   └── command-outputs.log
└── scripts/
    ├── setup.sh
    ├── verify.sh
    ├── monitor.sh
    ├── generate-visuals.py
    └── export-report.sh
```
<!-- readme-gen:end:tree -->

## Documentation

- [Six-page illustrated PDF report](docs/STDE202_DevOps_Report.pdf)
- [Illustrated Word report](docs/STDE202_DevOps_Report.docx)
- [Architecture](docs/architecture.md)
- [Troubleshooting exercise](docs/troubleshooting.md)
- [Merge conflict exercise](docs/merge-conflict.md)
- [End-term report](docs/report.md)
- [Report generator](scripts/build-report.py)
- [Captured command outputs](docs/command-outputs.log)

## Releases

The latest published release is [`v1.1`](https://github.com/rsp45/stde202-devops-webapp/releases/tag/v1.1).
It includes corrected provisioning scripts and the illustrated report. The initial
deployment is preserved as the [`v1.0` release](https://github.com/rsp45/stde202-devops-webapp/releases/tag/v1.0).

## Project information

- **Student:** Rudra Patel
- **Registration No.:** 2024SEPVUGP0037
- **Course:** DevOps 1 (STDE202), Vijaybhoomi School of Science and Technology
- **Date:** December 2026
- **Repository:** [rsp45/stde202-devops-webapp](https://github.com/rsp45/stde202-devops-webapp)

<div align="center">

<!-- readme-gen:start:footer -->
<img src="https://capsule-render.vercel.app/api?type=waving&amp;color=gradient&amp;customColorList=12,20,25&amp;height=100&amp;section=footer" width="100%" />

**Built for DevOps 1 · STDE202**

</div>
<!-- readme-gen:end:footer -->
