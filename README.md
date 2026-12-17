# STDE202 DevOps Web Application

Production-style Flask deployment for the DevOps 1 (STDE202) end-term project.

## Runtime

- Ubuntu 24.04 LTS, systemd, Nginx, Gunicorn, and UFW
- Flask serves `/` and `/health`; Gunicorn binds to the configured loopback address
- Nginx is the public reverse proxy
- `/etc/webapp/.env` and `/etc/webapp/app.conf` hold runtime settings
- `scripts/monitor.sh` checks host resource thresholds and application health

## Provision and verify

From a fresh Ubuntu 24.04 VM after cloning this repository:

```bash
sudo bash scripts/setup.sh
sudo bash scripts/verify.sh
```

Provisioning is idempotent. Review `configs/.env.example` before changing the deployment settings. Never commit `/etc/webapp/.env` or credentials.

## Project documentation

- [Architecture](docs/architecture.md)
- [Troubleshooting exercise](docs/troubleshooting.md)
- [Merge conflict exercise](docs/merge-conflict.md)
- [End-term report](docs/report.md)
- [Captured command outputs](docs/command-outputs.log)

## Student

- **Student:** Rudra Patel
- **Registration No.:** 2024SEPVUGP0037
- **Course:** DevOps 1 (STDE202), Vijaybhoomi School of Science and Technology
- **Date:** December 2026
