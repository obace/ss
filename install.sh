#!/bin/bash

# ==========================================
# Xray-core SOCKS5 / HTTP / HTTPS 一键部署脚本
# SOCKS5: 10010 | HTTP: 10011 | HTTPS: 10012
# 用户: web | 密码: 250564560
# ==========================================

# 字体颜色配置
RED="\033[31m"      # Error message
GREEN="\033[32m"    # Success message
YELLOW="\033[33m"   # Warning message
PLAIN="\033[0m"     # Reset to default

# 固定配置信息
SOCKS_PORT=10010
HTTP_PORT=10011
HTTPS_PORT=10012
USERNAME="web"
PASSWORD="250564560"

CERT_DIR="/usr/local/etc/xray"
CERT_FILE="${CERT_DIR}/cert.crt"
KEY_FILE="${CERT_DIR}/private.key"

# 检查是否为 Root 用户
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}错误: 必须使用 root 用户运行此脚本！${PLAIN}"
   exit 1
fi

echo -e "${GREEN}正在开始部署 Xray SOCKS5 / HTTP / HTTPS 代理...${PLAIN}"

# 1. 安装必要依赖
echo -e "${YELLOW}1. 安装依赖环境...${PLAIN}"
if [[ -f /etc/redhat-release ]]; then
    if command -v dnf >/dev/null 2>&1; then
        dnf install -y curl wget unzip tar openssl
    else
        yum update -y
        yum install -y curl wget unzip tar openssl
    fi
elif grep -qiE "debian|ubuntu" /etc/os-release 2>/dev/null || grep -qiE "debian|ubuntu" /etc/issue 2>/dev/null; then
    apt-get update -y
    apt-get install -y curl wget unzip tar openssl
else
    echo -e "${RED}不支持的操作系统，请使用 CentOS, Debian 或 Ubuntu${PLAIN}"
    exit 1
fi

# 2. 架构检测与下载 Xray
echo -e "${YELLOW}2. 检测系统架构并下载 Xray-core...${PLAIN}"
ARCH=$(uname -m)
case $ARCH in
    x86_64)
        DOWNLOAD_URL="https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip"
        ;;
    aarch64)
        DOWNLOAD_URL="https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-arm64-v8a.zip"
        ;;
    *)
        echo -e "${RED}不支持的架构: $ARCH${PLAIN}"
        exit 1
        ;;
esac

# 创建临时目录并下载
rm -rf /tmp/xray_install
mkdir -p /tmp/xray_install
cd /tmp/xray_install || exit 1
wget -O xray.zip "$DOWNLOAD_URL"

if [ $? -ne 0 ]; then
    echo -e "${RED}下载失败，请检查网络连接！${PLAIN}"
    exit 1
fi

# 解压并安装
unzip -o xray.zip
mkdir -p /usr/local/bin/
mkdir -p /usr/local/share/xray/
mkdir -p "$CERT_DIR"

mv -f xray /usr/local/bin/
mv -f geoip.dat /usr/local/share/xray/
mv -f geosite.dat /usr/local/share/xray/
chmod +x /usr/local/bin/xray

# 获取公网 IPv4（用于生成自签名证书 SAN 和输出连接信息）
IP=$(curl -s4 --max-time 5 ipv4.icanhazip.com | tr -d '[:space:]')
if [[ -z "$IP" ]]; then
    IP=$(curl -s4 --max-time 5 ifconfig.me | tr -d '[:space:]')
fi

# 3. 生成自签名 TLS 证书（用于 HTTPS 代理）
echo -e "${YELLOW}3. 生成 HTTPS 代理自签名 TLS 证书...${PLAIN}"
OPENSSL_CONF="/tmp/xray_install/openssl.cnf"
cat > "$OPENSSL_CONF" <<EOF
[req]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = dn
x509_extensions = v3_req

[dn]
CN = ${IP:-localhost}

[v3_req]
basicConstraints = CA:FALSE
keyUsage = digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = localhost
EOF

if [[ "$IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "IP.1 = $IP" >> "$OPENSSL_CONF"
fi

openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout "$KEY_FILE" -out "$CERT_FILE" \
    -config "$OPENSSL_CONF" -extensions v3_req >/dev/null 2>&1

if [ $? -ne 0 ]; then
    echo -e "${RED}TLS 证书生成失败！${PLAIN}"
    exit 1
fi
chmod 600 "$KEY_FILE"
chmod 644 "$CERT_FILE"

# 4. 写入配置文件
echo -e "${YELLOW}4. 生成配置文件 (SOCKS5: $SOCKS_PORT, HTTP: $HTTP_PORT, HTTPS: $HTTPS_PORT)...${PLAIN}"
cat > /usr/local/etc/xray/config.json <<EOF
{
  "log": {
    "loglevel": "warning"
  },
  "inbounds": [
    {
      "tag": "socks-in",
      "port": $SOCKS_PORT,
      "protocol": "socks",
      "settings": {
        "auth": "password",
        "accounts": [
          {
            "user": "$USERNAME",
            "pass": "$PASSWORD"
          }
        ],
        "udp": true
      },
      "sniffing": {
        "enabled": true,
        "destOverride": ["http", "tls"]
      }
    },
    {
      "tag": "http-in",
      "port": $HTTP_PORT,
      "protocol": "http",
      "settings": {
        "accounts": [
          {
            "user": "$USERNAME",
            "pass": "$PASSWORD"
          }
        ],
        "allowTransparent": false
      },
      "sniffing": {
        "enabled": true,
        "destOverride": ["http", "tls"]
      }
    },
    {
      "tag": "https-in",
      "port": $HTTPS_PORT,
      "protocol": "http",
      "settings": {
        "accounts": [
          {
            "user": "$USERNAME",
            "pass": "$PASSWORD"
          }
        ],
        "allowTransparent": false
      },
      "streamSettings": {
        "network": "tcp",
        "security": "tls",
        "tlsSettings": {
          "alpn": ["http/1.1"],
          "certificates": [
            {
              "certificateFile": "$CERT_FILE",
              "keyFile": "$KEY_FILE"
            }
          ]
        }
      },
      "sniffing": {
        "enabled": true,
        "destOverride": ["http", "tls"]
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "settings": {}
    }
  ]
}
EOF

# 5. 配置 Systemd 服务
echo -e "${YELLOW}5. 配置 Systemd 守护进程...${PLAIN}"
cat > /etc/systemd/system/xray.service <<EOF
[Unit]
Description=Xray Service
Documentation=https://github.com/xtls
After=network.target nss-lookup.target

[Service]
User=root
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ExecStart=/usr/local/bin/xray run -config /usr/local/etc/xray/config.json
Restart=on-failure
RestartPreventExitStatus=23

[Install]
WantedBy=multi-user.target
EOF

# 6. 启动服务
echo -e "${YELLOW}6. 启动服务并设置开机自启...${PLAIN}"
systemctl daemon-reload
systemctl enable xray
systemctl restart xray

# 7. 放行防火墙端口 (尝试常用防火墙命令)
echo -e "${YELLOW}7. 尝试放行防火墙端口 ($SOCKS_PORT, $HTTP_PORT, $HTTPS_PORT)...${PLAIN}"
if command -v ufw >/dev/null 2>&1; then
    for p in $SOCKS_PORT $HTTP_PORT $HTTPS_PORT; do
        ufw allow "$p/tcp"
    done
    ufw allow "$SOCKS_PORT/udp"
    ufw reload
fi
if command -v firewall-cmd >/dev/null 2>&1; then
    for p in $SOCKS_PORT $HTTP_PORT $HTTPS_PORT; do
        firewall-cmd --zone=public --add-port="$p/tcp" --permanent
    done
    firewall-cmd --zone=public --add-port="$SOCKS_PORT/udp" --permanent
    firewall-cmd --reload
fi
if command -v iptables >/dev/null 2>&1; then
    for p in $SOCKS_PORT $HTTP_PORT $HTTPS_PORT; do
        iptables -C INPUT -p tcp --dport "$p" -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport "$p" -j ACCEPT
    done
    iptables -C INPUT -p udp --dport "$SOCKS_PORT" -j ACCEPT 2>/dev/null || iptables -I INPUT -p udp --dport "$SOCKS_PORT" -j ACCEPT
fi

# 8. 验证状态并输出结果
STATUS=$(systemctl is-active xray)
DISPLAY_IP=${IP:-"<服务器IP>"}

echo "------------------------------------------------"
if [ "$STATUS" == "active" ]; then
    echo -e "${GREEN}安装成功！Xray SOCKS5 / HTTP / HTTPS 服务已启动。${PLAIN}"
    echo -e "服务器地址 (IP): ${GREEN}$DISPLAY_IP${PLAIN}"
    echo -e "用户名 (User):   ${GREEN}$USERNAME${PLAIN}"
    echo -e "密码 (Pass):     ${GREEN}$PASSWORD${PLAIN}"
    echo "------------------------------------------------"
    echo -e "SOCKS5 端口: ${GREEN}$SOCKS_PORT${PLAIN}"
    echo -e "SOCKS5 链接: ${GREEN}socks5://$USERNAME:$PASSWORD@$DISPLAY_IP:$SOCKS_PORT${PLAIN}"
    echo "------------------------------------------------"
    echo -e "HTTP   端口: ${GREEN}$HTTP_PORT${PLAIN}"
    echo -e "HTTP   链接: ${GREEN}http://$USERNAME:$PASSWORD@$DISPLAY_IP:$HTTP_PORT${PLAIN}"
    echo "------------------------------------------------"
    echo -e "HTTPS  端口: ${GREEN}$HTTPS_PORT${PLAIN}"
    echo -e "HTTPS  链接: ${GREEN}https://$USERNAME:$PASSWORD@$DISPLAY_IP:$HTTPS_PORT${PLAIN}"
    echo -e "${YELLOW}注: HTTPS 代理使用自签名证书 (${CERT_FILE})，客户端连接时需允许不安全证书或信任该证书。${PLAIN}"
else
    echo -e "${RED}安装可能失败，服务状态: $STATUS${PLAIN}"
    echo -e "请尝试运行命令查看日志: journalctl -u xray --no-pager"
fi
echo "------------------------------------------------"

# 清理临时文件
rm -rf /tmp/xray_install
