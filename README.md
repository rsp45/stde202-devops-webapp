# STDE202 DevOps Web Application

Production-style Flask deployment for the DevOps 1 (STDE202) end-term project.

## Runtime

- Ubuntu 24.04 LTS, systemd, Nginx, Gunicorn, and UFW
- Flask serves `/` and `/health`; Gunicorn binds to the configured loopback address
- Nginx is the public reverse proxy
- `/etc/webapp/.env` and `/etc/webapp/app.conf` hold runtime settings
- `scripts/monitor.sh` checks host resource thresholds and application health
- UFW permits configured SSH TCP/22, HTTP TCP/80, and HTTPS TCP/443

## Network and security

Inbound traffic defaults to deny; outbound traffic is allowed. Only SSH, HTTP, and HTTPS ports are allowed by UFW. Gunicorn binds to loopback, and Nginx proxies HTTP to the application. Port 443 is allowed for HTTPS readiness; this WSL deployment does not install a TLS certificate or enable an Nginx TLS listener. SSH accepts public keys and rejects password authentication.

## Provision and verify

From a fresh Ubuntu 24.04 VM after cloning this repository:

```bash
sudo bash scripts/setup.sh
sudo bash scripts/verify.sh
```

Provisioning is idempotent. Review `configs/.env.example` before changing the deployment settings. Never commit `/etc/webapp/.env` or credentials.

## Verification

Run `sudo bash scripts/verify.sh` after deployment. It checks `curl` HTTP status, `ss` listeners, UFW rules, effective SSH policy, `ping -c 4` reachability, and DNS with `dig`. Use `sudo bash scripts/verify.sh` because the live deployment configuration is protected. `bash scripts/monitor.sh --check` validates monitor dependencies and configuration without running a sample.

## Report export

Install Pandoc, WeasyPrint, and Poppler utilities, then run `bash scripts/export-report.sh`. The script writes `docs/STDE202_DevOps_Report.pdf` and `docs/STDE202_DevOps_Report.docx`; `pdfinfo` confirms the PDF page count. The expected report length is four to six pages.

## Release

After deployment and documentation checks pass, create an annotated release tag and push it with `main`:

```bash
git tag -a v1.0 -m "STDE202 DevOps project v1.0"
git push origin main v1.0
```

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
