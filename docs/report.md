# DevOps 1 End-Term Project Report

Rudra Patel   |   Registration no. 2024SEPVUGP0037

### Architecture

An inbound request to the WSL address follows the upper row. DNS supplies the address before the client opens its TCP connection.

![HTTP request path and runtime operations](assets/terminal/request-path.png)

Nginx passes the client address in forwarding headers. Gunicorn serves Flask under systemd. The terminal checks below use loopback to test the proxy and backend separately.

![Figure 1. Windows Terminal on the lab host. DNS returned loopback for the test name, the local ping succeeded, and the proxied request returned HTTP 200.](assets/terminal/network.png)

Figure 1. Windows Terminal on the lab host. DNS returned loopback for the test name, the local ping succeeded, and the proxied request returned HTTP 200.

## Server preparation and deployment

Ubuntu supplies Git, Python, OpenSSH and Nginx. The application runs from a Python virtual environment under /opt/webapp. systemd starts Gunicorn as the dedicated webapp user and restarts the service after a failure.

![Figure 2. Installed package versions, systemd settings, ownership and listening sockets. Nginx accepts TCP port 80. Gunicorn listens only on 127.0.0.1:8000.](assets/terminal/deploy.png)

Figure 2. Installed package versions, systemd settings, ownership and listening sockets. Nginx accepts TCP port 80. Gunicorn listens only on 127.0.0.1:8000.

### Configuration and write access

The checkout separates app/, configs/, scripts/ and docs/. In the deployment, /etc/webapp/.env supplies environment variables, including the bind address and port. The Flask factory reads application settings from app.conf. Root owns the environment file, and mode 0640 allows the service group to read it. The webapp account owns /var/log/webapp so it can write logs.

## SSH and firewall policy

The administrator connects with an SSH key. Effective daemon settings disable root and password login. The final command opens a new SSH connection in batch mode and prints the remote account name.

![Figure 3. UFW rules, effective sshd settings and a successful local SSH session as rudra.](assets/terminal/access.png)

Figure 3. UFW rules, effective sshd settings and a successful local SSH session as rudra.

### Interpreting the network boundary

UFW denies incoming traffic by default and explicitly allows SSH (22), HTTP (80) and HTTPS (443). The Nginx site serves HTTP on port 80. Allowing TCP port 443 in the firewall does not configure TLS.

The final SSH command returned rudra. It exercised the lab administrator’s key against the SSH daemon inside WSL.

## Diagnosing a failed request

In the recorded 17 December exercise, stopping webapp.service left Nginx running. The proxy returned 502 and the monitor recorded the same failure. The request reached the proxy, narrowing the investigation to the upstream service.

![Figure 4. The first two commands display the archived outage. The service and curl commands show the current deployment.](assets/terminal/fault.png)

Figure 4. The first two commands display the archived outage. The service and curl commands show the current deployment.

### Recovery and follow-up

Starting webapp.service restored the upstream. An immediate probe still saw 502 while the workers started. A bounded retry then reached Flask. The fresh checks show both services active and the proxied health route returning 200.

A request to /no-such-route returned 404 on the same host. Comparing it with /health distinguishes an unknown application path from an unavailable backend.

## Monitoring and repeatable setup

Cron runs the monitor every five minutes as webapp. The script samples CPU counters in /proc/stat, estimates memory use from MemAvailable and reads root filesystem usage with df. It logs timestamps and threshold warnings in /var/log/webapp/monitor.log. A failed HTTP probe returns a nonzero exit status.

![Figure 5. A fresh monitor run under the scheduled account, followed by archived entries from the two-run provisioning test.](assets/terminal/monitor.png)

Figure 5. A fresh monitor run under the scheduled account, followed by archived entries from the two-run provisioning test.

### Reproducing the deployment

On a fresh Ubuntu guest, enroll the administrator SSH public key, then run sudo bash scripts/setup.sh from the project checkout. It installs dependencies, prepares accounts and directories, deploys the unit and proxy, applies access rules and installs the cron schedule. Run sudo bash scripts/verify.sh to check services, network access and endpoints.

The 18 December transcript records two completed provisioning runs on an isolated guest. Markers in both logs survived the rerun.

## Repository and releases

Immediately before the final evidence update, the captured revision contains 17 commits covering deployment, firewall rules, network verification, monitoring and reporting. Tag v1.0 identifies commit 2cea225. The later v1.1 tag identifies c53d1ef.

![Figure 6. The local checkout shows 17 commits, both tagged revisions, the ignore checks and a clean working tree before this evidence is committed.](assets/terminal/release.png)

Figure 6. The local checkout shows 17 commits, both tagged revisions, the ignore checks and a clean working tree before this evidence is committed.

The repository includes the setup instructions, scripts and configuration templates. Git ignores the live .env file, ordinary logs and private key patterns.

[Project repository on GitHub](https://github.com/rsp45/stde202-devops-webapp)

### Conclusion

The final request through Nginx returned HTTP 200, and the monitor recorded a healthy response under the webapp account. The outage exercise explained the value of probing /health. Nginx continued to answer after Gunicorn stopped, but /health returned 502 until the workers were ready again.
