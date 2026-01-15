#!/bin/bash

# 🛡️ KKS WAZUH SIEM - SSL Certificate Generator Script
# Генератор SSL сертификатов для Wazuh SIEM (OpenSSL метод - БЕЗ DOCKER!)
# Версия: 3.0 (FIXED - Direct OpenSSL generation)
# Дата: 2026-01-15

set -e

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Функция вывода информации
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Заголовок
echo ""
echo -e "${BLUE}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║     🛡️  KKS WAZUH SIEM - Certificate Generator  🛡️     ║${NC}"
echo -e "${BLUE}║          SSL Certificates for Wazuh v4.14.2             ║${NC}"
echo -e "${BLUE}║              (Direct OpenSSL - NO Docker!)              ║${NC}"
echo -e "${BLUE}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# Проверка OpenSSL
if ! command -v openssl &> /dev/null; then
    log_error "OpenSSL не установлен. Установите его и повторите попытку."
    exit 1
fi

log_success "OpenSSL найден: $(openssl version)"

# Проверка директории
CERTS_DIR="certs"
if [ ! -d "$CERTS_DIR" ]; then
    log_info "Создание директории $CERTS_DIR..."
    mkdir -p "$CERTS_DIR"
    log_success "Директория создана"
fi

# Очистить старые сертификаты
log_info "Очистка старых сертификатов (если есть)..."
rm -f "$CERTS_DIR"/*.pem "$CERTS_DIR"/*.crt "$CERTS_DIR"/*.csr 2>/dev/null || true
log_success "Очистка завершена"

# ============================================================================
# ГЕНЕРАЦИЯ СЕРТИФИКАТОВ ЧЕРЕЗ OPENSSL
# ============================================================================

log_info "Генерация Root CA сертификата..."

# 1. Создать Root CA private key
openssl genrsa -out "$CERTS_DIR/root-ca-key.pem" 2048 2>/dev/null
log_success "Root CA private key создан"

# 2. Создать Root CA certificate
openssl req -new -x509 -nodes \
    -key "$CERTS_DIR/root-ca-key.pem" \
    -out "$CERTS_DIR/root-ca.pem" \
    -days 3650 \
    -subj "/CN=wazuh-root-ca/OU=Wazuh/O=Wazuh/C=US" \
    2>/dev/null
log_success "Root CA certificate создан"

# ============================================================================
# Генерировать сертификаты для компонентов
# ============================================================================

generate_cert() {
    local name=$1
    local cn=$2
    local san=$3
    
    log_info "Генерация сертификата для $name..."
    
    # Создать private key
    openssl genrsa -out "$CERTS_DIR/${name}-key.pem" 2048 2>/dev/null
    
    # Создать config для SAN
    cat > "$CERTS_DIR/${name}.cnf" << 'EOFCNF'
[req]
default_bits = 2048
prompt = no
default_md = sha256
distinguished_name = req_distinguished_name
req_extensions = v3_req

[req_distinguished_name]
C=US
O=Wazuh
OU=Wazuh
CN=REPLACE_CN

[v3_req]
subjectAltName = REPLACE_SAN
EOFCNF
    
    # Заменить плейсхолдеры
    sed -i "s/REPLACE_CN/$cn/" "$CERTS_DIR/${name}.cnf"
    sed -i "s|REPLACE_SAN|$san|" "$CERTS_DIR/${name}.cnf"
    
    # Создать CSR (Certificate Signing Request)
    openssl req -new \
        -key "$CERTS_DIR/${name}-key.pem" \
        -out "$CERTS_DIR/${name}.csr" \
        -config "$CERTS_DIR/${name}.cnf" \
        2>/dev/null
    
    # Подписать сертификат Root CA
    openssl x509 -req \
        -in "$CERTS_DIR/${name}.csr" \
        -CA "$CERTS_DIR/root-ca.pem" \
        -CAkey "$CERTS_DIR/root-ca-key.pem" \
        -CAcreateserial \
        -out "$CERTS_DIR/${name}.pem" \
        -days 3650 \
        -extensions v3_req \
        -extfile "$CERTS_DIR/${name}.cnf" \
        2>/dev/null
    
    # Удалить временные файлы
    rm -f "$CERTS_DIR/${name}.csr" "$CERTS_DIR/${name}.cnf"
    
    log_success "Сертификат для $name создан"
}

# Генерировать сертификаты для всех компонентов
generate_cert "wazuh.indexer" "wazuh.indexer" "DNS:wazuh.indexer,DNS:localhost,IP:127.0.0.1"
generate_cert "wazuh.manager" "wazuh.manager" "DNS:wazuh.manager,DNS:localhost,IP:127.0.0.1"
generate_cert "wazuh.dashboard" "wazuh.dashboard" "DNS:wazuh.dashboard,DNS:localhost,IP:127.0.0.1"
generate_cert "nginx" "nginx" "DNS:nginx,DNS:localhost,IP:127.0.0.1"
generate_cert "localhost" "localhost" "DNS:localhost,IP:127.0.0.1"

# ============================================================================
# ПРОВЕРКА СЕРТИФИКАТОВ
# ============================================================================

log_info "Проверка сгенерированных сертификатов..."
echo ""

EXPECTED_FILES=(
    "root-ca.pem"
    "root-ca-key.pem"
    "wazuh.indexer.pem"
    "wazuh.indexer-key.pem"
    "wazuh.manager.pem"
    "wazuh.manager-key.pem"
    "wazuh.dashboard.pem"
    "wazuh.dashboard-key.pem"
    "nginx.pem"
    "nginx-key.pem"
    "localhost.pem"
    "localhost-key.pem"
)

MISSING_FILES=0
for file in "${EXPECTED_FILES[@]}"; do
    if [ -f "$CERTS_DIR/$file" ]; then
        log_success "Найден: $file"
    else
        log_warning "НЕ найден: $file"
        ((MISSING_FILES++))
    fi
done

echo ""

if [ $MISSING_FILES -eq 0 ]; then
    log_success "Все необходимые сертификаты присутствуют!"
    
    # Установка правильных прав доступа
    log_info "Установка прав доступа на сертификаты..."
    chmod 600 "$CERTS_DIR"/*.pem 2>/dev/null || true
    log_success "Права доступа установлены"
    
    # Удалить временные файлы
    rm -f "$CERTS_DIR"/*.srl "$CERTS_DIR"/*.cnf 2>/dev/null || true
    
    echo ""
    echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║          ✅ Генерация сертификатов завершена!           ║${NC}"
    echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    log_info "Директория сертификатов: $CERTS_DIR"
    log_info "Количество файлов: $(ls -1 $CERTS_DIR/*.pem 2>/dev/null | wc -l)"
    echo ""
    log_info "Сертификаты готовы для использования!"
    echo ""
    
    exit 0
else
    log_error "Не все сертификаты были сгенерированы ($MISSING_FILES отсутствуют)"
    exit 1
fi
