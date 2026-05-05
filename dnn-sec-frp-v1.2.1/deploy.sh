#!/usr/bin/env bash
set -euo pipefail

# DNN Secure FRP - Linux Deployment Script
# Installs both server and client components

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

# Detect OS
detect_os() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        echo "${ID}"
    elif command -v lsb_release &>/dev/null; then
        lsb_release -is | tr '[:upper:]' '[:lower:]'
    else
        echo "unknown"
    fi
}

OS_ID=$(detect_os)
info "Detected OS: ${OS_ID}"

# Check root
if [ "$(id -u)" -ne 0 ]; then
    error "This script must be run as root"
fi

# Create system user
create_user() {
    if ! id -u dnn-sec-frp &>/dev/null; then
        info "Creating system user 'dnn-sec-frp'"
        useradd --system --no-create-home --shell /usr/sbin/nologin dnn-sec-frp
    fi
}

# Create directories
create_dirs() {
    info "Creating directories"
    mkdir -p /etc/dnn-sec-frp
    mkdir -p /var/lib/dnn-sec-frp
    mkdir -p /var/log/dnn-sec-frp
    mkdir -p /usr/local/bin
    chown -R dnn-sec-frp:dnn-sec-frp /var/lib/dnn-sec-frp
    chown -R dnn-sec-frp:dnn-sec-frp /var/log/dnn-sec-frp
}

# Install binaries
install_binaries() {
    info "Installing binaries"
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    if [ -f "${SCRIPT_DIR}/target/release/dnn-sec-frps" ]; then
        cp "${SCRIPT_DIR}/target/release/dnn-sec-frps" /usr/local/bin/
        chmod +x /usr/local/bin/dnn-sec-frps
        info "Installed dnn-sec-frps"
    else
        warn "dnn-sec-frps binary not found at ${SCRIPT_DIR}/target/release/dnn-sec-frps"
    fi

    if [ -f "${SCRIPT_DIR}/target/release/dnn-sec-frpc" ]; then
        cp "${SCRIPT_DIR}/target/release/dnn-sec-frpc" /usr/local/bin/
        chmod +x /usr/local/bin/dnn-sec-frpc
        info "Installed dnn-sec-frpc"
    else
        warn "dnn-sec-frpc binary not found at ${SCRIPT_DIR}/target/release/dnn-sec-frpc"
    fi
}

# Generate default server config
generate_server_config() {
    if [ ! -f /etc/dnn-sec-frp/frps.toml ]; then
        info "Generating default server configuration"
        JWT_SECRET=$(openssl rand -hex 32)
        cat > /etc/dnn-sec-frp/frps.toml << EOF
# DNN Secure FRP Server Configuration
bind_addr = "0.0.0.0"
bind_port = 7000

# Dashboard
dashboard_addr = "0.0.0.0"
dashboard_port = 7500
dashboard_user = "admin"
dashboard_pwd = "admin"

# Security
token = "$(openssl rand -hex 16)"
jwt_secret = "${JWT_SECRET}"
jwt_expiry = 86400

# TLS (uncomment to enable)
# tls_cert = "/etc/dnn-sec-frp/cert.pem"
# tls_key = "/etc/dnn-sec-frp/key.pem"
# tls_only = false

# Logging
log_level = "info"
log_file = "/var/log/dnn-sec-frp/frps.log"
log_max_size = 52428800

# Limits
max_pool_count = 5
max_ports_per_client = 10
heartbeat_timeout = 90
user_conn_timeout = 10

# Allowed ports (empty = allow all)
# allow_ports = ["10000-20000"]

# Access Control
[access_control]
default_deny = false
# ip_whitelist = ["10.0.0.0/8", "192.168.0.0/16"]
# ip_blacklist = ["1.2.3.4/32"]
EOF
        chown dnn-sec-frp:dnn-sec-frp /etc/dnn-sec-frp/frps.toml
        chmod 600 /etc/dnn-sec-frp/frps.toml
    fi
}

# Generate default client config
generate_client_config() {
    if [ ! -f /etc/dnn-sec-frp/frpc.toml ]; then
        info "Generating default client configuration"
        cat > /etc/dnn-sec-frp/frpc.toml << EOF
# DNN Secure FRP Client Configuration
server_addr = "127.0.0.1"
server_port = 7000

# Authentication
token = "CHANGE_ME_TO_MATCH_SERVER"
user = "admin"
password = "admin"

# Client identity
pool_count = 1
protocol = "tcp"

# TLS
tls_enabled = false

# Heartbeat
heartbeat_interval = 30
heartbeat_timeout = 90

# Logging
log_level = "info"
log_file = "/var/log/dnn-sec-frp/frpc.log"

# Proxies
[[proxies]]
name = "ssh"
proxy_type = "tcp"
local_ip = "127.0.0.1"
local_port = 22
remote_port = 6000

[[proxies]]
name = "http"
proxy_type = "tcp"
local_ip = "127.0.0.1"
local_port = 80
remote_port = 6001
EOF
        chown dnn-sec-frp:dnn-sec-frp /etc/dnn-sec-frp/frpc.toml
        chmod 600 /etc/dnn-sec-frp/frpc.toml
    fi
}

# Install systemd services
install_systemd_services() {
    info "Installing systemd service files"

    # Server service
    cat > /etc/systemd/system/dnn-sec-frps.service << EOF
[Unit]
Description=DNN Secure FRP Server
After=network.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/dnn-sec-frps start -c /etc/dnn-sec-frp/frps.toml
Restart=always
RestartSec=5
LimitNOFILE=65536

User=dnn-sec-frp
Group=dnn-sec-frp
WorkingDirectory=/var/lib/dnn-sec-frp

# Security hardening
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/dnn-sec-frp /var/log/dnn-sec-frp
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF

    # Client service
    cat > /etc/systemd/system/dnn-sec-frpc.service << EOF
[Unit]
Description=DNN Secure FRP Client
After=network.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/dnn-sec-frpc start -c /etc/dnn-sec-frp/frpc.toml
Restart=always
RestartSec=5
LimitNOFILE=65536

User=dnn-sec-frp
Group=dnn-sec-frp
WorkingDirectory=/var/lib/dnn-sec-frp

# Security hardening
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/dnn-sec-frp /var/log/dnn-sec-frp
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    info "Systemd services installed"
}

# Configure firewall
configure_firewall() {
    if command -v firewall-cmd &>/dev/null; then
        info "Configuring firewalld"
        firewall-cmd --permanent --add-port=7000/tcp 2>/dev/null || true
        firewall-cmd --permanent --add-port=7500/tcp 2>/dev/null || true
        firewall-cmd --permanent --add-port=6000-6100/tcp 2>/dev/null || true
        firewall-cmd --reload 2>/dev/null || true
    elif command -v ufw &>/dev/null; then
        info "Configuring UFW"
        ufw allow 7000/tcp 2>/dev/null || true
        ufw allow 7500/tcp 2>/dev/null || true
        ufw allow 6000:6100/tcp 2>/dev/null || true
    elif command -v iptables &>/dev/null; then
        info "Configuring iptables"
        iptables -A INPUT -p tcp --dport 7000 -j ACCEPT 2>/dev/null || true
        iptables -A INPUT -p tcp --dport 7500 -j ACCEPT 2>/dev/null || true
        iptables -A INPUT -p tcp --dport 6000:6100 -j ACCEPT 2>/dev/null || true
    else
        warn "No firewall tool found. Please configure firewall manually."
    fi
}

# Main
main() {
    info "Starting DNN Secure FRP deployment..."

    create_user
    create_dirs
    install_binaries
    generate_server_config
    generate_client_config
    install_systemd_services
    configure_firewall

    echo ""
    info "Deployment complete!"
    echo ""
    echo "  Server: systemctl start dnn-sec-frps"
    echo "  Client: systemctl start dnn-sec-frpc"
    echo ""
    echo "  Config: /etc/dnn-sec-frp/frps.toml (server)"
    echo "          /etc/dnn-sec-frp/frpc.toml (client)"
    echo ""
    echo "  Dashboard: http://localhost:7500"
    echo ""
    warn "IMPORTANT: Change default passwords in /etc/dnn-sec-frp/frps.toml"
}

main "$@"
