#!/bin/zsh
## Docker Registry 镜像换源工具 (macOS 版)
## 基于 https://github.com/SuperManito/LinuxMirrors 适配
## 仅支持修改 registry-mirrors，不涉及 Docker Engine 安装

## ======================== 镜像列表 ========================

mirror_list_registry=(
    "docker.1ms.run"
    "dockerproxy.net"
    "docker.m.daocloud.io"
    "docker.1panel.live"
    "registry.cn-hangzhou.aliyuncs.com"
    "registry.cn-shanghai.aliyuncs.com"
    "registry.cn-qingdao.aliyuncs.com"
    "registry.cn-beijing.aliyuncs.com"
    "registry.cn-zhangjiakou.aliyuncs.com"
    "registry.cn-huhehaote.aliyuncs.com"
    "registry.cn-wulanchabu.aliyuncs.com"
    "registry.cn-shenzhen.aliyuncs.com"
    "registry.cn-heyuan.aliyuncs.com"
    "registry.cn-guangzhou.aliyuncs.com"
    "registry.cn-chengdu.aliyuncs.com"
    "registry.cn-hongkong.aliyuncs.com"
    "registry.ap-northeast-1.aliyuncs.com"
    "registry.ap-southeast-1.aliyuncs.com"
    "registry.ap-southeast-3.aliyuncs.com"
    "registry.ap-southeast-5.aliyuncs.com"
    "registry.eu-central-1.aliyuncs.com"
    "registry.eu-west-1.aliyuncs.com"
    "registry.us-west-1.aliyuncs.com"
    "registry.us-east-1.aliyuncs.com"
    "registry.me-east-1.aliyuncs.com"
    "mirror.ccs.tencentyun.com"
    "gcr.io"
    "asia.gcr.io"
    "eu.gcr.io"
    "registry.hub.docker.com"
)

mirror_labels_zh=(
    "毫秒镜像（推荐）"
    "Docker Proxy"
    "DaoCloud"
    "1Panel 镜像"
    "阿里云（杭州）"
    "阿里云（上海）"
    "阿里云（青岛）"
    "阿里云（北京）"
    "阿里云（张家口）"
    "阿里云（呼和浩特）"
    "阿里云（乌兰察布）"
    "阿里云（深圳）"
    "阿里云（河源）"
    "阿里云（广州）"
    "阿里云（成都）"
    "阿里云（香港）"
    "阿里云（日本 - 东京）"
    "阿里云（新加坡）"
    "阿里云（马来西亚 - 吉隆坡）"
    "阿里云（印尼 - 雅加达）"
    "阿里云（德国 - 法兰克福）"
    "阿里云（英国 - 伦敦）"
    "阿里云（美西 - 硅谷）"
    "阿里云（美东 - 弗吉尼亚）"
    "阿里云（阿联酋 - 迪拜）"
    "腾讯云"
    "Google Cloud（北美）"
    "Google Cloud（亚洲）"
    "Google Cloud（欧洲）"
    "Docker Hub 官方源（恢复默认）"
)

## ======================== 颜色与样式 ========================

RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
BLUE='\033[34m'
PURPLE='\033[35m'
CYAN='\033[36m'
PLAIN='\033[0m'
BOLD='\033[1m'
DIM='\033[2m'
SUCCESS="\033[1;32m✔${PLAIN}"
COMPLETE="\033[1;32m✔${PLAIN}"
WARN="\033[1;43m WARN ${PLAIN}"
ERROR="\033[1;31m✘${PLAIN}"
TIP="\033[1;44m TIP ${PLAIN}"
WORKING="\033[1;36m◉${PLAIN}"

## ======================== 全局变量 ========================

SOURCE_REGISTRY=""
DOCKER_CONFIG=""
DOCKER_CONFIG_BACKUP=""
IGNORE_BACKUP="false"
SKIP_RESTART="false"
PURE_MODE="false"
_DOCKER_TYPE=""

## ======================== 工具函数 ========================

function command_exists() {
    command -v "$@" &>/dev/null
}

function output_error() {
    [ "$1" ] && echo -e "\n$ERROR $1\n"
    exit 1
}

function output_warn() {
    echo -e "\n$WARN $1"
}

function output_tip() {
    echo -e "\n$TIP $1"
}

## ======================== Docker 环境检测 ========================

function detect_docker() {
    if ! command_exists docker; then
        echo -e "\n$ERROR 未检测到 Docker 环境\n"
        echo -e "  推荐安装方式："
        echo -e ""
        echo -e "  Docker Desktop  ${CYAN}brew install --cask docker${PLAIN}"
        echo -e "  OrbStack        ${CYAN}brew install orbstack${PLAIN}"
        echo -e "  Colima          ${CYAN}brew install colima${PLAIN}"
        echo -e ""
        echo -e "  或访问官网下载: ${BLUE}https://www.docker.com/products/docker-desktop/${PLAIN}"
        echo ""
        exit 1
    fi
}

function detect_docker_type() {
    if [[ -n "${_DOCKER_TYPE}" ]]; then
        echo "${_DOCKER_TYPE}"
        return
    fi

    # OrbStack 优先检测（它接管 docker 命令）
    if [[ -d "/Applications/OrbStack.app" ]] || command_exists orbctl; then
        _DOCKER_TYPE="orbstack"
    # Colima
    elif command_exists colima && colima list 2>/dev/null | grep -qv "^PROFILE"; then
        _DOCKER_TYPE="colima"
    # Rancher Desktop
    elif [[ -d "/Applications/Rancher Desktop.app" ]]; then
        _DOCKER_TYPE="rancher"
    # Docker Desktop
    elif [[ -d "/Applications/Docker.app" ]]; then
        _DOCKER_TYPE="docker-desktop"
    # 通过 docker info 兜底
    else
        local info
        info="$(docker info 2>/dev/null || true)"
        if echo "${info}" | grep -qi "orbstack"; then
            _DOCKER_TYPE="orbstack"
        elif echo "${info}" | grep -qi "colima"; then
            _DOCKER_TYPE="colima"
        elif echo "${info}" | grep -qi "docker desktop"; then
            _DOCKER_TYPE="docker-desktop"
        else
            _DOCKER_TYPE="unknown"
        fi
    fi
    echo "${_DOCKER_TYPE}"
}

function get_config_path() {
    DOCKER_CONFIG="$HOME/.docker/daemon.json"
    DOCKER_CONFIG_BACKUP="${DOCKER_CONFIG}.bak"
    mkdir -p "$(dirname "${DOCKER_CONFIG}")"
}

## ======================== 交互式选择 ========================

## 绘制当前页的镜像列表
function _draw_menu_page() {
    local selected=$1
    local start=$2
    local page_size=$3
    local end=$((start + page_size))
    local total=${#mirror_list_registry[@]}
    [[ ${end} -gt ${total} ]] && end=${total}

    tput rc 2>/dev/null
    for ((i = start; i < end; i++)); do
        local label="${mirror_labels_zh[$i]}"
        if [[ ${i} -eq ${selected} ]]; then
            printf "\r\033[K  \033[1;36m❯\033[0m \033[1m%s\033[0m\n" "${label}"
        else
            printf "\r\033[K    %s\n" "${label}"
        fi
    done
    # 清除上一页可能残留的行
    for ((i = end; i < start + page_size; i++)); do
        printf "\r\033[K\n"
    done
}

## 清除菜单
function _cleanup_menu() {
    local page_size=$1
    tput rc 2>/dev/null
    for ((i = 0; i <= page_size; i++)); do
        printf "\r\033[K\n"
    done
    tput rc 2>/dev/null
    tput cnorm 2>/dev/null
}

## 打印编号列表（tput 不可用时的回退方案）
function _print_numbered_list() {
    local total=${#mirror_list_registry[@]}
    for ((i = 0; i < total; i++)); do
        printf "❖  %-45s %3s)\n" "${mirror_labels_zh[$i]}" "$((i + 1))"
    done
}

## 选择镜像
function choose_mirrors() {
    [[ -n "${SOURCE_REGISTRY}" ]] && return

    local total=${#mirror_list_registry[@]}
    local selected=0
    local start=0

    if command_exists tput; then
        local page_size=$(($(tput lines 2>/dev/null || echo 24) - 6))
        [[ ${page_size} -lt 5 ]] && page_size=5
        [[ ${page_size} -gt ${total} ]] && page_size=${total}

        echo -e "\n ${BOLD}请选择 Docker Registry 镜像加速站 (↑↓ 选择, Enter 确认, q 取消):${PLAIN}\n"
        tput sc 2>/dev/null
        tput civis 2>/dev/null
        _draw_menu_page ${selected} ${start} ${page_size}

        trap 'tput cnorm 2>/dev/null; exit 1' INT

        while true; do
            local key seq
            IFS= read -rsn1 key
            case "${key}" in
            $'\x1b')
                IFS= read -rsn2 -t 0.1 seq
                case "${seq}" in
                '[A') # ↑
                    [[ ${selected} -gt 0 ]] && ((selected--))
                    [[ ${selected} -lt ${start} ]] && ((start--))
                    ;;
                '[B') # ↓
                    [[ ${selected} -lt $((total - 1)) ]] && ((selected++))
                    [[ ${selected} -ge $((start + page_size)) ]] && ((start++))
                    ;;
                esac
                ;;
            '') # Enter
                _cleanup_menu ${page_size}
                trap - INT
                SOURCE_REGISTRY="${mirror_list_registry[$selected]}"
                echo -e "\n${GREEN}➜${PLAIN}  ${BOLD}${mirror_labels_zh[$selected]}${PLAIN}"
                return
                ;;
            q | Q)
                _cleanup_menu ${page_size}
                trap - INT
                echo -e "\n已取消"
                exit 0
                ;;
            esac
            _draw_menu_page ${selected} ${start} ${page_size}
        done
    else
        # 无 tput，使用编号列表
        echo ''
        _print_numbered_list
        while true; do
            echo ''
            read -rp "${BOLD}└─ 请选择 [ 1-${total} ]：${PLAIN}" INPUT
            case "${INPUT}" in
            [1-9] | [1-9][0-9])
                local idx=$((INPUT - 1))
                if [[ ${idx} -lt ${total} ]]; then
                    SOURCE_REGISTRY="${mirror_list_registry[$idx]}"
                    echo -e "\n${GREEN}➜${PLAIN}  ${BOLD}${mirror_labels_zh[$idx]}${PLAIN}"
                    break
                fi
                ;;
            esac
            output_warn "请输入有效序号 (1-${total})"
        done
    fi
}

## ======================== 配置文件操作 ========================

function backup_config() {
    [[ ! -e "${DOCKER_CONFIG}" ]] && return

    if [[ -e "${DOCKER_CONFIG_BACKUP}" ]]; then
        if [[ "${IGNORE_BACKUP}" == "true" ]]; then
            return
        fi
        echo -e "\n${WARN} 已存在备份文件 ${DIM}${DOCKER_CONFIG_BACKUP}${PLAIN}"
        read -rp "$(echo -e "${BOLD}└─ 覆盖备份？[Y/n] ${PLAIN}")" INPUT
        [[ -z "${INPUT}" ]] && INPUT=Y
        case "${INPUT}" in
        [Yy] | [Yy][Ee][Ss])
            cp -v "${DOCKER_CONFIG}" "${DOCKER_CONFIG_BACKUP}"
            ;;
        esac
    else
        cp -v "${DOCKER_CONFIG}" "${DOCKER_CONFIG_BACKUP}"
        echo -e "$COMPLETE 已备份 → ${DIM}${DOCKER_CONFIG_BACKUP}${PLAIN}"
    fi
}

function ensure_jq() {
    command_exists jq && return 0

    if command_exists brew; then
        echo -e "\n${WORKING} 正在通过 Homebrew 安装 jq ..."
        if ! brew install jq; then
            output_error "jq 安装失败，请手动执行: ${CYAN}brew install jq${PLAIN}"
        fi
    elif command_exists python3; then
        # python3 可用，后续用 python 替代 jq
        return 0
    else
        output_error "需要 jq 来修改 JSON 配置文件。请安装:\n  ${CYAN}brew install jq${PLAIN}"
    fi
}

## 用 jq 修改 registry-mirrors
function _modify_with_jq() {
    local action=$1
    local value=$2
    local tmp="${DOCKER_CONFIG}.tmp"

    if [[ "${action}" == "set" ]]; then
        jq --argjson v "${value}" '.["registry-mirrors"] = $v' "${DOCKER_CONFIG}" >"${tmp}" 2>/dev/null
    else
        jq 'del(.["registry-mirrors"])' "${DOCKER_CONFIG}" >"${tmp}" 2>/dev/null
    fi

    if [[ $? -eq 0 ]] && [[ -s "${tmp}" ]]; then
        mv "${tmp}" "${DOCKER_CONFIG}"
        return 0
    else
        rm -f "${tmp}"
        return 1
    fi
}

## 用 python3 修改 registry-mirrors（jq 不可用时的回退）
function _modify_with_python() {
    local action=$1
    local value=$2

    python3 -c "
import json, sys
with open('${DOCKER_CONFIG}', 'r') as f:
    data = json.load(f)
if '${action}' == 'set':
    import json
    data['registry-mirrors'] = json.loads('${value}')
else:
    data.pop('registry-mirrors', None)
if not data:
    # 空对象时删除文件
    import os; os.remove('${DOCKER_CONFIG}')
else:
    with open('${DOCKER_CONFIG}', 'w') as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write('\n')
" 2>/dev/null
}

function modify_registry_mirrors() {
    local action=$1
    local value=$2

    if command_exists jq; then
        _modify_with_jq "${action}" "${value}"
    else
        _modify_with_python "${action}" "${value}"
    fi
}

## 将镜像地址格式化为 JSON 数组字符串
function format_mirrors_value() {
    local content=$1
    local result=""
    content="$(echo "${content}" | sed 's| ||g')"
    local items=(${content//,/ })
    for item in "${items[@]}"; do
        [[ -z "${item}" ]] && continue
        if [[ -z "${result}" ]]; then
            result='"https://'"${item}"'"'
        else
            result="${result},\"https://${item}\""
        fi
    done
    if [[ "${result}" ]]; then
        echo "[${result}]"
    else
        echo ""
    fi
}

## ======================== 重启 Docker ========================

function wait_for_docker() {
    local max_wait=${1:-60}
    local waited=0
    printf "  ${WORKING} 等待 Docker 就绪"
    while [[ ${waited} -lt ${max_wait} ]]; do
        if docker info &>/dev/null; then
            echo -e "\n  ${GREEN}➜${PLAIN}  Docker 已就绪"
            return 0
        fi
        printf "."
        sleep 2
        waited=$((waited + 2))
    done
    echo ""
    output_warn "Docker 启动超时，请手动检查"
    return 1
}

function restart_docker() {
    [[ "${SKIP_RESTART}" == "true" ]] && return

    local dtype
    dtype="$(detect_docker_type)"
    local daemon_running=false
    docker info &>/dev/null && daemon_running=true

    if [[ "${daemon_running}" == "false" ]]; then
        echo -e "\n${TIP} Docker 守护进程当前未运行，配置将在下次启动时生效"
        case "${dtype}" in
        docker-desktop) echo -e "  启动命令: ${CYAN}open -a Docker${PLAIN}" ;;
        orbstack)       echo -e "  启动命令: ${CYAN}open -a OrbStack${PLAIN}" ;;
        colima)         echo -e "  启动命令: ${CYAN}colima start${PLAIN}" ;;
        rancher)        echo -e "  启动命令: ${CYAN}open -a 'Rancher Desktop'${PLAIN}" ;;
        esac
        return
    fi

    echo ""
    case "${dtype}" in
    docker-desktop)
        echo -e "${WORKING} 正在重启 Docker Desktop ..."
        osascript -e 'quit app "Docker"' 2>/dev/null || true
        sleep 3
        open -a "Docker" 2>/dev/null || open "/Applications/Docker.app" 2>/dev/null
        wait_for_docker 60
        ;;
    orbstack)
        echo -e "${WORKING} OrbStack 通常会自动应用配置变更"
        echo -e "${WORKING} 如未生效，请手动重启: ${CYAN}orbctl stop && orbctl start${PLAIN}"
        ;;
    colima)
        echo -e "${WORKING} 正在重启 Colima ..."
        colima restart 2>/dev/null || true
        wait_for_docker 45
        ;;
    rancher)
        echo -e "${WORKING} 正在重启 Rancher Desktop ..."
        osascript -e 'quit app "Rancher Desktop"' 2>/dev/null || true
        sleep 3
        open -a "Rancher Desktop" 2>/dev/null || true
        wait_for_docker 60
        ;;
    *)
        output_tip "请手动重启 Docker 服务以使配置生效"
        ;;
    esac
}

## ======================== 命令行参数 ========================

function handle_options() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
        --source-registry)
            if [[ "$2" ]]; then
                SOURCE_REGISTRY="$(echo "$2" | sed -e 's,^http[s]\?://,,g' -e 's,/$,,')"
                shift
            else
                output_error "--source-registry 需要指定镜像地址"
            fi
            ;;
        --config)
            if [[ "$2" ]]; then
                DOCKER_CONFIG="$2"
                DOCKER_CONFIG_BACKUP="${DOCKER_CONFIG}.bak"
                shift
            else
                output_error "--config 需要指定配置文件路径"
            fi
            ;;
        --ignore-backup)
            IGNORE_BACKUP="true"
            ;;
        --skip-restart)
            SKIP_RESTART="true"
            ;;
        --pure-mode)
            PURE_MODE="true"
            ;;
        --help | -h)
            echo -e "\n用法: $(basename "$0") [选项]"
            echo ""
            echo "选项:"
            echo "  --source-registry <url>   直接指定镜像加速站地址（跳过交互选择）"
            echo "  --config <path>           指定 daemon.json 路径"
            echo "  --ignore-backup           不提示备份"
            echo "  --skip-restart            不重启 Docker"
            echo "  --pure-mode               精简输出"
            echo "  --help, -h                显示帮助"
            echo ""
            echo "示例:"
            echo "  $(basename "$0")                                          # 交互选择"
            echo "  $(basename "$0") --source-registry docker.1ms.run        # 指定镜像"
            echo "  $(basename "$0") --source-registry docker.1ms.run --skip-restart"
            echo ""
            exit 0
            ;;
        *)
            output_error "未知参数: $1\n使用 --help 查看帮助"
            ;;
        esac
        shift
    done
}

## ======================== 主函数 ========================

function main() {
    handle_options "$@"
    [[ -z "${DOCKER_CONFIG}" ]] && get_config_path

    # 平台检测
    if [[ "$(uname -s)" != "Darwin" ]]; then
        output_warn "此脚本专为 macOS 设计，Linux 请使用原版 docker.sh"
    fi

    clear

    # Banner
    echo -e "+---------------------------------------------------+"
    echo -e "|    ${PURPLE}Docker${PLAIN} ${GREEN}Registry${PLAIN} 镜像换源工具  ${CYAN}macOS${PLAIN}    |"
    echo -e "+---------------------------------------------------+"

    local sys_ver
    sys_ver="$(sw_vers -productVersion 2>/dev/null || echo "unknown")"
    echo -e "\n  系统: ${CYAN}macOS ${sys_ver} ($(uname -m))${PLAIN}"

    # 检测 Docker
    detect_docker

    local dtype
    dtype="$(detect_docker_type)"
    echo -e "  环境: ${BLUE}${dtype}${PLAIN}"
    echo -e "  配置: ${BLUE}${DOCKER_CONFIG}${PLAIN}"

    # 显示当前镜像配置
    if [[ -f "${DOCKER_CONFIG}" ]]; then
        local current
        if command_exists jq; then
            current="$(jq -r '.["registry-mirrors"][]?' "${DOCKER_CONFIG}" 2>/dev/null | head -1)"
        elif command_exists python3; then
            current="$(python3 -c "import json; d=json.load(open('${DOCKER_CONFIG}')); print(d.get('registry-mirrors',[''])[0])" 2>/dev/null)"
        fi
        if [[ -n "${current}" ]]; then
            echo -e "  当前: ${YELLOW}${current}${PLAIN}"
        else
            echo -e "  当前: ${YELLOW}未配置镜像加速${PLAIN}"
        fi
    else
        echo -e "  当前: ${YELLOW}未配置（配置文件不存在）${PLAIN}"
    fi

    # 选择镜像
    choose_mirrors

    # 如果用户选择了官方源（即"恢复默认"）
    if [[ "${SOURCE_REGISTRY}" == "registry.hub.docker.com" ]]; then
        if [[ ! -f "${DOCKER_CONFIG}" ]]; then
            echo -e "\n$COMPLETE 当前无配置文件，无需恢复"
            exit 0
        fi
        backup_config
        ensure_jq
        modify_registry_mirrors "del" ""
        # 文件只剩空对象时删除
        local stripped
        stripped="$(tr -d '[:space:]' <"${DOCKER_CONFIG}" 2>/dev/null)"
        if [[ "${stripped}" == "{}" ]]; then
            rm -f "${DOCKER_CONFIG}"
            echo -e "\n$COMPLETE 已恢复为 Docker Hub 官方源（配置文件已清除）"
        else
            echo -e "\n$COMPLETE 已移除 registry-mirrors（其他配置项已保留）"
        fi
    else
        # 设置新镜像
        backup_config
        ensure_jq
        local mirrors_value
        mirrors_value="$(format_mirrors_value "${SOURCE_REGISTRY}")"
        if [[ -f "${DOCKER_CONFIG}" ]] && [[ -s "${DOCKER_CONFIG}" ]]; then
            modify_registry_mirrors "set" "${mirrors_value}"
            if [[ $? -ne 0 ]]; then
                output_error "配置修改失败，请手动编辑 ${DOCKER_CONFIG}\n  在 JSON 中添加: ${DIM}\"registry-mirrors\": ${mirrors_value}${PLAIN}"
            fi
        else
            echo -e '{\n  "registry-mirrors": '"${mirrors_value}"'\n}' >"${DOCKER_CONFIG}"
        fi
        echo -e "\n$COMPLETE 已配置镜像加速: ${GREEN}https://${SOURCE_REGISTRY}${PLAIN}"
    fi

    # 显示配置结果
    if [[ -f "${DOCKER_CONFIG}" ]]; then
        echo -e "\n${BOLD}当前配置文件:${PLAIN}"
        echo -e "${DIM}---${PLAIN}"
        cat "${DOCKER_CONFIG}"
        echo -e "${DIM}---${PLAIN}"
    fi

    # 重启 Docker
    restart_docker

    # 验证结果
    if docker info &>/dev/null; then
        echo -e "\n${BLUE}\$${PLAIN} docker info --format '{{json .RegistryConfig.Mirrors}}'"
        local verify
        verify="$(docker info --format '{{json .RegistryConfig.Mirrors}}' 2>/dev/null || echo "无法获取")"
        echo -e "${DIM}>${PLAIN} ${verify}"
    fi

    if [[ "${PURE_MODE}" != "true" ]]; then
        echo -e "\n${GREEN}换源完成！${PLAIN}"
    fi
}

main "$@"
