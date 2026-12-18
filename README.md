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

Use an Ubuntu 24.04 VM with systemd, internet access, and a non-root administrator with sudo. From your own computer, sign in with your SSH key first. Keep that session open while provisioning. The administrator's public key must be in their standard `~/.ssh/authorized_keys` file.

From the cloned repository on the VM, run:

```bash
sudo bash scripts/setup.sh
sudo bash scripts/verify.sh
```

Setup uses the user who invoked sudo. From a root console, set `ADMIN_USER` to the enrolled administrator. The script uses the installed firewall backend. The example DNS setting `auto` builds a nip.io name from the machine's current IPv4 address. Set a specific name in `/etc/webapp/.env` if needed. DNS checks require a resolver that permits these records.

Open a second SSH session from your own computer with your key before closing the first session. Check password-only access with `ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password USER@HOST` and confirm it is rejected. The private key stays on your computer. Setup preserves the live environment file and existing application and monitor logs on reruns.

## Verification

Run `sudo bash scripts/verify.sh` after deployment. It checks `curl` HTTP status, `ss` listeners, UFW rules, effective SSH policy, `ping -c 4` reachability, and DNS with `dig`. Use `sudo bash scripts/verify.sh` because the live deployment configuration is protected. `sudo -u webapp /usr/local/bin/webapp-monitor --check` validates monitor dependencies and configuration without running a sample.

## Report export

Install Pandoc, WeasyPrint, Poppler utilities, and Python Matplotlib. Run `python3 scripts/generate-visuals.py` to rebuild the architecture, metrics, and terminal evidence from `docs/command-outputs.log`, then run `bash scripts/export-report.sh`. The export writes `docs/STDE202_DevOps_Report.pdf` and `docs/STDE202_DevOps_Report.docx`, embeds the figures in both formats, and checks the five-page PDF with `pdfinfo`.

## Release

The [v1.0 release](https://github.com/rsp45/stde202-devops-webapp/releases/tag/v1.0) records the initial deployment release. The [v1.1 release](https://github.com/rsp45/stde202-devops-webapp/releases/tag/v1.1) includes the corrected provisioning scripts, clean-VM validation, and the illustrated report (PDF and DOCX assets attached).

## Project documentation

- [Six-page illustrated PDF report](docs/STDE202_DevOps_Report.pdf)
- [Illustrated Word report (DOCX)](docs/STDE202_DevOps_Report.docx)

- [Architecture](docs/architecture.md)
- [Troubleshooting exercise](docs/troubleshooting.md)
- [Merge conflict exercise](docs/merge-conflict.md) (PRs `#1`–`#4` were squash-merged; inspect the original two-parent conflict commit via `git fetch origin refs/pull/1/head:pr-1 && git show ff9b3a9`)
- [End-term report source](docs/report.md)
- [Captured command outputs](docs/command-outputs.log)

## Student

- **Student:** Rudra Patel
- **Registration No.:** 2024SEPVUGP0037
- **Course:** DevOps 1 (STDE202), Vijaybhoomi School of Science and Technology
- **Date:** December 2026
