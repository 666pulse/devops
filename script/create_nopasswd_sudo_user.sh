#!/bin/bash

# 功能：创建指定用户并配置无密码sudo（sudoers.d独立文件）
# 用法：sudo ./脚本名 [用户名] （不传参则默认创建worker用户）
# 注意：需以root或有sudo权限的用户执行

# ===================== 配置项（支持命令行参数覆盖） =====================
# 默认用户名：ubuntu；若传入命令行参数$1，则替换为参数值
MEMBER="${1:-ubuntu}"
# sudo免密配置文件路径（sudoers.d目录下，与用户名关联）
SUDO_CONF_FILE="/etc/sudoers.d/${MEMBER}"
# 是否允许用户执行所有免密sudo（如需限定命令，修改下方 SUDO_RULE 即可）
SUDO_RULE="${MEMBER} ALL=(ALL:ALL) NOPASSWD: ALL"

# 示例：仅允许免密执行指定命令（取消注释下方行，注释上方行）
# SUDO_RULE="${MEMBER} ALL=(ALL:ALL) NOPASSWD: /bin/ls, /usr/bin/apt, /bin/mkdir"

# ===================== 函数定义 =====================
# 错误退出函数
error_exit() {
    echo -e "\033[31m错误：$1\033[0m" >&2
    exit 1
}

# 权限校验函数（确保脚本以root/sudo执行）
check_permission() {
    if [ "$(id -u)" -ne 0 ]; then
        error_exit "请以root用户或使用sudo执行此脚本！"
    fi
}

# 检查用户名合法性（避免特殊字符导致配置错误）
check_username_valid() {
    if ! [[ "$MEMBER" =~ ^[a-zA-Z0-9_]+$ ]]; then
        error_exit "用户名不合法！仅允许字母、数字、下划线，当前值：${MEMBER}"
    fi
}

# 检查用户是否已存在
check_user_exists() {
    if id -u "$MEMBER" >/dev/null 2>&1; then
        echo -e "\033[33m警告：用户 ${MEMBER} 已存在，跳过创建步骤\033[0m"
        return 0
    fi
    return 1
}

# 创建用户并加入sudo组
create_user() {
    echo "===== 开始创建用户 ${MEMBER} ====="
    # 创建用户（-m 自动创建家目录，-s 指定shell为bash，--disabled-password 不设置密码）

    # --gecos 选项用于直接指定 GECOS 字段的值，避免交互式输入这些冗余信息。
    # --gecos "" 表示将 GECOS 字段设为空字符串，直接跳过交互式询问，适合脚本自动化场景。
    # GECOS 全称是 General Electric Comprehensive Operating System（通用电气综合操作系统），是早期 Unix 系统的历史遗留命名。
    # 现在已脱离原含义，仅作为：Linux/Unix 中 /etc/passwd 文件每行第 5 个字段的统称，用于存储用户的 “注释/描述信息”（也叫 “用户信息字段”）。

    if ! sudo adduser --gecos "" --disabled-password "$MEMBER"; then
        error_exit "用户 ${MEMBER} 创建失败！"
    fi
    # 将用户加入sudo组
    if ! sudo usermod -aG sudo "$MEMBER"; then
        error_exit "用户 ${MEMBER} 加入sudo组失败！"
    fi
    echo -e "\033[32m用户 ${MEMBER} 创建并加入sudo组成功\033[0m"
}

# 配置无密码sudo（关键：使用visudo避免语法错误）
config_nopasswd_sudo() {
    echo "===== 配置 ${MEMBER} 无密码sudo ====="
    # 先删除旧配置文件（避免重复配置）
    if [ -f "$SUDO_CONF_FILE" ]; then
        sudo rm -f "$SUDO_CONF_FILE" >/dev/null 2>&1
    fi
    # 使用visudo编辑配置文件（自动语法检查，防止sudo配置失效）
    echo "$SUDO_RULE" | sudo tee "$SUDO_CONF_FILE" >/dev/null || error_exit "sudo配置文件写入失败！"
    # 强制设置正确权限（0440，否则sudo会忽略该文件）
    sudo chmod 0440 "$SUDO_CONF_FILE" || error_exit "sudo配置文件权限设置失败！"
    # 再次校验语法（关键！避免配置错误导致sudo不可用）
    if ! sudo visudo -cf "$SUDO_CONF_FILE"; then
        sudo rm -f "$SUDO_CONF_FILE" # 语法错误则删除文件，避免影响sudo
        error_exit "sudo配置语法错误，已清理无效配置！"
    fi
    echo -e "\033[32m${MEMBER} 无密码sudo配置成功（配置文件：${SUDO_CONF_FILE}）\033[0m"
}

# 验证配置是否生效
verify_sudo_config() {
    echo "===== 验证 ${MEMBER} 无密码sudo是否生效 ====="
    # 切换到目标用户执行sudo命令（-n 非交互模式，无密码则执行成功，否则失败）
    su - "$MEMBER" -c "sudo -n ls /root >/dev/null 2>&1"
    if [ $? -eq 0 ]; then
        echo -e "\033[32m✅ 验证通过：${MEMBER} 无密码sudo已生效\033[0m"
    else
        echo -e "\033[31m❌ 验证失败：${MEMBER} 无密码sudo未生效，请检查配置\033[0m"
    fi
}

# ===================== 主流程 =====================
main() {
    # 1. 权限校验
    check_permission
    # 2. 校验用户名合法性
    check_username_valid
    # 3. 检查用户是否存在
    if ! check_user_exists; then
        # 4. 创建用户（仅当用户不存在时执行）
        create_user
    fi
    # 5. 配置无密码sudo
    config_nopasswd_sudo
    # 6. 验证配置
    verify_sudo_config

    echo -e "\n===== 操作完成 =====
用户：${MEMBER}
sudo免密配置文件：${SUDO_CONF_FILE}
配置规则：${SUDO_RULE}"
}

# 执行主流程
main