# DNN Secure FRP

A production-grade secure intranet penetration tool built in Rust with enterprise security features.

## Features

- **Secure Tunneling**: TCP, UDP, HTTP, and HTTPS proxy support with TLS encryption
- **Authentication**: JWT-based authentication with Argon2id password hashing
- **Access Control**: IP/MAC whitelist/blacklist with configurable default-deny policies
- **Traffic Management**: Per-proxy bandwidth limiting (token bucket), per-user traffic quotas (daily/monthly/total)
- **Admin Dashboard**: RESTful API + WebSocket for real-time monitoring
- **Audit Logging**: Complete audit trail for all administrative actions
- **Prometheus Metrics**: Built-in `/metrics` endpoint for monitoring integration
- **Service Management**: Systemd/Windows service integration via `service-manager` crate

## Architecture

```
dnn-sec-frp/
├── crates/
│   ├── dnn-sec-common/    # Shared library (protocol, crypto, utils)
│   ├── dnn-sec-frps/      # Server binary
│   └── dnn-sec-frpc/      # Client binary
├── tests/
│   ├── integration/       # Integration tests
│   └── sandbox/           # Docker-based test environment
├── deploy.sh              # Linux deployment script
├── deploy.bat             # Windows deployment script
├── Dockerfile.server      # Server container image
└── Dockerfile.client      # Client container image
```

## Quick Start

### Build

```bash
cargo build --release
```

### Server

```bash
# Generate default config
mkdir -p /etc/dnn-sec-frp
cat > /etc/dnn-sec-frp/frps.toml << 'EOF'
bind_addr = "0.0.0.0"
bind_port = 7000
dashboard_addr = "0.0.0.0"
dashboard_port = 7500
dashboard_user = "admin"
dashboard_pwd = "admin"
token = "your-secure-token"
jwt_secret = "your-jwt-secret-key"
log_level = "info"
EOF

# Start server (simple mode - just use -c flag)
./target/release/dnn-sec-frps -c /etc/dnn-sec-frp/frps.toml

# Or use subcommand mode
./target/release/dnn-sec-frps start -c /etc/dnn-sec-frp/frps.toml

# Windows example
# dnn-sec-frps.exe -c .\frps.toml
```

After starting, open your browser and visit **http://127.0.0.1:7500/** to access the admin dashboard.
Login with the configured `dashboard_user` and `dashboard_pwd` (default: admin/admin).

### Client

```bash
cat > /etc/dnn-sec-frp/frpc.toml << 'EOF'
server_addr = "your-server-ip"
server_port = 7000
token = "your-secure-token"
user = "admin"
password = "admin"

[[proxies]]
name = "ssh"
proxy_type = "tcp"
local_ip = "127.0.0.1"
local_port = 22
remote_port = 6000
EOF

# Start client (simple mode)
./target/release/dnn-sec-frpc -c /etc/dnn-sec-frp/frpc.toml

# Or use subcommand mode
./target/release/dnn-sec-frpc start -c /etc/dnn-sec-frp/frpc.toml
```

### Docker

```bash
# Build server image
docker build -f Dockerfile.server -t dnn-sec-frps .

# Build client image
docker build -f Dockerfile.client -t dnn-sec-frpc .

# Run server
docker run -d -p 7000:7000 -p 7500:7500 -p 6000-6100:6000-6100 \
  -v /etc/dnn-sec-frp:/etc/dnn-sec-frp \
  dnn-sec-frps

# Run client
docker run -d \
  -v /etc/dnn-sec-frp/frpc.toml:/etc/dnn-sec-frp/frpc.toml \
  dnn-sec-frpc
```

## CLI Commands

Both server and client support two CLI modes:

**Simple mode** (recommended for quick start):
```
dnn-sec-frps -c <config-path>     # Run server directly
dnn-sec-frpc -c <config-path>     # Run client directly
```

**Subcommand mode** (for service management):
```
dnn-sec-frps [run|start|stop|restart|status|sec-config|uninstall] -c <config-path>
dnn-sec-frpc [run|start|stop|restart|status|sec-config|uninstall] -c <config-path>
```

- `run` / `start`: Start the server/client
- `stop`: Stop a running instance (service mode)
- `restart`: Restart the instance
- `status`: Check service status
- `sec-config`: Security configuration management
- `uninstall`: Uninstall system service

### Security Configuration

```
# Server
dnn-sec-frps sec-config rotate-key
dnn-sec-frps sec-config add-whitelist 10.0.0.0/8
dnn-sec-frps sec-config add-blacklist 1.2.3.4/32
dnn-sec-frps sec-config show-config

# Client
dnn-sec-frpc sec-config show-config
dnn-sec-frpc sec-config rotate-token
```

## Admin API

The server exposes a RESTful admin API on the dashboard port:

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/v1/auth/login` | Authenticate and get JWT |
| GET | `/api/v1/clients` | List connected clients |
| GET | `/api/v1/clients/:id` | Get client details |
| POST | `/api/v1/clients/:id/kick` | Kick a client |
| GET | `/api/v1/users` | List users |
| POST | `/api/v1/users` | Create user |
| PUT | `/api/v1/users/:name` | Update user |
| DELETE | `/api/v1/users/:name` | Delete user |
| GET | `/api/v1/tunnels` | List active tunnels |
| GET | `/api/v1/access-control` | Get ACL configuration |
| PUT | `/api/v1/access-control` | Update ACL configuration |
| GET | `/api/v1/traffic` | Get traffic statistics |
| GET | `/api/v1/traffic/quota` | Get traffic quotas |
| PUT | `/api/v1/traffic/quota` | Update traffic quotas |
| GET | `/metrics` | Prometheus metrics |
| GET | `/api/v1/stats` | Server statistics |

Authentication: HTTP Basic Auth or Bearer JWT token.

## Server Configuration Reference

```toml
# Network
bind_addr = "0.0.0.0"          # Control connection bind address
bind_port = 7000                # Control connection port
kcp_bind_port = 7001            # KCP port (optional)
vhost_http_port = 80            # HTTP vhost port (optional)
vhost_https_port = 443          # HTTPS vhost port (optional)
quic_bind_port = 7002           # QUIC port (optional)

# Dashboard
dashboard_addr = "0.0.0.0"
dashboard_port = 7500
dashboard_user = "admin"
dashboard_pwd = "admin"
# dashboard_assets_path = "./web-ui/dist"  # Path to frontend files (auto-detected if not set)

# Security
token = "shared-secret"         # Pre-shared authentication token
jwt_secret = "jwt-signing-key"  # JWT signing secret (auto-generated if empty)
jwt_expiry = 86400              # JWT token expiry in seconds

# TLS
tls_cert = "/path/to/cert.pem"
tls_key = "/path/to/key.pem"
tls_only = false                # Reject non-TLS connections

# Logging
log_level = "info"              # trace, debug, info, warn, error
log_file = "/var/log/frps.log"  # Log file path (optional)
log_max_size = 52428800         # Max log file size in bytes

# Limits
allow_ports = ["10000-20000"]   # Allowed remote port ranges
max_pool_count = 5              # Max work connections per client
max_ports_per_client = 10       # Max proxy ports per client
heartbeat_timeout = 90          # Heartbeat timeout in seconds
user_conn_timeout = 10          # User connection timeout in seconds

# Users
[[users]]
name = "admin"
password_hash = "$argon2id$v=19$m=..."
role = "admin"
port_ranges = []
enabled = true

[[users]]
name = "dev"
password_hash = "$argon2id$v=19$m=..."
role = "user"
port_ranges = ["8000-9000"]
enabled = true

# Access Control
[access_control]
ip_whitelist = ["10.0.0.0/8"]
ip_blacklist = ["1.2.3.4/32"]
mac_whitelist = []
mac_blacklist = []
default_deny = false

# Traffic Quotas
[[traffic_quota]]
user_name = "dev"
daily_limit = 1073741824        # 1GB
monthly_limit = 107374182400    # 100GB
total_limit = 0                 # Unlimited
```

## Client Configuration Reference

```toml
# Server connection
server_addr = "127.0.0.1"
server_port = 7000
token = "shared-secret"
user = "admin"
password = "admin"

# TLS
tls_enabled = false

# Heartbeat
heartbeat_interval = 30
heartbeat_timeout = 90

# Logging
log_level = "info"
log_file = "/var/log/frpc.log"

# Proxy definitions
[[proxies]]
name = "ssh"
proxy_type = "tcp"
local_ip = "127.0.0.1"
local_port = 22
remote_port = 6000

[[proxies]]
name = "web"
proxy_type = "http"
local_ip = "127.0.0.1"
local_port = 80
custom_domains = ["www.example.com"]

[[proxies]]
name = "api"
proxy_type = "tcp"
local_ip = "127.0.0.1"
local_port = 8080
remote_port = 6001
bandwidth_limit = "10MB"
```

## Protocol

The control protocol uses a binary frame format:

```
+--------+--------+----+---+--------+---------+
| Magic  | Version|Type|Rsv| Length | Payload |
| 4 bytes| 2 bytes| 1B | 1B| 4 bytes| N bytes |
+--------+--------+----+---+--------+---------+
```

- Magic: `0xD0D0F0F0`
- Version: `1`
- Type: Control type byte
- Length: Payload length (big-endian u32)
- Max frame size: 64MB

## License

MIT License - See LICENSE file for details.
