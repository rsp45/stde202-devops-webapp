# DevOps 1 (STDE202) End-Term Project Report

| Field | Value |
|---|---|
| Student | Rudra Patel |
| Registration No. | 2024SEPVUGP0037 |
| Course | DevOps 1 (STDE202), Vijaybhoomi School of Science and Technology |
| Date | December 2026 |

## 1. Executive summary

This project deploys a simple Flask web application on Ubuntu 24.04 LTS using Gunicorn, systemd, Nginx, UFW, OpenSSH hardening, and scheduled monitoring. It demonstrates the operating workflow expected of a small production service: repeatable provisioning, an unprivileged application account, a private application listener, a public reverse proxy, minimal inbound firewall rules, key-only SSH, observable health checks, and a documented recovery exercise.

The live application responds on `/` with service metadata and on `/health` with a JSON health result. Nginx accepts HTTP on the configured web port and proxies to Gunicorn on the loopback interface. Gunicorn is managed by systemd and runs as `webapp`, not as root. A cron job periodically executes `monitor.sh`, which samples CPU, memory, and disk usage and queries the configured health URL. The deployment and validation outputs are preserved in `docs/command-outputs.log`.

## 2. Scope and execution context

The target was a fresh-style Ubuntu 24.04 VM deployment, executed on the supplied Ubuntu 24.04.5 WSL2 instance. The repository was initially empty on `main` and already pointed at the expected GitHub repository. No application or deployment artifacts were overwritten. The runtime environment contains no application credentials; settings are held outside Git in `/etc/webapp/.env`, `/etc/webapp/app.conf`, and `/etc/webapp/monitor.conf`.

An environment discrepancy was found during preflight: `sudo -n true` returned “a password is required”, despite passwordless sudo being listed as pre-verified. The distro permits an explicit root WSL session, so privileged provisioning and verification were run through that session. No sudoers policy was changed. The SSH key was separately verified before hardening and remained the required administrative access method.

## 3. Architecture and design decisions

### Request path across network layers

```text
Browser
  | DNS A lookup for 172.25.156.42.nip.io
  v
DNS resolver -> 172.25.156.42
  | IPv4 packet, TCP destination port 80
  v
WSL virtual network interface -> UFW inbound policy
  | allow 80/tcp
  v
Nginx :80 -> HTTP proxy over loopback 127.0.0.1:8000
  v
Gunicorn -> WSGI -> Flask /health
  | JSON response returns over the same TCP connection
  v
Nginx -> WSL interface -> Browser
```

For the tested hostname, `nip.io` returned an A record for `172.25.156.42`; the loopback test name resolved to `127.0.0.1`. DNS resolution occurs before the HTTP request. The client then opens a TCP connection to the WSL IPv4 address on port 80. The IPv4 packet reaches the WSL virtual interface, where UFW permits the configured HTTP port. Nginx handles the public HTTP connection and forwards the request to Gunicorn using TCP on loopback, so the application worker is not directly exposed to the network. Flask generates the response, which returns through Gunicorn, Nginx, the WSL interface, and the established TCP connection.

The firewall permits SSH TCP/22, HTTP TCP/80, and HTTPS TCP/443, with default deny inbound and allow outbound. Gunicorn listens only on `127.0.0.1:8000`; Nginx remains the HTTP entry point. TCP/443 is allowed for HTTPS readiness, but no TLS listener or certificate is configured in this WSL exercise. Nginx forwards the original host and client address headers to the application.

Flask exposes two routes. `/` returns the application name, version, environment, and a running message. `/health` returns a small JSON object with status `ok`; it is used by both the monitor and the deployment verifier. The app adds basic response headers and writes rotating logs to the configured application log path. The health endpoint does not expose sensitive configuration.

The systemd unit runs the application with a dedicated system user, restarts it on failure, uses a private temporary directory, restricts most of the filesystem, and allows writes only to the application log directory. Nginx and the app are separate system services, enabling failure diagnosis at the proxy and upstream layers.

## 4. Provisioning and configuration

`scripts/setup.sh` is designed to be safely repeatable. It installs the Ubuntu packages required for Python virtual environments, Nginx, OpenSSH, UFW, DNS checks, cron, and curl. It creates the `webapp` account and protected configuration/log directories, copies the application into `/opt/webapp`, creates the virtual environment, and installs pinned Flask, Gunicorn, and python-dotenv dependencies.

Configuration is externalized. The tracked `configs/.env.example` is a template; setup creates `/etc/webapp/.env` only if no live file already exists. The app and monitor settings are installed separately. Nginx and SSH configuration templates contain replacement tokens that setup renders from validated environment values. The app port, proxy port, SSH port, bind host, app environment, worker count, log paths, health URL, monitoring cadence, and monitor thresholds are not application-code constants. Re-running setup retained the live environment file, reinstalled the managed files, restarted services, and passed the verification script.

## 5. Security and network controls

Before disabling password authentication, provisioning required `/home/rudra/.ssh/authorized_keys` to be non-empty and parseable. `sshd -t` validated the configuration, and `sshd -T` confirmed the effective `PasswordAuthentication` value was `no` before reload. After reload, the setup script verified `ssh -o BatchMode=yes rudra@127.0.0.1 whoami` returned `rudra`. The password-only probe with public-key authentication disabled failed with `Permission denied (publickey)`, as expected. Root SSH login is disabled and public-key authentication remains enabled.

UFW was configured with default deny for incoming traffic and allow for outgoing traffic. Its only allowed inbound ports are SSH TCP/22, HTTP TCP/80, and HTTPS TCP/443; matching IPv4 and IPv6 rules are present. The deployed app listener is loopback-only. TCP/443 is permitted by the firewall, but serving HTTPS would additionally require a TLS certificate and Nginx TLS listener, which are not configured here. The firewall check confirmed `iptables v1.8.10 (legacy)`; that backend was left intact for WSL2 compatibility.

The verifier confirmed `172.25.156.42.nip.io` resolves to `172.25.156.42` and `127.0.0.1.nip.io` resolves to `127.0.0.1`. Four-packet ICMP tests to loopback, the WSL address, and both names each received four replies with zero packet loss. The full `dig` and `ping` output is in `docs/command-outputs.log`.

## 6. Monitoring and operations

The monitor reads the external environment file and monitor thresholds. It samples `/proc/stat` over the configured interval for CPU utilization, reads `MemAvailable` for memory utilization, measures root filesystem use, and calls the configured health URL with a timeout. It timestamps all records and emits warning messages when configured thresholds are reached or the health endpoint fails. A five-minute cron entry runs the monitor as `webapp`; the log is owned by that service account.

`scripts/verify.sh` performs a root-level post-deployment smoke check because the live environment file is intentionally protected. It checks systemd activity for Gunicorn, Nginx, SSH, and cron; verifies HTTP 200 from loopback and the WSL IP; confirms Nginx and loopback Gunicorn listeners; compares the complete UFW allow-list to SSH, HTTP, and HTTPS; validates effective `sshd` settings; tests key login and password rejection; and runs `ping -c 4` for loopback, the WSL IP, and both `nip.io` names. It also captures full and short DNS lookups. `scripts/monitor.sh --check` validates dependencies and configuration without sampling or writing a log; a normal run records timestamped metrics and health.

## 7. Test results

| Check | Observed result |
|---|---|
| Bash syntax and Python bytecode compilation | Passed |
| `nginx -t` | Syntax OK; configuration test successful |
| Gunicorn systemd service | Active; bound to `127.0.0.1:8000` |
| Nginx, SSH, and cron | Active |
| HTTP reachability | `/health` returned HTTP 200 via `127.0.0.1` and `172.25.156.42` |
| UFW | Active; default deny incoming; only 22/tcp, 80/tcp, and 443/tcp allowed |
| Effective SSH policy | Password authentication disabled; key login returned `rudra` |
| Password-only SSH attempt | Rejected with `Permission denied (publickey)` |
| `nip.io` DNS and ping checks | Both names resolved correctly; four pings per target had zero packet loss |
| Monitor checks | `--check` passed; live CPU/RAM/disk sample and health check passed |
| Provisioning rerun | Completed and subsequent smoke verification passed |

Selected live ICMP results from `docs/command-outputs.log`:

```text
PING 127.0.0.1 (127.0.0.1)
4 packets transmitted, 4 received, 0% packet loss, time 3183ms
PING 172.25.156.42 (172.25.156.42)
4 packets transmitted, 4 received, 0% packet loss, time 3120ms
PING 172.25.156.42.nip.io (172.25.156.42)
4 packets transmitted, 4 received, 0% packet loss, time 3211ms
PING 127.0.0.1.nip.io (127.0.0.1)
4 packets transmitted, 4 received, 0% packet loss, time 3170ms
```

Selected live verification output:

```text
PASS systemd webapp.service active
PASS systemd nginx.service active
PASS systemd ssh.service active
PASS systemd cron.service active
{"app":"STDE202 DevOps Web Application","status":"ok"}
PASS UFW allows only 22/tcp, 80/tcp, and 443/tcp
PASS sshd syntax valid; passwordauthentication=no pubkeyauthentication=yes permitrootlogin=no
PASS SSH key login: rudra
rudra@127.0.0.1: Permission denied (publickey).
PASS password-only SSH rejected
PASS DNS 172.25.156.42.nip.io -> 172.25.156.42
PASS DNS 127.0.0.1.nip.io -> 127.0.0.1
Verification complete
```

## 8. Deliberate failure and recovery

The app unit was deliberately stopped while Nginx remained active. The proxied health request returned HTTP 502, systemd reported `webapp.service` inactive, and the monitor logged a health-check warning because its configured endpoint also returned 502. This isolated the fault to the Gunicorn upstream rather than the firewall or proxy listener.

Starting the unit restored the Gunicorn process. An immediate curl raced application startup and returned a transient 502; the bounded readiness retry then returned `{"app":"STDE202 DevOps Web Application","status":"ok"}` and systemd reported the unit active. No persistent configuration was changed during this test. The exact commands and terminal output are in `command-outputs.log`, and the diagnosis is summarized in `troubleshooting.md`.

## 9. Git workflow and merge-conflict exercise

The initial deployment was committed to `main` (`cd9c50f`) and pushed to the supplied GitHub repository. The README conflict was reproduced on `docs/readme-resolution` and local-only `docs/readme-parallel`; the resolved documentation was sent as pull request [#1](https://github.com/rsp45/stde202-devops-webapp/pull/1), titled “Document deployment and conflict resolution”. GitHub reported the PR as `MERGEABLE`. The repository has no configured CI checks, so the live deployment and `scripts/verify.sh` results served as validation. The PR was integrated with a squash merge after reviewing its two-file documentation-only diff. The actual PR state and output transcript are recorded in `command-outputs.log`.

The deliberate conflict edited the same README heading independently on both branches. Git reported the standard markers. The resolution retained the canonical project heading and documentation links, removed unresolved markers from `README.md`, and was committed before integration. The local-only conflict branch was removed after preserving the graph and output. No unresolved markers remain in `README.md`.

## 10. Conclusion

The resulting deployment is repeatable, observable, and appropriately constrained for a small Ubuntu web service. The app process is isolated from the public network, the proxy and firewall expose only the required web path, administration uses SSH keys, and monitoring checks both host resources and application health. Live verification and the controlled outage demonstrate the configured behavior and the recovery procedure. The detailed output transcript is supplied alongside the architecture, troubleshooting, and Git workflow documentation.
