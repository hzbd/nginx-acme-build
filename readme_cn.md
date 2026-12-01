# NGINX with ACME Module Auto-Builder

[English](./readme.md)

[![Build and Release NGINX Package](https://github.com/hzbd/nginx-acme-build/actions/workflows/release-with-acme-module.yml/badge.svg)](https://github.com/hzbd/nginx-acme-build/actions/workflows/release-with-acme-module.yml)

本项目使用 GitHub Actions 自动构建一个**完全可移植、自包含的 NGINX 软件包**。该软件包内置了官方的 [Nginx-ACME](https://github.com/nginx/nginx-acme) 模块，目前支持 **Debian 12 / 13**、**Ubuntu 22.04 / 24.04** 和 **macOS（Apple Silicon / arm64）** 构建。

这个工作流的核心设计理念是**可移植相对路径**。它通过在编译时指定**相对路径**，创建了一个不依赖于系统目录结构（如 `/etc/nginx` 或 `/var/log/nginx`）的 NGINX 环境。在 Linux 或 macOS 上下载解压到任意目录后，即可通过 `nginxctl.sh` 直接管理运行。

> **关于 Windows 说明**：上游 `nginx/nginx-acme` 源码目前依赖纯 Unix 接口（`std::os::unix`、POSIX socket、`timegm`），暂不支持原生 Windows 构建。Windows 11 用户可通过 WSL2 直接运行 Ubuntu / Debian 构建产物。

## ✨ 核心特性

-   **完全可移植**: 零依赖！所有路径（日志、PID、临时文件）在编译时都设为相对路径，所有文件都包含在一个目录中。
-   **自动版本跟踪**: 自动检测并基于最新的 NGINX 稳定版进行构建。
-   **手动版本指定**: 支持手动触发工作流，以构建任何特定的 NGINX 版本。
-   **开箱即用**: 包含清晰的 `nginx.conf` 和 `vhost` 示例，大大简化了配置过程。
-   **自动化发布**: 编译成功后，自动创建包含 `.tar.gz` 压缩包的 GitHub Release。
-   **安全与校验**: 每个版本都提供 SHA256 校验和，确保文件完整性。

## 📁 软件包目录结构

下载并解压后，您会得到一个结构清晰、立即可用的 NGINX 环境：

```
nginx_acme/
├── acme/           # 用于存放 ACME 账户密钥、证书和挑战文件
├── logs/           # 存放 access.log 和 error.log
├── modules/        # 存放 ngx_http_acme_module.so 动态模块
├── run/            # 存放 nginx.pid 文件
├── sbin/           # 存放 nginx 二进制可执行文件
├── nginxctl.sh     # nginx 生命周期管理脚本
├── temp/           # 存放代理、FastCGI 等临时文件
├── vhost/          # 【重要】存放您的网站配置文件
├── mime.types      # MIME 类型定义文件
├── nginx.conf      # 主配置文件
├── BUILD-INFO      # 构建信息（NGINX 版本、ACME 模块 commit）
└── README.txt      # 包含在此处的快速入门指南
```

## 🚀 使用指南

下载的软件包被设计为通过附带的 `nginxctl.sh` 脚本进行完整管理，这大大简化了操作。

### 第一步：下载并解压

1.  访问本仓库的 **[Releases 页面](https://github.com/hzbd/nginx-acme-build/releases)**。
2.  从 "Assets" 区域下载与您操作系统相匹配的压缩包：
    -   Debian：`...-debian12.tar.gz`、`...-debian13.tar.gz`
    -   Ubuntu：`...-ubuntu22.04.tar.gz`、`...-ubuntu24.04.tar.gz`
    -   macOS (Apple Silicon)：`...-macos-arm64.tar.gz`（需提前通过 Homebrew 安装运行时依赖：`brew install openssl@3 pcre2`）
3.  解压文件：
    ```bash
    tar -xzf <archive-name>.tar.gz
    cd nginx_acme
    ```
    **重要提示**: 如果您的系统上已通过 `apt` 或 Homebrew 安装了 NGINX，请先停止并禁用它（如 `sudo systemctl stop nginx` 或 `brew services stop nginx`），以释放 80 和 443 端口。

### 第二步：配置您的网站

1.  **检查主配置**: 主配置文件 `nginx.conf` 已包含在内。您可能需要根据 `conf/nginx.conf` 模板的设计，在其中启用 `load_module` 指令。
2.  **设置您的站点**: 复制 vhost 模板以创建您网站的配置文件。
    ```bash
    cp vhost/default.conf.example vhost/your_site.conf
    ```
3.  **编辑配置**: 打开 `vhost/your_site.conf` 文件，更新您的域名、路径和其他设置。

### 第三步：使用 `nginxctl.sh` 管理 NGINX

此脚本兼容 Linux（Debian / Ubuntu）与 macOS，会自动识别脚本所在目录作为运行根目录（无需手动修改路径；也支持通过环境变量 `NGINX_HOME`、`NGINX_CONF`、`PID_FILE` 覆盖）。

1.  **赋予执行权限 (仅需一次)**:
    ```bash
    chmod +x nginxctl.sh
    ```

2.  **使用脚本命令**:
    -   **测试配置**: 脚本在启动、重载或重启前会自动测试配置，以防出错。
        ```bash
        ./nginxctl.sh test
        ```
    -   **启动 NGINX**:
        ```bash
        ./nginxctl.sh start
        ```
    -   **查看状态**:
        ```bash
        ./nginxctl.sh status
        ```
    -   **重载配置 (修改配置文件后)**:
        ```bash
        ./nginxctl.sh reload
        ```
    -   **平滑重启**:
        ```bash
        ./nginxctl.sh restart
        ```
    -   **重新打开日志文件**:
        ```bash
        ./nginxctl.sh reopen
        ```
    -   **平滑停止 (等待当前连接处理完毕)**:
        ```bash
        ./nginxctl.sh quit
        ```
    -   **立即停止**:
        ```bash
        ./nginxctl.sh stop
        ```
    -   **查看版本与编译参数**:
        ```bash
        ./nginxctl.sh version
        ```

## ⚠️ 重要提示：关于可移植性

本软件包被设计为一个独立的“绿色软件”，**不能**用于替换由 Debian/Ubuntu 官方 `apt` 包安装的 `/usr/sbin/nginx` 文件。

直接替换会导致路径冲突、模块不兼容和系统包管理器损坏等严重问题。请将此软件包作为一个完整的、自包含的服务来运行。

## 🔧 构建您自己的版本

如果您需要一个特定（甚至是旧的，但至少是 1.27.4 以后的版本）NGINX 版本，或者想要自定义编译参数，您可以轻松地 fork 本仓库并自行构建。

1.  **Fork 本仓库**: 点击页面右上角的 'Fork' 按钮。
2.  **启用 Actions**: 在您 fork 后的仓库页面，进入 'Actions' 标签页，并按提示启用 GitHub Actions。
3.  **手动触发构建**:
    *   在左侧边栏点击 'Build and Release NGINX with ACME Module Package' 工作流。
    *   点击右侧的 'Run workflow' 下拉按钮。
    *   在 'Optional: Specify an NGINX version to build' 输入框中，填入您想要构建的 NGINX 版本号（例如 `1.26.1`）。
    *   点击绿色的 'Run workflow' 按钮开始构建。
4.  **获取产物**: 构建完成后，一个新的 Release 将会自动创建在您自己仓库的 'Releases' 页面，您可以从中下载您的定制软件包。
