# DNN Secure FRP

A production-grade secure intranet penetration tool built in Rust with security features.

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




# DNN Secure FRP

一个使用 Rust 编写、具备安全特性的生产级安全内网穿透工具。

## 特性

- **安全隧道**：支持 TCP、UDP、HTTP 和 HTTPS 代理，并采用 TLS 加密
- **认证**：基于 JWT 的认证机制，使用 Argon2id 密码哈希
- **访问控制**：支持 IP/MAC 白名单/黑名单，可配置默认拒绝策略
- **流量管理**：每个代理独立带宽限制（令牌桶），每个用户流量配额（每日/每月/总计）
- **管理后台**：提供 RESTful API + WebSocket 实现实时监控
- **审计日志**：完整记录所有管理操作
- **Prometheus 指标**：内置 `/metrics` 端点，便于监控集成
- **服务管理**：通过 `service-manager` crate 集成 systemd / Windows 服务

## 架构

text

```
dnn-sec-frp/
├── bin/                   # 已编译示例文件
├── crates/
│   ├── dnn-sec-common/    # 共享库（协议、加密、工具）
│   ├── dnn-sec-frps/      # 服务端源码
│   └── dnn-sec-frpc/      # 客户端源码
├── tests/
│   ├── integration/       # 集成测试
│   └── sandbox/           # 基于 Docker 的测试环境
├── deploy.sh              # Linux 部署脚本
├── deploy.bat             # Windows 部署脚本
├── Dockerfile.server      # 服务端容器镜像
└── Dockerfile.client      # 客户端容器镜像
```



## 快速开始

### 构建

bash

```
cargo build --release
```



### 服务端

bash

```
# 生成默认配置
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

# 启动服务端（简易模式，仅使用 -c 参数）
./target/release/dnn-sec-frps -c /etc/dnn-sec-frp/frps.toml

# 或者使用子命令模式
./target/release/dnn-sec-frps start -c /etc/dnn-sec-frp/frps.toml

# Windows 示例
# dnn-sec-frps.exe -c .\frps.toml
```



启动后，在浏览器中访问 **http://127.0.0.1:7500/** 即可打开管理后台。
使用配置的 `dashboard_user` 和 `dashboard_pwd` 登录（默认 admin/admin）。

### 客户端

bash

```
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

# 启动客户端（简易模式）
./target/release/dnn-sec-frpc -c /etc/dnn-sec-frp/frpc.toml

# 或者使用子命令模式
./target/release/dnn-sec-frpc start -c /etc/dnn-sec-frp/frpc.toml
```



### Docker

bash

```
# 构建服务端镜像
docker build -f Dockerfile.server -t dnn-sec-frps .

# 构建客户端镜像
docker build -f Dockerfile.client -t dnn-sec-frpc .

# 运行服务端
docker run -d -p 7000:7000 -p 7500:7500 -p 6000-6100:6000-6100 \
  -v /etc/dnn-sec-frp:/etc/dnn-sec-frp \
  dnn-sec-frps

# 运行客户端
docker run -d \
  -v /etc/dnn-sec-frp/frpc.toml:/etc/dnn-sec-frp/frpc.toml \
  dnn-sec-frpc
```



## CLI 命令

服务端和客户端均支持两种命令行模式：

**简易模式**（推荐快速启动）：

text

```
dnn-sec-frps -c <配置文件路径>     # 直接运行服务端
dnn-sec-frpc -c <配置文件路径>     # 直接运行客户端
```



**子命令模式**（用于服务管理）：

text

```
dnn-sec-frps [run|start|stop|restart|status|sec-config|uninstall] -c <配置文件路径>
dnn-sec-frpc [run|start|stop|restart|status|sec-config|uninstall] -c <配置文件路径>
```



- `run` / `start`：启动服务端/客户端
- `stop`：停止正在运行的实例（服务模式）
- `restart`：重启实例
- `status`：查看服务状态
- `sec-config`：安全配置管理
- `uninstall`：卸载系统服务

### 安全配置

text

```
# 服务端
dnn-sec-frps sec-config rotate-key
dnn-sec-frps sec-config add-whitelist 10.0.0.0/8
dnn-sec-frps sec-config add-blacklist 1.2.3.4/32
dnn-sec-frps sec-config show-config

# 客户端
dnn-sec-frpc sec-config show-config
dnn-sec-frpc sec-config rotate-token
```



## 管理 API

服务端在管理后台端口上提供 RESTful 管理 API：

| 方法   | 端点                       | 描述                 |
| :----- | :------------------------- | :------------------- |
| POST   | `/api/v1/auth/login`       | 认证并获取 JWT       |
| GET    | `/api/v1/clients`          | 列出所有连接的客户端 |
| GET    | `/api/v1/clients/:id`      | 获取客户端详细信息   |
| POST   | `/api/v1/clients/:id/kick` | 踢出客户端           |
| GET    | `/api/v1/users`            | 列出所有用户         |
| POST   | `/api/v1/users`            | 创建用户             |
| PUT    | `/api/v1/users/:name`      | 更新用户             |
| DELETE | `/api/v1/users/:name`      | 删除用户             |
| GET    | `/api/v1/tunnels`          | 列出活跃隧道         |
| GET    | `/api/v1/access-control`   | 获取 ACL 配置        |
| PUT    | `/api/v1/access-control`   | 更新 ACL 配置        |
| GET    | `/api/v1/traffic`          | 获取流量统计数据     |
| GET    | `/api/v1/traffic/quota`    | 获取流量配额         |
| PUT    | `/api/v1/traffic/quota`    | 更新流量配额         |
| GET    | `/metrics`                 | Prometheus 指标      |
| GET    | `/api/v1/stats`            | 服务端统计信息       |

认证方式：HTTP Basic Auth 或 Bearer JWT token。

## 服务端配置参考

toml

```
# 网络
bind_addr = "0.0.0.0"          # 控制连接绑定地址
bind_port = 7000                # 控制连接端口
kcp_bind_port = 7001            # KCP 端口（可选）
vhost_http_port = 80            # HTTP 虚拟主机端口（可选）
vhost_https_port = 443          # HTTPS 虚拟主机端口（可选）
quic_bind_port = 7002           # QUIC 端口（可选）

# 管理后台
dashboard_addr = "0.0.0.0"
dashboard_port = 7500
dashboard_user = "admin"
dashboard_pwd = "admin"
# dashboard_assets_path = "./web-ui/dist"  # 前端文件路径（不设置时自动检测）

# 安全
token = "shared-secret"         # 预共享认证令牌
jwt_secret = "jwt-signing-key"  # JWT 签名密钥（为空时自动生成）
jwt_expiry = 86400              # JWT 令牌有效期（秒）

# TLS
tls_cert = "/path/to/cert.pem"
tls_key = "/path/to/key.pem"
tls_only = false                # 拒绝非 TLS 连接

# 日志
log_level = "info"              # trace, debug, info, warn, error
log_file = "/var/log/frps.log"  # 日志文件路径（可选）
log_max_size = 52428800         # 日志文件最大字节数

# 限制
allow_ports = ["10000-20000"]   # 允许使用的远程端口范围
max_pool_count = 5              # 每个客户端最大工作连接数
max_ports_per_client = 10       # 每个客户端最大代理端口数
heartbeat_timeout = 90          # 心跳超时时间（秒）
user_conn_timeout = 10          # 用户连接超时时间（秒）

# 用户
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

# 访问控制
[access_control]
ip_whitelist = ["10.0.0.0/8"]
ip_blacklist = ["1.2.3.4/32"]
mac_whitelist = []
mac_blacklist = []
default_deny = false

# 流量配额
[[traffic_quota]]
user_name = "dev"
daily_limit = 1073741824        # 1GB
monthly_limit = 107374182400    # 100GB
total_limit = 0                 # 不限
```



## 客户端配置参考

toml

```
# 服务端连接
server_addr = "127.0.0.1"
server_port = 7000
token = "shared-secret"
user = "admin"
password = "admin"

# TLS
tls_enabled = false

# 心跳
heartbeat_interval = 30
heartbeat_timeout = 90

# 日志
log_level = "info"
log_file = "/var/log/frpc.log"

# 代理定义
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



## 协议

控制协议使用二进制帧格式：

text

```
+--------+--------+----+---+--------+---------+
| Magic  | Version|Type|Rsv| Length | Payload |
| 4字节  | 2字节  | 1B | 1B| 4字节  | N字节  |
+--------+--------+----+---+--------+---------+
```



- Magic: `0xD0D0F0F0`
- Version: `1`
- Type: 控制类型字节
- Length: 负载长度（大端序 u32）
- 最大帧大小：64MB

## 许可证

MIT 许可证
