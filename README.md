# 🚀 Xray SOCKS5 / HTTP / HTTPS 一键部署脚本

这是一个基于 Xray-core 的轻量级 **SOCKS5 / HTTP / HTTPS** 多协议代理一键部署脚本。
适用于 CentOS、Debian、Ubuntu 等主流 Linux 发行版，运行后将同时部署三种代理并自动生成 HTTPS 代理所需的自签名 TLS 证书。

## 📦 默认配置

| 代理类型 | 端口 | 用户名 | 密码 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| **SOCKS5** | `10010` | `web` | `250564560` | 支持 TCP & UDP |
| **HTTP** | `10011` | `web` | `250564560` | 标准 HTTP 代理（支持 HTTPS CONNECT 隧道） |
| **HTTPS** | `10012` | `web` | `250564560` | HTTP over TLS（自动生成自签名证书） |

> 证书路径：`/usr/local/etc/xray/cert.crt`、私钥路径：`/usr/local/etc/xray/private.key`。  
> 由于 HTTPS 代理默认使用自签名证书，部分客户端连接时需开启“跳过证书验证 / 允许不安全证书”，或将 `/usr/local/etc/xray/cert.crt` 添加到信任列表。

## 🛠️ 安装说明

### 1. 运行一键脚本
使用 **Root** 用户登录服务器，复制并运行以下命令：

```bash
bash <(curl -Ls https://raw.githubusercontent.com/obace/ss/refs/heads/main/install.sh)
```

### 2. 测试连接示例

```bash
# 测试 SOCKS5 代理
curl -x socks5h://web:250564560@<服务器IP>:10010 https://api.ipify.org

# 测试 HTTP 代理
curl -x http://web:250564560@<服务器IP>:10011 https://api.ipify.org

# 测试 HTTPS 代理（自签名证书需加 --proxy-insecure）
curl --proxy-insecure -x https://web:250564560@<服务器IP>:10012 https://api.ipify.org
```
