# STDE202 DevOps Web Application

**Rudra Patel (2024SEPVUGP0037)**

DevOps 1 (STDE202) · Vijaybhoomi School of Science and Technology · End-term project

![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04_LTS-E95420?logo=ubuntu)
![Flask](https://img.shields.io/badge/Flask-3.1.2-000000?logo=flask)
![Nginx](https://img.shields.io/badge/Nginx-reverse_proxy-009639?logo=nginx)
![Release](https://img.shields.io/github/v/release/rsp45/stde202-devops-webapp)

[60-second introduction](#60-second-introduction) · [Architecture](#architecture-and-request-life-cycle) · [Deployment](#deployment-automation) · [Permissions](#linux-users-and-permissions) · [Systemd](#systemd-and-gunicorn) · [Networking](#networking-dns-and-nginx) · [Security](#ssh-and-firewall) · [Monitoring](#monitoring-and-cron) · [Troubleshooting](#troubleshooting-and-recovery) · [Git](#git-and-github) · [Live demo](#live-demonstration) · [Rapid-fire questions](#rapid-fire-viva-questions)

[Final PDF report](docs/STDE202_DevOps_Report.pdf) · [Editable Word report](docs/STDE202_DevOps_Report.docx)

## 60-second introduction

> I deployed a Flask web application on Ubuntu 24.04 LTS under WSL2. Nginx receives HTTP requests on port 80 and forwards them to Gunicorn on the private loopback address 127.0.0.1:8000. systemd runs Gunicorn as the dedicated non-login user webapp and restarts it after unexpected failures. I configured UFW and SSH key authentication, and wrote a Bash setup script to reproduce the deployment. A cron job runs monitoring every five minutes, recording CPU, RAM, disk usage and the health endpoint response. I simulated a backend outage, observed a 502 response and monitoring warning, then restored the service. The scripts, configuration and evidence are version-controlled in GitHub.

<p align="center"><img src="docs/app-screenshot.png" alt="Flask application response through Nginx" width="620"></p>

| Requirement | My implementation |
|---|---|
| Web app | Flask with GET / and GET /health |
| Application server | Gunicorn 23.0.0, two workers, loopback socket |
| Reverse proxy | Nginx on port 80 |
| Service management | webapp.service under systemd |
| Security | Restricted account, permissions, SSH keys and UFW |
| Monitoring | Bash resource/health script, five-minute cron job |
| Automation | Repeatable setup.sh and verify.sh |
| Collaboration | Git commits, branches, PRs, conflict resolution and tags |

## Architecture and request life cycle

![HTTP request path and scheduled operations](docs/assets/terminal/request-path.png)

~~~mermaid
flowchart LR
    Client["Browser / curl"] -->|DNS lookup| DNS["nip.io resolver"]
    DNS -.->|IPv4 address| Client
    Client -->|HTTP TCP 80| UFW["UFW firewall"]
    subgraph Host["Ubuntu 24.04 · WSL2"]
        UFW --> Nginx["Nginx :80"]
        Nginx -->|HTTP 127.0.0.1:8000| Gunicorn["Gunicorn · 2 workers"]
        Gunicorn --> Flask["Flask / and /health"]
        Systemd["systemd: webapp.service"] -.-> Gunicorn
        Config["/etc/webapp configuration"] -.-> Gunicorn
        Cron["cron every 5 min"] --> Monitor["webapp-monitor"]
        Config -.-> Monitor
        Monitor -->|GET /health| Nginx
        Monitor --> Log["monitor.log"]
    end
    Admin["Administrator"] -->|SSH TCP 22| UFW
~~~

**What happens when I enter the application URL?**

1. DNS resolves the hostname to an IPv4 address. A nip.io name embeds an IP address. The verification script can derive a name from the host IP.
2. IP routing selects the destination; TCP opens a connection to port 80 using SYN, SYN-ACK and ACK.
3. Incoming network traffic is subject to UFW policy. Nginx accepts the HTTP request and opens a separate upstream connection to 127.0.0.1:8000.
4. Gunicorn invokes Flask through WSGI (Web Server Gateway Interface). Flask chooses the matching route and creates the JSON response.
5. Gunicorn passes the response to Nginx, which returns it to the client.

| Layer | Role in this project |
|---|---|
| Application (L7) | HTTP, Flask routes, DNS queries and SSH |
| Transport (L4) | TCP ports, reliable connections; DNS commonly uses UDP 53 |
| Network (L3) | IPv4 addressing, routing and ICMP ping |
| Data link (L2) | Local frame delivery on the network interface |

### Application endpoints

~~~bash
curl -i http://127.0.0.1/
curl -i http://127.0.0.1/health
curl -i http://127.0.0.1:8000/health
~~~

| Path | Response |
|---|---|
| / | Application name, environment, version and running message |
| /health | HTTP 200 with JSON status ok and application name |
| /missing | HTTP 404 because the route is undefined |

Actual health response:

~~~json
{"app":"STDE202 DevOps Web Application","status":"ok"}
~~~

**Why use /health?** It gives automation a predictable endpoint to check. Through Nginx it verifies the full HTTP path to Flask. The app has no database dependency, so this is a simple liveness check.

**What is WSL2?** Windows Subsystem for Linux 2 runs a real Linux kernel in a lightweight virtual machine. systemd manages Ubuntu services. WSL2 virtual networking differs from a public cloud VM; localhost success alone does not prove Internet reachability.

## Deployment automation

### Quick start on a dedicated Ubuntu VM

Use a non-root administrator with sudo, an enrolled SSH public key and a second verified key-login session before applying SSH hardening.

~~~bash
git clone https://github.com/rsp45/stde202-devops-webapp.git
cd stde202-devops-webapp
sudo bash scripts/setup.sh
sudo bash scripts/verify.sh
~~~

From a root console, set ADMIN_USER to the enrolled non-root administrator. Setup changes firewall policy and reloads services.

### Explain setup.sh in order

[scripts/setup.sh](scripts/setup.sh):

1. Requires root, checks commands and locates the repository.
2. Installs Python venv/pip, Nginx, OpenSSH, UFW, DNS tools, cron, curl and ping.
3. Identifies ADMIN_USER or SUDO_USER and validates the administrator's authorized SSH keys.
4. Creates webapp if absent and prepares owned directories with explicit modes.
5. Creates .env only if missing; installs app.conf and monitor.conf; validates ports, workers and cron interval.
6. Preserves app and monitor logs and creates a separate root-owned provisioning log. Copies application source and requirements.
7. Creates the Python virtual environment and installs pinned packages as webapp.
8. Installs the root-owned systemd unit and renders Nginx and SSH templates; tests their syntax.
9. Enables UFW with the expected allowed ports, reloads systemd, starts application/Nginx/cron and reloads SSH after prerequisites pass.
10. Installs the monitor and verification commands under /usr/local/bin and writes the cron schedule.

**What is idempotency?** Rerunning setup converges on desired configuration without creating duplicate users or losing logs and live .env. The script checks if the user exists, preserves .env, touches logs without truncating, uses ln -sfn to update the symlink and writes a single cron file. It deliberately reinstalls the tracked application/config files and restarts services.

**Why a venv?** It isolates the app's packages from OS Python. The project pins Flask 3.1.2, Gunicorn 23.0.0 and python-dotenv 1.2.1.

### Bash concepts used in my project

| Syntax | Meaning |
|---|---|
| #!/usr/bin/env bash | Interpreter declaration |
| set -Eeuo pipefail | Inherit ERR trap; exit on unhandled errors, reject unset variables, propagate pipeline failures |
| trap on_error ERR | Report failure line and exit status |
| umask 027 | Restrict default permissions of new files/directories |
| command -v | Check if a command exists |
| source | Load a trusted shell-compatible configuration file |
| set -a / set +a | Enable/disable automatic exporting of variables |
| [[ ... ]] / (( ... )) | Bash condition / arithmetic evaluation |
| awk | Extract values and perform calculations |
| sed | Substitute placeholders in configuration templates |
| tee -a | Print output and append it to a log |
| > / >> | Replace / append file output |
| pipe | Pass output from one command to another |
| $? | Exit status of last command |
| runuser -u webapp -- command | Run a command as the service identity |

## Configuration and application code

| Repository file | Installed location / responsibility |
|---|---|
| [app/app.py](app/app.py) | /opt/webapp/app/app.py, factory and routes |
| [app/wsgi.py](app/wsgi.py) | Gunicorn WSGI entry point |
| [app/requirements.txt](app/requirements.txt) | Pinned Python dependencies |
| [configs/.env.example](configs/.env.example) | Template for /etc/webapp/.env |
| [configs/app.conf](configs/app.conf) | /etc/webapp/app.conf, name, version and logging |
| [configs/monitor.conf](configs/monitor.conf) | /etc/webapp/monitor.conf, thresholds |
| [configs/webapp.service](configs/webapp.service) | /etc/systemd/system/webapp.service |
| [configs/nginx-webapp.conf](configs/nginx-webapp.conf) | Rendered /etc/nginx/sites-available/webapp |
| [configs/sshd-hardening.conf](configs/sshd-hardening.conf) | Rendered /etc/ssh/sshd_config.d/00-webapp-hardening.conf |

Key default values from the environment template:

~~~dotenv
APP_ENV=production
APP_BIND_HOST=127.0.0.1
APP_PORT=8000
GUNICORN_WORKERS=2
NGINX_PORT=80
SSH_PORT=22
HTTPS_PORT=443
MONITOR_INTERVAL_MINUTES=5
MONITOR_HEALTH_URL=http://127.0.0.1:80/health
DNS_TEST_PUBLIC_NAME=auto
~~~

**Why external configuration?** Host-specific settings can change without editing application code. Git includes the example and excludes the live .env and private keys.

**How does Flask start?** create_app() loads environment settings using python-dotenv, reads INI app.conf using configparser, sets application settings, installs file logging and registers the two routes. wsgi.py creates the instance for Gunicorn.

**What is log rotation?** RotatingFileHandler limits each application log file to 1 MiB, retaining five backups. The application also adds security headers: nosniff, DENY framing and a no-referrer policy.

## Linux users and permissions

**Why webapp?** A dedicated system account has only the access needed by the service. Its shell is /usr/sbin/nologin, preventing ordinary interactive login while allowing systemd to execute the app.

| Path | Owner and mode | Purpose |
|---|---|---|
| /opt/webapp | root:root, 755 on lab host | Installation root |
| /opt/webapp/app | webapp:webapp, 750 | Application directory |
| /opt/webapp/venv | webapp:webapp, 750 as created by setup | Python environment |
| /etc/webapp | root:webapp, 750 | Restricted configuration |
| /etc/webapp/.env | root:webapp, 640 | Root writes; service group reads |
| /var/log/webapp | webapp:webapp, 750 | App and monitor logs |
| /var/log/webapp-setup | root:root, 750 | Separate provisioning log directory |
| /etc/systemd/system/webapp.service | root:root, 644 | Service definition |

Each octal digit represents read (4), write (2), execute/traverse (1), in order owner, group, others.

| Mode | Owner | Group | Others |
|---|---|---|---|
| 755 | rwx | r-x | r-x |
| 750 | rwx | r-x | --- |
| 644 | rw- | r-- | r-- |
| 640 | rw- | r-- | --- |
| 600 | rw- | --- | --- |

Directories need execute permission for traversal. chmod sets access mode, chown changes owner/group, install creates or copies files with explicit modes, and sudo elevates a permitted command.

~~~bash
id webapp
getent passwd webapp
sudo stat -c '%a %U:%G %n' /opt/webapp /etc/webapp /etc/webapp/.env /var/log/webapp
ps -eo user,pid,ppid,cmd | grep '[g]unicorn'
~~~

![Service identity and permissions](docs/assets/terminal/deploy.png)

## Systemd and Gunicorn

**What is systemd?** Linux's service manager. It handles startup order, process supervision, service lifecycle and logging. A unit file describes how a service runs.

**Why Gunicorn?** Gunicorn is a production WSGI server. Its master manages worker processes that receive HTTP requests and call Flask. Flask's built-in development server is intended for development.

Key directives in [webapp.service](configs/webapp.service):

| Directive | Viva answer |
|---|---|
| After=network.target | Startup ordering after the network target |
| Type=simple | The started foreground process represents the service |
| User=webapp, Group=webapp | Dedicated restricted identity |
| WorkingDirectory=/opt/webapp/app | Process working directory |
| EnvironmentFile=/etc/webapp/.env | Runtime variables |
| ExecStart | Starts venv Gunicorn using configured workers and bind address with wsgi:app |
| Restart=on-failure | Restart after unexpected failure; intentional systemctl stop stays stopped |
| RestartSec=3 | Wait three seconds before restarting |
| NoNewPrivileges=true | Prevent acquiring additional privileges via exec |
| PrivateTmp=true | Private temporary directories |
| ProtectSystem=strict | Read-only filesystem namespace for most system paths |
| ProtectHome=true | Restrict access to home directories |
| ReadWritePaths=/var/log/webapp | Explicit log-write exception |
| WantedBy=multi-user.target | Enable startup with normal multi-user target |

~~~bash
sudo systemctl status webapp.service --no-pager
systemctl is-active webapp.service
systemctl is-enabled webapp.service
sudo systemctl cat webapp.service
sudo journalctl -u webapp.service -n 30 --no-pager
~~~

**start vs enable?** start starts the service now; enable configures it to start at boot; enable --now does both. restart stops and starts it; reload requests a service configuration reload. daemon-reload rereads changed unit definitions.

**Can an active service still return 502?** Yes. A process can be active before its workers are ready; verify the HTTP endpoint after starting it.

## Networking, DNS and Nginx

| Port | Project service | Exposure |
|---|---|---|
| 22/TCP | OpenSSH | UFW allows it |
| 80/TCP | Nginx HTTP | UFW allows it |
| 443/TCP | Reserved for HTTPS readiness | UFW allows it; no Nginx TLS configuration for this project |
| 8000/TCP | Gunicorn upstream | Loopback only |

**What is a reverse proxy?** A server that receives client requests for backend services, forwards them to an upstream and returns responses. Nginx provides one HTTP entry point and hides the backend listener.

**Forward proxy vs reverse proxy?** A forward proxy acts on behalf of clients connecting outward; a reverse proxy acts on behalf of backend servers receiving traffic.

**Why 127.0.0.1?** Loopback restricts the upstream to the local machine. Binding to 0.0.0.0 accepts connections on all IPv4 interfaces. Our clients enter through Nginx, which communicates with Gunicorn locally.

The [Nginx template](configs/nginx-webapp.conf) renders this configuration at the default ports:

~~~nginx
server {
    listen 80;
    server_name _;
    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_connect_timeout 5s;
        proxy_read_timeout 30s;
    }
}
~~~

- Host preserves the requested host. X-Real-IP carries the immediate client IP, X-Forwarded-For extends the forwarding chain, and X-Forwarded-Proto records the HTTP scheme.
- sites-available holds the site definition; a symlink in sites-enabled activates it.
- nginx -t validates configuration syntax and referenced files. It does not establish upstream health.
- Nginx records requests and proxy errors in /var/log/nginx/webapp_access.log and webapp_error.log.

### Network commands and what they prove

~~~bash
hostname -I
ip -brief -4 addr
ip route
dig +short 127.0.0.1.nip.io
ping -c 4 127.0.0.1
sudo ss -tulpn
sudo nginx -t
curl -i http://127.0.0.1/health
~~~

| Command | What to explain |
|---|---|
| hostname -I | Host IP addresses |
| ip addr / ip route | Interfaces, addressing and routing |
| dig +short | DNS resolution; the loopback nip.io name returns 127.0.0.1 |
| ping -c 4 | Four ICMP echo requests; packet loss and round-trip time |
| ss -tulpn | TCP/UDP listeners, numeric addresses and process information |
| curl -i | HTTP headers and body |
| curl -fsS --max-time 5 | Fail on HTTP errors, suppress progress, show errors, cap request time |
| curl -w '%{http_code}' | Print HTTP status |

![DNS, ping and HTTP checks](docs/assets/terminal/network.png)

**TCP vs UDP?** TCP establishes a connection and delivers ordered, reliable bytes. UDP sends datagrams with no connection handshake or built-in delivery guarantee. HTTP/1.1 here uses TCP, and common DNS queries use UDP with TCP also supported.

**HTTP vs HTTPS?** HTTPS carries HTTP through TLS for encryption, integrity and server authentication. Our Nginx app serves HTTP on port 80. HTTPS on this app would require a TLS certificate/key and an HTTPS server configuration.

## SSH and firewall

### SSH

SSH (Secure Shell) permits encrypted remote administration. The client proves possession of its private key corresponding to a public key in the server user's authorized_keys file.

The project configures:

~~~text
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
~~~

**Why disable password and root login?** This reduces exposure to password guessing and requires individual administrator authentication before privilege elevation.

**How did I avoid lockout?** Enroll and test the key first, keep a recovery session open, validate sshd -t and effective settings with sshd -T, allow the SSH port in UFW, then reload SSH and verify a new key-based connection.

~~~bash
sudo sshd -t
sudo sshd -T | grep -E '^(pubkeyauthentication|passwordauthentication|kbdinteractiveauthentication|permitrootlogin) '
ssh -o BatchMode=yes 127.0.0.1 whoami
~~~

The final command is a local lab key-login test. On another host use its address and the enrolled administrator. Password-only authentication is expected to fail.

### UFW

UFW (Uncomplicated Firewall) provides a frontend for Linux firewall configuration. Setup allows TCP 22, 80 and 443, sets default deny incoming and allow outgoing.

~~~bash
sudo ufw status verbose
sudo ufw status numbered
~~~

**Firewall allowance vs listener?** A rule allows traffic to a port. A listening process accepts connections. Port 443 is allowed but this Nginx app has no TLS listener. Gunicorn listens only on 127.0.0.1:8000.

**What is least privilege?** Grant a process or user only the access needed. Here this means a non-login service account, restricted runtime files, root-owned systemd unit and a protected service filesystem namespace.

![Firewall and key-based SSH verification](docs/assets/terminal/access.png)

## Monitoring and cron

[scripts/monitor.sh](scripts/monitor.sh) records resource usage and probes application availability.

| Metric | Calculation | Default warning threshold |
|---|---|---|
| CPU | Read /proc/stat twice, one second apart. Calculate 100 × (delta total − delta idle) / delta total | 80% |
| RAM | 100 × (MemTotal − MemAvailable) / MemTotal from /proc/meminfo | 85% |
| Disk | Root filesystem use percentage from df -P / | 85% |
| Health | curl -fsS --max-time 5 to Nginx /health | Failed HTTP probe or timeout |

**Why sample CPU twice?** The kernel counters in /proc/stat are cumulative. Differences show activity during a fixed interval. This monitor counts idle and I/O wait as idle.

**Why MemAvailable?** Linux uses idle memory for cache; MemAvailable estimates how much RAM can be made available to applications.

The script loads monitor.conf, records timestamped INFO lines, logs WARN if a threshold is reached or exceeded, then checks the HTTP endpoint.

| Condition | Exit behavior |
|---|---|
| Successful HTTP probe | 0, including resource-threshold warnings |
| Failed HTTP probe | 1 |
| Invalid arguments | 2 |
| Missing settings or dependencies | Nonzero exit |
| --check / --dry-run | Validates config and log-directory access without running metrics or health checks |

The script records the returned JSON body; curl's HTTP success is sufficient for this monitor. It does not parse the JSON status.

### Schedule and log files

/etc/cron.d/webapp-monitor contains:

~~~cron
*/5 * * * * webapp /usr/local/bin/webapp-monitor
~~~

The five time fields are minute, hour, day of month, month, day of week. */5 triggers at minutes 0, 5, 10 and so on. A system cron file then specifies the user and command.

~~~bash
cat /etc/cron.d/webapp-monitor
systemctl is-active cron
sudo -u webapp /usr/local/bin/webapp-monitor --check
sudo -u webapp /usr/local/bin/webapp-monitor
sudo tail -n 10 /var/log/webapp/monitor.log
~~~

| Log | What to find there |
|---|---|
| /var/log/webapp/monitor.log | Scheduled resource samples, health responses, warnings |
| /var/log/webapp/app.log | Flask rotating file log |
| /var/log/webapp-setup/provision.log | Root-owned provisioning output |
| /var/log/nginx/webapp_access.log | Incoming requests |
| /var/log/nginx/webapp_error.log | Proxy/upstream errors |
| journalctl -u webapp | Gunicorn output and systemd events |

The screenshot contains a live healthy sample and archived setup markers. Usage values change between runs.

![Monitoring, cron and repeat provisioning evidence](docs/assets/terminal/monitor.png)

## Troubleshooting and recovery

### My demonstrated outage

During the original exercise, webapp.service was deliberately stopped while Nginx remained active. The proxy returned 502 and monitoring logged a health failure. Starting the service and retrying /health restored HTTP 200. The report distinguishes the archived incident output from the fresh health checks.

~~~bash
# Dedicated lab only: temporarily interrupt the app
sudo systemctl stop webapp.service
curl -i http://127.0.0.1/health
sudo -u webapp /usr/local/bin/webapp-monitor
sudo systemctl status webapp --no-pager
sudo tail -n 10 /var/log/nginx/webapp_error.log
# Restore availability
sudo systemctl start webapp.service
for attempt in {1..10}; do
    if curl -fsS http://127.0.0.1/health; then break; fi
    sleep 1
done
~~~

**Why 502?** The proxy received the request but Gunicorn was unavailable, so the upstream connection failed.

**Why did the immediate first retry still return 502?** systemctl start can return before workers are ready. A bounded readiness retry confirms the real response.

![Archived outage record and fresh recovery checks](docs/assets/terminal/fault.png)

### Diagnose common failures

| Symptom | Likely layer | Diagnosis |
|---|---|---|
| Name does not resolve | DNS | dig, check hostname and resolver |
| Connection refused on 80 | Service/listener | ss -ltnp, systemctl status nginx |
| Connection timeout | Network/firewall | ip route, UFW status, ping where allowed |
| 502 Bad Gateway | Invalid/unavailable upstream | Direct backend curl, status webapp, journalctl, Nginx error log |
| 504 Gateway Timeout | Slow upstream | Inspect backend latency and proxy timeouts |
| 404 Not Found | Undefined route | Compare /missing with /health |
| 500 Internal Server Error | Application exception | journalctl -u webapp, app.log |
| Service fails at startup | Config, dependency, permission or executable | systemctl cat, journalctl, stat, venv packages |
| Cron logs absent | Scheduler, user or permission | Check cron service and file; run monitor as webapp |
| SSH refused | Port, daemon, firewall or auth | ssh -v, ss, sshd -t/-T, UFW status |

Diagnose from client to proxy to upstream to application. Testing both the direct backend and the proxied endpoint isolates the failing layer.

[Full incident notes](docs/troubleshooting.md)

## Verification

[scripts/verify.sh](scripts/verify.sh) requires root for protected runtime settings and process details.

~~~bash
sudo bash scripts/verify.sh
~~~

| Check | Expected result |
|---|---|
| Services | webapp, nginx, ssh and cron active |
| DNS | Host-specific nip.io name resolves to host IPv4; loopback name to 127.0.0.1 |
| HTTP | /health through localhost and host IP returns 200 |
| ICMP | Four pings for each configured address/name |
| Listeners | Gunicorn loopback 8000, Nginx 80 and SSH 22 |
| UFW | Default deny incoming, expected allow rules for 22, 80, 443 |
| SSH | Valid config, enabled key auth, disabled password/interactive and root login |

A separate key-login test provides actual authentication evidence. Localhost testing alone does not prove external firewall enforcement.

The [recorded transcript](docs/command-outputs.log) also contains two successful provisioning runs on an isolated Ubuntu guest on 18 December 2026. Both application and monitor log markers survived the rerun.

## Git and GitHub

Git is a distributed version-control system. GitHub hosts repositories and adds collaboration, review and releases. The working tree contains local files, staging holds planned changes, and commits record versioned snapshots.

| Command | Purpose |
|---|---|
| git clone URL | Copy repository history locally |
| git status | See working-tree and staging state |
| git add FILE | Stage changes |
| git commit -m "message" | Record staged changes |
| git branch | List/manage branches |
| git switch -c NAME | Create and switch to a branch |
| git merge NAME | Integrate another branch |
| git fetch | Download remote refs without merging |
| git pull | Fetch and integrate remote changes |
| git push | Publish commits to remote |
| git log --oneline --graph --all | View history and topology |
| git tag | List named revisions |
| git diff / git diff --cached | Review unstaged / staged changes |

**What is a pull request?** A proposed integration from one branch to another that permits review and discussion. These are the actual merged PRs:

| PR | Branch | Contribution |
|---|---|---|
| [#1](https://github.com/rsp45/stde202-devops-webapp/pull/1) | docs/readme-resolution | Documented deployment and conflict resolution |
| [#2](https://github.com/rsp45/stde202-devops-webapp/pull/2) | docs/markdown-formatting | Polished report metadata |
| [#3](https://github.com/rsp45/stde202-devops-webapp/pull/3) | fix/service-ownership-and-logs | Protected unit ownership and preserved logs |
| [#4](https://github.com/rsp45/stde202-devops-webapp/pull/4) | feat/portable-setup-and-submission | Portable setup and illustrated submission |

### My merge conflict

Two branches changed the same README heading. Git stopped the merge. I retained the canonical heading, removed conflict markers, staged the resolved file and committed the merge. The two-parent merge is ff9b3a9.

~~~text
*   ff9b3a9 Resolve README merge conflict
|\
| * 3e2b9cc Update README project heading
* | 3f9963d Refine README deployment heading
|/
* cd9c50f Build secure Flask deployment project
~~~

~~~bash
git log --all --graph --oneline
git show --no-patch --format='%h %p %s' ff9b3a9
~~~

[Merge conflict notes](docs/merge-conflict.md)

### Releases and ignored files

A tag is a stable name for a revision. A GitHub release publishes a tagged revision with release metadata. v1.0 points to 2cea225 and v1.1 to c53d1ef.

~~~bash
git rev-list --count HEAD
git tag --list
git rev-list -n 1 --abbrev-commit v1.0
git rev-list -n 1 --abbrev-commit v1.1
git check-ignore .env example.log example.pem
git status --short --branch
~~~

![Git evidence at the report capture revision](docs/assets/terminal/release.png)

Figure 6 recorded 17 commits immediately before the evidence commit. Subsequent cleanup and documentation commits increase the live count. Use git rev-list --count HEAD for the current number.

.gitignore excludes .env, keys, ordinary logs, caches and virtual environments. The environment example and command transcript are deliberate exceptions. Ignore rules do not automatically remove already tracked files.

[Release v1.0](https://github.com/rsp45/stde202-devops-webapp/releases/tag/v1.0) · [Release v1.1](https://github.com/rsp45/stde202-devops-webapp/releases/tag/v1.1)

## Live demonstration

If the examiner asks to see the running app, open Ubuntu WSL and enter the repository. These commands inspect the existing deployment without restarting services or inducing an outage.

~~~bash
cd ~/stde202-devops
cat /etc/os-release
systemctl is-active webapp nginx ssh cron
curl -i http://127.0.0.1/
curl -i http://127.0.0.1/health
curl -i http://127.0.0.1:8000/health
sudo ss -tulpn
sudo nginx -t
sudo ufw status verbose
sudo sshd -T | grep -E '^(pubkeyauthentication|passwordauthentication|permitrootlogin) '
sudo stat -c '%a %U:%G %n' /etc/webapp /etc/webapp/.env /var/log/webapp
cat /etc/cron.d/webapp-monitor
sudo -u webapp /usr/local/bin/webapp-monitor
sudo tail -n 5 /var/log/webapp/monitor.log
git log -5 --oneline
git tag --list
git status --short --branch
~~~

**What to narrate:** Four services are active; health returns 200; the backend is loopback-only; Nginx syntax is valid; UFW allows the required ports; SSH uses keys; runtime permissions restrict access; the monitor runs under webapp; Git preserves the history.

For the complete automated check, run sudo bash scripts/verify.sh.

## Rapid-fire viva questions

<details open>
<summary><strong>DevOps fundamentals</strong></summary>

| Question | Answer |
|---|---|
| What is DevOps? | Practices combining development and operations through collaboration, automation, delivery, monitoring and feedback. |
| What is deployment? | Installing and making an application available in its execution environment. |
| What is infrastructure as code? | Managing infrastructure with tracked, repeatable configuration or code. This project uses imperative Bash automation. |
| What is CI/CD? | Continuous integration automatically combines and checks changes; continuous delivery/deployment automates release preparation or deployment. This repo has scripted provisioning and verification, without a GitHub Actions pipeline. |
| What is observability? | Understanding system behavior from logs, metrics and traces. Here we demonstrate logs and metrics. |
| What makes the deployment reproducible? | Pinned app packages, versioned templates, setup and verification scripts. |
| Provisioning vs deployment? | Provisioning prepares users, directories and dependencies; deployment installs and starts the app. Setup performs both. |
| Why no Docker? | The assignment exercises Linux OS-level provisioning, permissions, systemd, SSH and UFW. Containers are an alternative packaging/isolation method. |

</details>

<details>
<summary><strong>Linux and processes</strong></summary>

| Question | Answer |
|---|---|
| What is a process? | An executing program with a PID and its own execution state. |
| What is a daemon? | A background service, e.g. sshd or Nginx. |
| What is a PID? | Process identifier. systemd tracks service processes. |
| What is a signal? | A notification to a process, e.g. SIGTERM requests termination and SIGKILL forcibly stops it. |
| What is a symbolic link? | A special file pointing to another path. The enabled Nginx site links to its available configuration. |
| What is PATH? | Colon-separated directories searched for executable commands. |
| Why /etc, /opt and /var/log? | Configuration, installed application software and log files, respectively. |
| apt vs pip? | apt manages OS packages; pip installs Python dependencies in the venv. |
| Why make the service unit root-owned? | The application user should not modify the manager's service instructions or identity. |

</details>

<details>
<summary><strong>Networking and application servers</strong></summary>

| Question | Answer |
|---|---|
| What is DNS? | Distributed naming system that resolves names into records such as IPv4 A records. |
| What is localhost? | The local host, commonly 127.0.0.1 or ::1. |
| IP address vs port? | IP selects a network destination; a transport port identifies a service endpoint. |
| What is a socket? | Communication endpoint, identified for IP networking using protocol, IP address and port. |
| What is NAT? | Network Address Translation changes addresses and sometimes ports at a network boundary. WSL2 or a VM can have a private IP separate from the Windows host. |
| What is DHCP? | Automatically assigns network settings such as an IP address, gateway and DNS server. |
| What is ARP? | Resolves an IPv4 address to a link-layer address on a local network. |
| What are the seven OSI layers? | Physical, Data Link, Network, Transport, Session, Presentation and Application, from bottom to top. |
| What is a TCP handshake? | SYN, SYN-ACK and ACK establish connection state. |
| What is HTTP? | Application-layer request/response protocol. |
| What is REST? | Architectural style using resources and standard HTTP semantics. This app provides two simple GET endpoints. |
| What is JSON? | Textual structured data format for API responses. |
| What is WSGI? | A Python interface between web servers and web applications. |
| Why two Gunicorn workers? | Two processes permit concurrent request handling and basic parallelism. |
| What is load balancing? | Distributing requests across multiple backends. This project configures a single upstream Gunicorn service. |
| Health check vs ping? | ping checks ICMP reachability; HTTP health checks exercise the application serving path. |

</details>

<details>
<summary><strong>Security, monitoring and failures</strong></summary>

| Question | Answer |
|---|---|
| Authentication vs authorization? | Authentication verifies identity; authorization determines what that identity may do. |
| What is an SSH key pair? | The client private key proves possession; the corresponding public key is enrolled on the server. |
| Why 640 for .env? | Root writes; service group reads; others have no access. |
| What does default deny mean? | Inbound traffic is blocked unless a permitting rule applies. |
| What is TLS? | Protocol for authenticated, encrypted communication. It is a future enhancement for this Nginx app. |
| What is the difference between cron and systemd? | Cron schedules commands by time. systemd manages persistent service lifecycle and supervision; systemd timers can also schedule work. |
| What is cron? | Scheduler that runs commands at specified times. |
| What is the difference between chmod and chown? | chmod changes access bits; chown changes the file owner/group. |
| What is a shell script? | A text file containing commands run by a shell interpreter, used here to automate provisioning, verification and monitoring. |
| What is an exit code? | Process result: 0 conventionally indicates success and nonzero a failure or other defined condition. |
| What is log rotation? | Bounded retention by replacing/archiving logs at size or time limits; Flask uses size-based rotation. |
| Why HTTP 200? | Request succeeded. |
| Why HTTP 404? | Requested route/resource was not found. |
| Why HTTP 500? | Application encountered an internal error. |
| Why HTTP 502? | Gateway/proxy could not get a valid upstream response. |
| Why HTTP 504? | Gateway timed out waiting for upstream. |
| Why a separate verify script? | It checks the resulting state after setup, including actual HTTP and network/security configuration. |

</details>

## Scope and future improvements

The project demonstrates a single Ubuntu deployment running on WSL2, local-network HTTP access and a simple health endpoint. An Internet-facing production deployment could add CA-trusted TLS, automated CI checks, external network verification, centralized metrics/alerting and dependency-aware readiness checks. The project has no database, Kubernetes cluster or multi-host load balancer.

## Build the report

~~~bash
sudo apt-get install python3-reportlab python3-docx python3-pil fonts-lato fonts-dejavu-core poppler-utils
bash scripts/export-report.sh
~~~

[scripts/build-report.py](scripts/build-report.py) uses genuine captures in docs/assets/terminal/ to generate the six-page PDF, Word report and matching Markdown. Install Matplotlib and run python3 scripts/generate-visuals.py to rebuild the separate architecture and metrics charts.

## Repository structure

~~~text
stde202-devops-webapp/
├── app/                 # Flask factory, WSGI entry point, dependencies
├── configs/             # Environment, app, monitor, systemd, Nginx, SSH
├── scripts/
│   ├── setup.sh         # Provision the host
│   ├── verify.sh        # Validate deployment
│   ├── monitor.sh       # Collect metrics and probe HTTP
│   ├── build-report.py  # PDF / DOCX / Markdown source
│   ├── export-report.sh
│   └── generate-visuals.py
└── docs/                # Report, architecture, incidents and evidence
~~~

## Documentation

| File | Purpose |
|---|---|
| [PDF report](docs/STDE202_DevOps_Report.pdf) | Six-page submission |
| [Word report](docs/STDE202_DevOps_Report.docx) | Editable version |
| [Architecture](docs/architecture.md) | Request and service design |
| [Troubleshooting](docs/troubleshooting.md) | Outage diagnosis and recovery |
| [Merge conflict](docs/merge-conflict.md) | Git branch exercise |
| [Report Markdown](docs/report.md) | Text and embedded evidence |
| [Command transcript](docs/command-outputs.log) | Captured deployment and verification |

Repository: [rsp45/stde202-devops-webapp](https://github.com/rsp45/stde202-devops-webapp)
