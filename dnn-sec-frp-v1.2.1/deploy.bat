@echo off
REM DNN Secure FRP - Windows Deployment Script

setlocal enabledelayedexpansion

echo [INFO] Starting DNN Secure FRP Windows deployment...

REM Check for administrator privileges
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo [ERROR] This script must be run as Administrator
    exit /b 1
)

REM Create directories
echo [INFO] Creating directories...
if not exist "C:\Program Files\DNN-Sec-FRP" mkdir "C:\Program Files\DNN-Sec-FRP"
if not exist "C:\ProgramData\DNN-Sec-FRP" mkdir "C:\ProgramData\DNN-Sec-FRP"
if not exist "C:\ProgramData\DNN-Sec-FRP\logs" mkdir "C:\ProgramData\DNN-Sec-FRP\logs"
if not exist "C:\ProgramData\DNN-Sec-FRP\data" mkdir "C:\ProgramData\DNN-Sec-FRP\data"

REM Install binaries
echo [INFO] Installing binaries...
set "SCRIPT_DIR=%~dp0"

if exist "%SCRIPT_DIR%target\release\dnn-sec-frps.exe" (
    copy /Y "%SCRIPT_DIR%target\release\dnn-sec-frps.exe" "C:\Program Files\DNN-Sec-FRP\"
    echo [INFO] Installed dnn-sec-frps.exe
) else (
    echo [WARN] dnn-sec-frps.exe not found
)

if exist "%SCRIPT_DIR%target\release\dnn-sec-frpc.exe" (
    copy /Y "%SCRIPT_DIR%target\release\dnn-sec-frpc.exe" "C:\Program Files\DNN-Sec-FRP\"
    echo [INFO] Installed dnn-sec-frpc.exe
) else (
    echo [WARN] dnn-sec-frpc.exe not found
)

REM Generate server config
if not exist "C:\ProgramData\DNN-Sec-FRP\frps.toml" (
    echo [INFO] Generating default server configuration...
    (
        echo bind_addr = "0.0.0.0"
        echo bind_port = 7000
        echo.
        echo dashboard_addr = "0.0.0.0"
        echo dashboard_port = 7500
        echo dashboard_user = "admin"
        echo dashboard_pwd = "admin"
        echo.
        echo token = "change-me-to-a-secure-token"
        echo jwt_secret = "change-me-to-a-secure-jwt-secret"
        echo jwt_expiry = 86400
        echo.
        echo log_level = "info"
        echo log_file = "C:\\ProgramData\\DNN-Sec-FRP\\logs\\frps.log"
        echo.
        echo max_pool_count = 5
        echo max_ports_per_client = 10
        echo heartbeat_timeout = 90
    ) > "C:\ProgramData\DNN-Sec-FRP\frps.toml"
)

REM Generate client config
if not exist "C:\ProgramData\DNN-Sec-FRP\frpc.toml" (
    echo [INFO] Generating default client configuration...
    (
        echo server_addr = "127.0.0.1"
        echo server_port = 7000
        echo.
        echo token = "change-me-to-match-server"
        echo user = "admin"
        echo password = "admin"
        echo.
        echo log_level = "info"
        echo log_file = "C:\\ProgramData\\DNN-Sec-FRP\\logs\\frpc.log"
        echo.
        echo [[proxies]]
        echo name = "ssh"
        echo proxy_type = "tcp"
        echo local_ip = "127.0.0.1"
        echo local_port = 22
        echo remote_port = 6000
    ) > "C:\ProgramData\DNN-Sec-FRP\frpc.toml"
)

REM Install Windows services using nssm if available
where nssm >nul 2>&1
if %errorLevel% equ 0 (
    echo [INFO] Installing Windows services via NSSM...

    nssm install dnn-sec-frps "C:\Program Files\DNN-Sec-FRP\dnn-sec-frps.exe" start -c "C:\ProgramData\DNN-Sec-FRP\frps.toml"
    nssm set dnn-sec-frps AppDirectory "C:\ProgramData\DNN-Sec-FRP"
    nssm set dnn-sec-frps DisplayName "DNN Secure FRP Server"
    nssm set dnn-sec-frps Start SERVICE_AUTO_START
    nssm set dnn-sec-frps ObjectName LocalSystem

    nssm install dnn-sec-frpc "C:\Program Files\DNN-Sec-FRP\dnn-sec-frpc.exe" start -c "C:\ProgramData\DNN-Sec-FRP\frpc.toml"
    nssm set dnn-sec-frpc AppDirectory "C:\ProgramData\DNN-Sec-FRP"
    nssm set dnn-sec-frpc DisplayName "DNN Secure FRP Client"
    nssm set dnn-sec-frpc Start SERVICE_AUTO_START
    nssm set dnn-sec-frpc ObjectName LocalSystem

    echo [INFO] Services installed. Start with: nssm start dnn-sec-frps
) else (
    echo [WARN] NSSM not found. Install NSSM to register as Windows services.
    echo        Alternatively, use Task Scheduler to start at login.
)

REM Configure Windows Firewall
echo [INFO] Configuring Windows Firewall...
netsh advfirewall firewall add rule name="DNN-Sec-FRP Server" dir=in action=allow protocol=tcp localport=7000 >nul 2>&1
netsh advfirewall firewall add rule name="DNN-Sec-FRP Dashboard" dir=in action=allow protocol=tcp localport=7500 >nul 2>&1
netsh advfirewall firewall add rule name="DNN-Sec-FRP Proxy Ports" dir=in action=allow protocol=tcp localport=6000-6100 >nul 2>&1

echo.
echo [INFO] Deployment complete!
echo.
echo   Server binary: C:\Program Files\DNN-Sec-FRP\dnn-sec-frps.exe
echo   Client binary: C:\Program Files\DNN-Sec-FRP\dnn-sec-frpc.exe
echo   Config dir:    C:\ProgramData\DNN-Sec-FRP\
echo.
echo   Start server:  dnn-sec-frps.exe start -c frps.toml
echo   Start client:  dnn-sec-frpc.exe start -c frpc.toml
echo.
echo   Dashboard:     http://localhost:7500
echo.
echo [WARN] IMPORTANT: Change default passwords in configuration files!

endlocal
