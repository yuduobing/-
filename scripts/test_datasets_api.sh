#!/usr/bin/env bash
# 数据集与文档管理 API 本地测试脚本
# 用法: BASE_URL=http://172.16.10.71:8080 EMAIL=six@qq.com PASSWORD=123456 ./scripts/test_datasets_api.sh

set -euo pipefail

BASE_URL="${BASE_URL:-http://172.16.10.71:8080}"
EMAIL="${EMAIL:-six@qq.com}"
PASSWORD="${PASSWORD:-}"
API_KEY="${API_KEY:-}"
PAGE="${PAGE:-1}"
LIMIT="${LIMIT:-20}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
log_fail() { echo -e "${RED}[FAIL]${NC} $*"; }
log_info() { echo -e "${YELLOW}[INFO]${NC} $*"; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || { log_fail "缺少命令: $1"; exit 1; }
}

require_cmd curl
require_cmd python3

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

pretty_json() {
  python3 -m json.tool 2>/dev/null || cat
}

http_request() {
  local method="$1" url="$2" auth_header="${3:-}" body="${4:-}"
  local out="$TMP_DIR/resp.json"
  local code
  if [[ -n "$body" ]]; then
    if [[ -n "$auth_header" ]]; then
      code=$(curl -sS -o "$out" -w "%{http_code}" -X "$method" "$url" \
        -H "Content-Type: application/json" \
        -H "Authorization: $auth_header" \
        -d "$body")
    else
      code=$(curl -sS -o "$out" -w "%{http_code}" -X "$method" "$url" \
        -H "Content-Type: application/json" \
        -d "$body")
    fi
  else
    if [[ -n "$auth_header" ]]; then
      code=$(curl -sS -o "$out" -w "%{http_code}" -X "$method" "$url" \
        -H "Authorization: $auth_header")
    else
      code=$(curl -sS -o "$out" -w "%{http_code}" -X "$method" "$url")
    fi
  fi
  echo "$code" > "$TMP_DIR/last_code"
  cat "$out"
}

check_connectivity() {
  log_info "检查服务连通性: $BASE_URL"
  if ! curl -sS --connect-timeout 5 -o /dev/null "$BASE_URL"; then
    log_fail "无法连接 $BASE_URL（请确认在内网环境运行）"
    exit 1
  fi
  log_ok "服务可达"
}

login_console() {
  log_info "尝试控制台登录: $EMAIL"
  local body
  body=$(python3 - <<PY
import json
print(json.dumps({"email": "$EMAIL", "password": "$PASSWORD", "remember_me": True}))
PY
)
  local endpoints=(
    "/console/api/login"
    "/api/login"
  )
  for ep in "${endpoints[@]}"; do
    local resp code
    resp=$(http_request POST "${BASE_URL}${ep}" "" "$body")
    code=$(cat "$TMP_DIR/last_code")
    log_info "POST ${ep} -> HTTP ${code}"
    if [[ "$code" == "200" || "$code" == "201" ]]; then
      echo "$resp" | pretty_json
      ACCESS_TOKEN=$(echo "$resp" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('data',{}).get('access_token') or d.get('access_token') or '')" 2>/dev/null || true)
      if [[ -n "${ACCESS_TOKEN:-}" ]]; then
        log_ok "登录成功，已获取 access_token"
        return 0
      fi
    fi
  done
  log_fail "控制台登录失败，请检查账号密码或服务路径"
  return 1
}

test_datasets_with_api_key() {
  log_info "使用 API Key 测试 GET /v1/datasets"
  local resp code
  resp=$(http_request GET "${BASE_URL}/v1/datasets?page=${PAGE}&limit=${LIMIT}" "Bearer ${API_KEY}")
  code=$(cat "$TMP_DIR/last_code")
  echo "$resp" | pretty_json
  if [[ "$code" == "200" ]]; then
    log_ok "知识库列表查询成功 (HTTP $code)"
    return 0
  fi
  log_fail "知识库列表查询失败 (HTTP $code)"
  return 1
}

test_datasets_legacy_path() {
  log_info "尝试 GET /datasets（无 /v1 前缀）"
  local resp code
  resp=$(http_request GET "${BASE_URL}/datasets?page=${PAGE}&limit=${LIMIT}" "Bearer ${API_KEY}")
  code=$(cat "$TMP_DIR/last_code")
  echo "$resp" | pretty_json
  [[ "$code" == "200" ]] && log_ok "legacy /datasets 可用" || log_fail "legacy /datasets 不可用 (HTTP $code)"
}

create_test_dataset() {
  log_info "测试 POST /v1/datasets 创建空知识库"
  local body resp code
  body='{"name":"api_test_'$(date +%s)'","permission":"only_me"}'
  resp=$(http_request POST "${BASE_URL}/v1/datasets" "Bearer ${API_KEY}" "$body")
  code=$(cat "$TMP_DIR/last_code")
  echo "$resp" | pretty_json
  if [[ "$code" == "200" || "$code" == "201" ]]; then
    log_ok "创建知识库成功 (HTTP $code)"
    DATASET_ID=$(echo "$resp" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('id') or d.get('data',{}).get('id') or '')" 2>/dev/null || true)
    if [[ -n "${DATASET_ID:-}" ]]; then
      log_info "新建知识库 ID: $DATASET_ID"
    fi
    return 0
  fi
  log_fail "创建知识库失败 (HTTP $code)"
  return 1
}

main() {
  echo "========================================"
  echo " 数据集与文档管理 API 测试"
  echo " BASE_URL: $BASE_URL"
  echo "========================================"

  check_connectivity

  if [[ -z "$PASSWORD" && -z "$API_KEY" ]]; then
    log_fail "请设置 PASSWORD 或 API_KEY 环境变量"
    echo "示例: PASSWORD=123456 ./scripts/test_datasets_api.sh"
    exit 1
  fi

  if [[ -n "$PASSWORD" ]]; then
    login_console || true
  fi

  if [[ -z "$API_KEY" ]]; then
    log_info "未提供 API_KEY。知识库 Service API 通常需要在控制台「知识库 -> API 访问」单独创建 Key。"
    log_info "获取 Key 后执行: API_KEY=your_key ./scripts/test_datasets_api.sh"
    exit 0
  fi

  test_datasets_with_api_key
  test_datasets_legacy_path
  create_test_dataset || true

  echo
  log_ok "测试流程结束"
}

main "$@"
