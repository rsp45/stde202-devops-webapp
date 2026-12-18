# Deploying a Flask app on Ubuntu

**DevOps 1 · STDE202 · End-term examination · December 2026**

Rudra Patel · 2024SEPVUGP0037

Vijaybhoomi School of Science and Technology

[GitHub repository](https://github.com/rsp45/stde202-devops-webapp) · [Original v1.0](https://github.com/rsp45/stde202-devops-webapp/tree/v1.0) · [Illustrated submission](https://github.com/rsp45/stde202-devops-webapp/tree/v1.1)

### What the app does

Opening the home page shows the app name, environment, version and a short message. Opening `/health` checks whether a request can reach Flask through Nginx. The deployment runs on Ubuntu 24.04 under WSL2.

![The home page opened in Chrome through Nginx](app-screenshot.png)

**Figure 1.** The browser shows the actual response from `http://127.0.0.1/`. The message reads “Application is running”.

### What runs on the server

| Part | Job |
|---|---|
| Nginx | Receives web requests and forwards them to the app. |
| Gunicorn and Flask | Run the Python application and return JSON. |
| systemd | Starts the app as the dedicated user `webapp`. |
| cron | Runs a health and resource check every five minutes. |

The environment file supplies the port, worker count and log paths. A separate configuration file supplies the app name and version. An administrator can change these settings without editing the Python code.

## How a request reaches the app

![Architecture diagram showing the request path and monitoring](assets/architecture.png)

**Figure 2.** Nginx is the public web entry point. The app listens on a private address inside the server.

1. **DNS finds the address.** In the recorded run, the client looked up `172.25.156.42.nip.io` and received the IPv4 address `172.25.156.42`.
2. **The network delivers the packet.** For a request arriving on the VM network, virtual Ethernet carries the frame (link layer). IP routes the packet to the server (network layer).
3. **TCP connects to port 80.** The firewall permits this connection. TCP establishes the connection and delivers the bytes in order (transport layer).
4. **HTTP asks for a page.** The client sends `GET /health`. Nginx forwards the request over a second connection to Gunicorn at `127.0.0.1:8000`. Flask returns JSON, and Nginx sends it to the client (application layer).

The screenshot on page one uses a numeric loopback address. That local request skips DNS and the network interface. It still passes through Nginx.

```text
$ dig +short 127.0.0.1.nip.io
127.0.0.1
$ curl -i http://127.0.0.1/health
HTTP/1.1 200 OK
...
{"app":"STDE202 DevOps Web Application","status":"ok"}
```

## How the server is protected

The firewall denies incoming traffic by default. It allows TCP ports 22 for SSH, 80 for HTTP and 443 for HTTPS. This project serves HTTP. Serving HTTPS would also require a certificate and a TLS listener.

![Recorded firewall, SSH, listener and HTTP checks](assets/term-verify.png)

**Figure 3.** The saved checks show which ports were allowed and where the app was listening.

SSH accepts public keys. Password login, keyboard-interactive login and root login are disabled. The app user has a non-login shell. Root owns the systemd unit. The app can read its settings and write its logs.

```text
$ stat -c '%a %U:%G %n' /etc/systemd/system/webapp.service
644 root:root /etc/systemd/system/webapp.service
```

The live checks also found mode 0640 and owner `root:webapp` on both configuration files. The service account can read them. Only root can edit them.

## Monitoring and recovery

![Resource use and network timing from the recorded run](assets/metrics-chart.png)

**Figure 4.** At 19:09 UTC on December 17, CPU was at 0%, RAM at 8% and the root disk at 1%. The warning levels were 80%, 85% and 85%. Each sample also records the time and the result of a request to `/health`.

### What happened when the app stopped

| Step | What happened |
|---|---|
| Create the fault | Gunicorn was stopped while Nginx kept running. |
| Observe | Nginx returned 502 Bad Gateway. The monitor logged a warning. |
| Diagnose | The request reached Nginx. The app service was inactive, so the proxy had no upstream process to answer. |
| Recover | The app service was started. A bounded retry allowed time for the workers to become ready. |
| Confirm | The service was active and the same request returned 200 OK. |

![Terminal evidence of the controlled outage and recovery](assets/term-troubleshoot.png)

## Reproducing and reviewing the project

On Ubuntu 24.04 with systemd, first sign in using the administrator's SSH key. Keep that session open. In the cloned repository run:

```bash
sudo bash scripts/setup.sh
sudo bash scripts/verify.sh
```

Setup installs the packages, app, proxy, firewall rules and five-minute cron job. Verification checks the running services, sockets, firewall policy, SSH settings, HTTP response, DNS and ping. From the administrator's computer, open a second key-based SSH session to check access before closing the first one.

### What changed after the audit

The installer now uses the enrolled administrator, installs the ping tool, and uses the host's firewall backend. New installs derive their test DNS name from the current IPv4 address. Reruns preserve app and monitor logs. Provisioning output goes into a separate root-owned directory.

### Clean-machine test

On December 18, setup completed twice on a fresh Ubuntu 24.04.5 VM using the account `examiner` and the nftables backend. Test entries survived in both logs. The new address `10.0.2.15` resolved correctly and returned HTTP 200. From a separate client, SSH key login succeeded and password-only login was rejected.

### Git evidence

The original audit counted **11 first-parent commits** on main at `c2a7cfb`. The original annotated tag `v1.0` points to `2cea225`. The **v1.1** submission contains 13 first-parent commits, including the two fixes below.

| Pull request | Change |
|---|---|
| [#1](https://github.com/rsp45/stde202-devops-webapp/pull/1) and [#2](https://github.com/rsp45/stde202-devops-webapp/pull/2) | Deployment evidence, conflict write-up and report formatting. |
| [#3](https://github.com/rsp45/stde202-devops-webapp/pull/3) | Corrected unit ownership and preserved log history. |
| [#4](https://github.com/rsp45/stde202-devops-webapp/pull/4) | Updated portable setup, verification and the illustrated report. |

Two branches edited the same README heading. The resolution kept the project heading and documentation links. The two-parent commit `ff9b3a9` and the conflict transcript document that exercise.
