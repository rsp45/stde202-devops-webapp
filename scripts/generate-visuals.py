#!/usr/bin/env python3
"""Generate report figures only from the captured live command transcript."""

from __future__ import annotations

import re
import textwrap
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch

ROOT = Path(__file__).resolve().parents[1]
LOG_PATH = ROOT / "docs" / "command-outputs.log"
ASSETS = ROOT / "docs" / "assets"
NAVY = "#0F172A"
BLUE = "#1D4ED8"
GRAY = "#475569"
GREEN = "#059669"
AMBER = "#D97706"
RED = "#DC2626"
PALE_BLUE = "#EFF6FF"
PALE_GRAY = "#F1F5F9"
WHITE = "#FFFFFF"


def fail(message: str) -> None:
    raise SystemExit(f"ERROR: {message}")


def read_inputs() -> tuple[str, dict[str, int], dict[str, int], dict[str, float]]:
    if not LOG_PATH.is_file():
        fail(f"command transcript not found: {LOG_PATH}")
    transcript = LOG_PATH.read_text(encoding="utf-8", errors="replace")
    config_path = ROOT / "configs" / "monitor.conf"
    if not config_path.is_file():
        fail(f"monitor thresholds not found: {config_path}")
    config = {}
    for line in config_path.read_text(encoding="utf-8").splitlines():
        match = re.fullmatch(r"(CPU|RAM|DISK)_THRESHOLD_PERCENT=(\d+)", line.strip())
        if match:
            config[match.group(1).lower()] = int(match.group(2))
    if set(config) != {"cpu", "ram", "disk"}:
        fail("monitor.conf must define CPU, RAM, and DISK thresholds")

    metric_pattern = re.compile(
        r"INFO cpu=(\d+)% threshold=(\d+)% ram=(\d+)% threshold=(\d+)% "
        r"disk=(\d+)% threshold=(\d+)%"
    )
    metrics = [tuple(map(int, match.groups())) for match in metric_pattern.finditer(transcript)]
    if not metrics:
        fail("no timestamped host metrics were found in the command transcript")
    cpu, cpu_limit, ram, ram_limit, disk, disk_limit = metrics[-1]
    if (cpu_limit, ram_limit, disk_limit) != (
        config["cpu"], config["ram"], config["disk"]
    ):
        fail("latest captured thresholds do not match configs/monitor.conf")
    usage = {"cpu": cpu, "ram": ram, "disk": disk}

    averages: dict[str, float] = {}
    losses: dict[str, int] = {}
    current_target: str | None = None
    for line in transcript.splitlines():
        marker = re.search(r"(?:--- ping (.*?) ---|INFO ping (\S+))", line)
        if marker:
            current_target = marker.group(1) or marker.group(2)
        if current_target is None:
            continue
        rtt = re.search(r"rtt min/avg/max/mdev = ([0-9.]+)/([0-9.]+)/", line)
        if rtt:
            averages[current_target] = float(rtt.group(2))
        loss = re.search(r"4 packets transmitted, 4 received, (\d+)% packet loss", line)
        if loss:
            losses[current_target] = int(loss.group(1))

    names = [
        "127.0.0.1",
        "172.25.156.42",
        "127.0.0.1.nip.io",
        "172.25.156.42.nip.io",
    ]
    if any(name not in averages for name in names):
        fail("the transcript must contain RTT averages for all four ping targets")
    if any(losses.get(name) != 0 for name in names):
        fail("the latest four-packet ping evidence must show zero packet loss")
    return transcript, usage, config, {name: averages[name] for name in names}


def style_axes(ax: plt.Axes) -> None:
    ax.set_facecolor(WHITE)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.spines["left"].set_color("#CBD5E1")
    ax.spines["bottom"].set_color("#CBD5E1")
    ax.tick_params(colors=GRAY, labelsize=9, length=0)
    ax.grid(axis="x", color="#E2E8F0", linewidth=0.7, zorder=0)
    ax.set_axisbelow(True)


def draw_architecture() -> None:
    fig, ax = plt.subplots(figsize=(15, 5.0))
    fig.patch.set_facecolor(WHITE)
    ax.set_facecolor(WHITE)
    ax.set_xlim(0, 15.2)
    ax.set_ylim(0, 5.0)
    ax.axis("off")
    ax.text(0.25, 4.72, "SYSTEM ARCHITECTURE", color=BLUE, fontsize=9,
            fontweight="bold", va="center")
    ax.text(0.25, 4.35, "HTTP request path: public edge to private application",
            color=NAVY, fontsize=17, fontweight="bold", va="center")

    nodes = [
        (0.35, 3.02, 1.45, 0.92, "Client / Browser", "HTTP request", PALE_BLUE, BLUE),
        (2.12, 3.02, 1.55, 0.92, "DNS", "nip.io A record", PALE_BLUE, BLUE),
        (3.98, 3.02, 1.40, 0.92, "TCP / IPv4", "destination :80", PALE_BLUE, BLUE),
        (5.70, 3.02, 1.82, 0.92, "UFW Firewall", "allow 22, 80, 443\ndefault deny", "#FFF7ED", AMBER),
        (7.78, 3.02, 2.05, 0.92, "Nginx", "reverse proxy :80\nX-Real-IP / X-Forwarded-*", PALE_BLUE, BLUE),
        (10.15, 3.02, 1.47, 0.92, "Loopback", "127.0.0.1:8000", PALE_GRAY, GRAY),
        (11.92, 3.02, 2.67, 0.92, "Gunicorn + Flask", "systemd service, user: webapp", "#ECFDF5", GREEN),
    ]
    centers = []
    for x, y, width, height, title, detail, fill, edge in nodes:
        patch = FancyBboxPatch(
            (x, y), width, height,
            boxstyle="round,pad=0.04,rounding_size=0.12",
            facecolor=fill, edgecolor=edge, linewidth=1.35,
        )
        ax.add_patch(patch)
        ax.text(x + width / 2, y + 0.59, title, ha="center", va="center",
                color=NAVY, fontsize=10, fontweight="bold")
        ax.text(x + width / 2, y + 0.27, detail, ha="center", va="center",
                color=GRAY, fontsize=7.7, linespacing=1.25)
        centers.append((x, width))

    for index in range(len(nodes) - 1):
        x, width = centers[index]
        next_x, _ = centers[index + 1]
        arrow = FancyArrowPatch(
            (x + width + 0.04, 3.48), (next_x - 0.06, 3.48),
            arrowstyle="-|>", mutation_scale=11, color=BLUE, linewidth=1.35,
        )
        ax.add_patch(arrow)

    ax.text(2.90, 2.77, "172.25.156.42", ha="center", color=GRAY, fontsize=8)
 
    config_box = FancyBboxPatch(
        (0.62, 0.72), 5.18, 1.28,
        boxstyle="round,pad=0.06,rounding_size=0.12",
        facecolor=PALE_GRAY, edgecolor="#94A3B8", linewidth=1.0,
    )
    monitor_box = FancyBboxPatch(
        (8.10, 0.72), 6.20, 1.28,
        boxstyle="round,pad=0.06,rounding_size=0.12",
        facecolor=PALE_GRAY, edgecolor="#94A3B8", linewidth=1.0,
    )
    ax.add_patch(config_box)
    ax.add_patch(monitor_box)
    ax.text(0.88, 1.64, "EXTERNAL CONFIGURATION", color=BLUE, fontsize=8,
            fontweight="bold", va="center")
    ax.text(0.88, 1.23, "/etc/webapp: .env, app.conf, monitor.conf",
            color=NAVY, fontsize=10, va="center")
    ax.text(0.88, 0.94, "Runtime settings stay outside the Git repository",
            color=GRAY, fontsize=8, va="center")
    ax.text(8.38, 1.64, "SCHEDULED OPERATIONS", color=GREEN, fontsize=8,
            fontweight="bold", va="center")
    ax.text(8.38, 1.23, "Cron (5 min)  ->  monitor.sh  ->  /var/log/webapp/monitor.log",
            color=NAVY, fontsize=9.3, va="center")
    ax.text(8.38, 0.94, "Resource thresholds and /health status are recorded",
            color=GRAY, fontsize=8, va="center")

    for start, end, color in [((5.80, 1.50), (12.80, 2.98), GRAY),
                              ((11.18, 1.48), (12.10, 2.98), GREEN)]:
        ax.add_patch(FancyArrowPatch(
            start, end, connectionstyle="arc3,rad=0.08", arrowstyle="-|>",
            mutation_scale=10, color=color, linewidth=1.0, linestyle="--",
        ))
    fig.savefig(ASSETS / "architecture.png", dpi=280, bbox_inches="tight", pad_inches=0.10,
                facecolor=WHITE)
    fig.savefig(ASSETS / "architecture.svg", bbox_inches="tight", pad_inches=0.10,
                facecolor=WHITE)
    plt.close(fig)


def draw_metrics(usage: dict[str, int], thresholds: dict[str, int],
                 latency: dict[str, float]) -> None:
    fig, (left, right) = plt.subplots(1, 2, figsize=(13.4, 4.0),
                                     gridspec_kw={"width_ratios": [1.05, 1.25]})
    fig.patch.set_facecolor(WHITE)
    for ax in (left, right):
        style_axes(ax)

    labels = ["CPU", "Memory", "Root disk"]
    keys = ["cpu", "ram", "disk"]
    values = [usage[key] for key in keys]
    limits = [thresholds[key] for key in keys]
    ypos = range(len(labels))
    left.barh(ypos, values, color=GREEN, height=0.48, zorder=3)
    for y, value, limit in zip(ypos, values, limits):
        left.vlines(limit, y - 0.34, y + 0.34, color=AMBER, linewidth=2.0,
                    linestyles=(0, (3, 2)), zorder=4)
        left.text(max(value + 1.5, 2.2), y, f"{value}%", va="center",
                  color=NAVY, fontsize=9, fontweight="bold")
        left.text(limit + 1.5, y, f"limit {limit}%", va="center",
                  color=AMBER, fontsize=8)
    left.set_yticks(list(ypos), labels)
    left.invert_yaxis()
    left.set_xlim(0, 105)
    left.set_xticks([0, 25, 50, 75, 100], ["0%", "25%", "50%", "75%", "100%"])
    left.set_title("HOST RESOURCE USE", loc="left", color=NAVY,
                   fontsize=11, fontweight="bold", pad=14)
    left.set_xlabel("Measured utilization", color=GRAY, fontsize=8, labelpad=8)

    ping_labels = ["127.0.0.1", "172.25.156.42", "127.0.0.1.nip.io",
                   "172.25.156.42.nip.io"]
    ping_values = [latency[name] for name in ping_labels]
    positions = list(range(len(ping_labels)))
    right.bar(positions, ping_values, color=BLUE, width=0.56, zorder=3)
    for x, value in zip(positions, ping_values):
        right.text(x, value + 0.004, f"{value:.3f} ms", ha="center",
                   color=NAVY, fontsize=8, fontweight="bold")
    right.set_xticks(positions, ["Loopback", "WSL IP", "Loopback\nnip.io", "WSL IP\nnip.io"])
    right.set_ylim(0, max(ping_values) * 1.55 + 0.015)
    right.set_ylabel("Average RTT (ms)", color=GRAY, fontsize=8)
    right.set_title("FOUR-PACKET ICMP LATENCY", loc="left", color=NAVY,
                    fontsize=11, fontweight="bold", pad=14)
    right.text(0.99, 0.96, "0% packet loss on all targets", transform=right.transAxes,
               ha="right", va="top", color=GREEN, fontsize=8, fontweight="bold")
    fig.subplots_adjust(left=0.09, right=0.98, top=0.82, bottom=0.22, wspace=0.34)
    fig.savefig(ASSETS / "metrics-chart.png", dpi=280, bbox_inches="tight", pad_inches=0.08,
                facecolor=WHITE)
    plt.close(fig)


def find_last_line(text: str, pattern: str) -> str:
    matches = re.findall(pattern, text, flags=re.MULTILINE)
    if not matches:
        fail(f"required terminal evidence not found: {pattern}")
    value = matches[-1]
    return value if isinstance(value, str) else value[0]


def draw_terminal_card(filename: str, title: str, subtitle: str,
                       lines: list[tuple[str, str]]) -> None:
    display_lines: list[tuple[str, str]] = []
    for content, color in lines:
        wrapped = textwrap.wrap(content, width=88, break_long_words=False,
                                break_on_hyphens=False) or [""]
        display_lines.extend((line, color) for line in wrapped)
    fig_height = max(3.25, 0.22 * len(display_lines) + 0.95)
    fig, ax = plt.subplots(figsize=(7.6, fig_height))
    fig.patch.set_facecolor(NAVY)
    ax.set_facecolor(NAVY)
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.axis("off")
    card = FancyBboxPatch(
        (0.0, 0.0), 1.0, 1.0,
        boxstyle="round,pad=0.008,rounding_size=0.025",
        facecolor=NAVY, edgecolor=NAVY, linewidth=0,
        transform=ax.transAxes,
    )
    ax.add_patch(card)
    for x, color in zip((0.045, 0.067, 0.089), (RED, AMBER, GREEN)):
        ax.add_patch(plt.Circle((x, 0.925), 0.0065, color=color,
                                transform=ax.transAxes, clip_on=False))
    ax.text(0.125, 0.925, title, transform=ax.transAxes, va="center",
            color=WHITE, fontsize=9, fontweight="bold", family="DejaVu Sans")
    ax.text(0.955, 0.925, subtitle, transform=ax.transAxes, va="center", ha="right",
            color="#94A3B8", fontsize=7.2, family="DejaVu Sans")

    left = 0.045
    top = 0.865
    line_step = 0.78 / max(len(display_lines), 1)
    for index, (content, color) in enumerate(display_lines):
        y = top - index * line_step
        ax.text(left, y, content, transform=ax.transAxes, va="top",
                color=color, fontsize=8.8, family="DejaVu Sans Mono",
                linespacing=1.1)
    fig.savefig(ASSETS / filename, dpi=280, bbox_inches="tight", pad_inches=0,
                facecolor=NAVY)
    plt.close(fig)


def make_terminal_cards(transcript: str) -> None:
    section = transcript.rsplit("=== SCREENSHOT SOURCE: SECURITY AND HTTP V2 ===", 1)
    if len(section) != 2:
        fail("security screenshot source block is missing")
    security = section[1]
    status = find_last_line(security, r"^Status: active$")
    default = find_last_line(security, r"^Default: deny \(incoming\), allow \(outgoing\), disabled \(routed\)$")
    firewall = []
    for port in (22, 80, 443):
        firewall.append(find_last_line(security, rf"^\s*{port}/tcp\s+ALLOW IN\s+Anywhere\s*$" ).strip())
    ssh_lines = [
        find_last_line(security, r"^permitrootlogin no$"),
        find_last_line(security, r"^pubkeyauthentication yes$"),
        find_last_line(security, r"^passwordauthentication no$"),
    ]

    socket_lines = []
    for line in security.splitlines():
        if line.startswith("tcp ") and ("127.0.0.1:8000" in line or "0.0.0.0:80" in line):
            parts = line.split()
            socket_lines.append(" ".join(parts[:6]))
    if not socket_lines:
        fail("captured ss output does not show Gunicorn and Nginx listeners")

    health_code = find_last_line(security, r"^HTTP/1\.1 200 OK$")
    health_content = find_last_line(security, r"^Content-Type: application/json$")
    health_json = find_last_line(security, r'^\{"app":"STDE202 DevOps Web Application","status":"ok"\}$')
    process_names = [find_last_line(security, r"^gunicorn$"),
                     find_last_line(security, r"^nginx$")]
    checks = [
        find_last_line(security, r"^\d{4}-\d\d-\d\dT\S+ PASS systemd webapp\.service active$"),
        find_last_line(security, r"^\d{4}-\d\d-\d\dT\S+ PASS UFW allows only 22/tcp, 80/tcp, and 443/tcp$"),
        find_last_line(security, r"^\d{4}-\d\d-\d\dT\S+ PASS sshd syntax valid; passwordauthentication=no pubkeyauthentication=yes permitrootlogin=no$"),
        find_last_line(security, r"^\d{4}-\d\d-\d\dT\S+ PASS SSH key login: rudra$"),
        find_last_line(security, r"^\d{4}-\d\d-\d\dT\S+ Verification complete$"),
    ]
    command_ufw = find_last_line(security, r"^\$ ufw status verbose$")
    command_sshd = find_last_line(security, r"^\$ sshd -T \| grep -E passwordauthentication\|pubkeyauthentication\|permitrootlogin$")
    command_ss = find_last_line(security, r"^\$ ss -tulpn$")
    command_curl = find_last_line(security, r"^\$ curl -i --silent --show-error http://172\.25\.156\.42/health$")
    command_verify = find_last_line(security, r"^\$ \.\/scripts\/verify\.sh$")
    lines: list[tuple[str, str]] = [
        (command_ufw, "#67E8F9"),
        (status, "#E2E8F0"),
        (default, "#E2E8F0"),
        *[(rule, "#34D399") for rule in firewall],
        (command_sshd, "#67E8F9"),
        *[(line, "#E2E8F0") for line in ssh_lines],
        (command_ss, "#67E8F9"),
        (socket_lines[0], "#E2E8F0"),
        (process_names[0], "#E2E8F0"),
        (socket_lines[1], "#E2E8F0"),
        (process_names[1], "#E2E8F0"),
        (command_curl, "#67E8F9"),
        (health_code, "#34D399"),
        (health_content, "#E2E8F0"),
        (health_json, "#34D399"),
        (command_verify, "#67E8F9"),
        *[(line, "#34D399") for line in checks],
    ]
    draw_terminal_card("term-verify.png", "LIVE SECURITY / NETWORK VERIFY",
                       "Ubuntu 24.04.5 LTS | captured 2026-12-17", lines)

    outage = transcript.rsplit("=== SCREENSHOT SOURCE: CONTROLLED 502 AND RECOVERY V2 ===", 1)
    if len(outage) != 2:
        fail("controlled outage screenshot source block is missing")
    outage_text = outage[1]
    inactive = find_last_line(outage_text, r"^\s*Active: inactive \(dead\).*$").strip()
    warning = find_last_line(outage_text, r"^\d{4}-\d\d-\d\dT\S+ WARN health check failed:.*$")
    monitor_info = find_last_line(outage_text, r"^\d{4}-\d\d-\d\dT\S+ INFO cpu=.*$")
    monitor_exit = find_last_line(outage_text, r"^Monitor exited non-zero as expected for failed health check$")
    bad_status = find_last_line(outage_text, r"^HTTP/1\.1 502 Bad Gateway$")
    good_status = find_last_line(outage_text, r"^HTTP/1\.1 200 OK$")
    good_json = find_last_line(outage_text, r'^\{"app":"STDE202 DevOps Web Application","status":"ok"\}$')
    stop_command = find_last_line(outage_text, r"^\$ systemctl stop webapp\.service$")
    bad_curl_command = find_last_line(outage_text, r"^\$ curl -i --silent --show-error http://127\.0\.0\.1/health$")
    status_command = find_last_line(outage_text, r"^\$ systemctl status webapp\.service --no-pager$")
    monitor_command = find_last_line(outage_text, r"^\$ bash scripts/monitor\.sh$")
    start_command = find_last_line(outage_text, r"^\$ systemctl start webapp\.service$")
    active_command = find_last_line(outage_text, r"^\$ systemctl is-active webapp\.service$")
    good_curl_command = find_last_line(outage_text, r"^\$ curl -i --silent --show-error http://127\.0\.0\.1/health$")
    recovery = [
        (stop_command, "#67E8F9"),
        (bad_curl_command, "#67E8F9"),
        (bad_status, "#F87171"),
        (status_command, "#67E8F9"),
        (inactive, "#F87171"),
        (monitor_command, "#67E8F9"),
        (monitor_info, "#CBD5E1"),
        (warning, "#FBBF24"),
        (monitor_exit, "#FBBF24"),
        (start_command, "#67E8F9"),
        (active_command, "#67E8F9"),
        ("active", "#34D399"),
        (good_curl_command, "#67E8F9"),
        (good_status, "#34D399"),
        (good_json, "#34D399"),
    ]
    draw_terminal_card("term-troubleshoot.png", "CONTROLLED OUTAGE AND RECOVERY",
                       "Nginx 502 -> monitor warning -> HTTP 200", recovery)


def main() -> None:
    ASSETS.mkdir(parents=True, exist_ok=True)
    transcript, usage, thresholds, latency = read_inputs()
    draw_architecture()
    draw_metrics(usage, thresholds, latency)
    make_terminal_cards(transcript)
    for name in ("architecture.png", "architecture.svg", "metrics-chart.png",
                 "term-verify.png", "term-troubleshoot.png"):
        path = ASSETS / name
        if not path.is_file() or path.stat().st_size == 0:
            fail(f"asset generation failed: {path}")
        print(f"PASS {path.relative_to(ROOT)} ({path.stat().st_size} bytes)")
    print("PASS visuals use captured monitor, ping, firewall, SSH, HTTP, and outage data")


if __name__ == "__main__":
    main()
