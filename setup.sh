#!/bin/bash

# 🛡️ KKS WAZUH SIEM - Setup Script
# Инсталляционный скрипт для Wazuh SIEM
# Версия: 2.0
# Дата: 2026-01-15

set -e

# Цвета для вывода
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color

# Функции логирования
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

log_section() {
    echo ""
    echo -e "${MAGENTA}=== $1 ===${NC}"
    echo ""
}

# Проверка наличия команды
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Заголовок
clear
echo ""
echo -e "${BLUE}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║          🛡️  KKS WAZUH SIEM - Setup Script  🛡️          ║${NC}"
echo -e "${BLUE}║       Wazuh Security Monitoring Platform v4.14.2           ║${NC}"
echo -e "${BLUE}║          (ИСПРАВЛЕННАЯ ВЕРСИЯ - ПРАВИЛЬНЫЕ ОБРАЗЫ)       ║${NC}"
echo -e "${BLUE}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# ============================================================================
# ПРОВЕРКА ЗАВИСИМОСТЕЙ
# ============================================================================

log_section "Проверка зависимостей"

DEPS_OK=true

# Docker
if command_exists docker; then
    DOCKER_VERSION=$(docker --version)
    log_success "Установлено: $DOCKER_VERSION"
else
    log_error "Docker не установлен!"
    DEPS_OK=false
fi

# Docker Compose
if command_exists docker-compose; then
    DC_VERSION=$(docker-compose --version)
    log_success "Установлено: $DC_VERSION"
else
    log_error "Docker Compose не установлен!"
    DEPS_OK=false
fi

# OpenSSL
if command_exists openssl; then
    OPENSSL_VERSION=$(openssl version)
    log_success "Установлено: $OPENSSL_VERSION"
else
    log_error "OpenSSL не установлен!"
    DEPS_OK=false
fi

# Python3
if command_exists python3; then
    PYTHON_VERSION=$(python3 --version)
    log_success "Установлено: $PYTHON_VERSION"
else
    log_warning "Python3 не установлен (опционально)"
fi

if [ "$DEPS_OK" = false ]; then
    log_error "Некоторые зависимости отсутствуют. Установите их и повторите попытку."
    exit 1
fi

# ============================================================================
# ПРОВЕРКА СВОБОДНОГО МЕСТА
# ============================================================================

log_section "Проверка свободного места на диске"

DISK_SPACE=$(df -BG . | awk 'NR==2 {print $4}' | sed 's/G//')
if [ "$DISK_SPACE" -ge 5 ]; then
    log_success "Достаточно свободного места (${DISK_SPACE}GB доступно)"
else
    log_error "Недостаточно свободного места (требуется 5GB, доступно ${DISK_SPACE}GB)"
    exit 1
fi

# ============================================================================
# ПРОВЕРКА ПОРТОВ
# ============================================================================

log_section "Проверка доступности портов"

check_port() {
    if ! netstat -tulpn 2>/dev/null | grep -q ":$1 "; then
        log_success "Порт $1 свободен"
        return 0
    else
        log_error "Порт $1 занят!"
        return 1
    fi
}

PORTS_OK=true
for port in 80 443 9200 5601 1514 1515 55000; do
    if ! check_port $port; then
        PORTS_OK=false
    fi
done

if [ "$PORTS_OK" = false ]; then
    log_error "Некоторые порты заняты. Освободите их и повторите попытку."
    exit 1
fi

# ============================================================================
# ПРОВЕРКА DOCKER DAEMON
# ============================================================================

log_section "Проверка Docker daemon"

if docker ps >/dev/null 2>&1; then
    log_success "Docker daemon запущен"
else
    log_error "Docker daemon не запущен!"
    exit 1
fi

# ============================================================================
# ГЕНЕРАЦИЯ .env ФАЙЛА
# ============================================================================

log_section "Генерация файла .env"

if [ -f ".env" ]; then
    log_warning ".env файл уже существует"
    read -p "Перезаписать существующий файл? (y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_warning ".env файл сохранен"
    else
        # Генерируем пароли
        ADMIN_PASS=$(openssl rand -base64 12)
        INDEXER_PASS=$(openssl rand -base64 12)
        MANAGER_PASS=$(openssl rand -base64 12)
        
        cat > .env << EOF
# Wazuh Configuration
WAZUH_VERSION=4.14.2
CERTS_GENERATOR_VERSION=0.0.3
NGINX_USER=admin

# Indexer Configuration
INDEXER_JAVA_OPTS=-Xms512m -Xmx512m
INDEXER_PASSWORD=$INDEXER_PASS

# Manager Configuration
MANAGER_MEMORY=512m
MANAGER_PASSWORD=$MANAGER_PASS

# Dashboard Configuration
DASHBOARD_MEMORY=512m
WAZUH_ADMIN_PASSWORD=$ADMIN_PASS

# Nginx Configuration
NGINX_CONF_DIR=./nginx_conf
NGINX_VHOST=nginx.conf
NGINX_SSL_DIR=certs

# Logging
LOG_LEVEL=info

# Backup (optional)
BACKUP_ENABLED=false

# SMTP (optional for notifications)
SMTP_SERVER=
SMTP_PORT=587
SMTP_USER=
SMTP_PASSWORD=
EOF
        
        log_success ".env файл создан"
        log_warning "СОХРАНИТЕ ЭТИ ПАРОЛИ В БЕЗОПАСНОМ МЕСТЕ:"
        echo "  Admin пароль: $ADMIN_PASS"
        echo "  Indexer пароль: $INDEXER_PASS"
        echo "  Manager пароль: $MANAGER_PASS"
        
        chmod 600 .env
        log_success "Права доступа установлены (600)"
    fi
else
    # Генерируем пароли
    ADMIN_PASS=$(openssl rand -base64 12)
    INDEXER_PASS=$(openssl rand -base64 12)
    MANAGER_PASS=$(openssl rand -base64 12)
    
    cat > .env << EOF
# Wazuh Configuration
WAZUH_VERSION=4.14.2
CERTS_GENERATOR_VERSION=0.0.3
NGINX_USER=admin

# Indexer Configuration
INDEXER_JAVA_OPTS=-Xms512m -Xmx512m
INDEXER_PASSWORD=$INDEXER_PASS

# Manager Configuration
MANAGER_MEMORY=512m
MANAGER_PASSWORD=$MANAGER_PASS

# Dashboard Configuration
DASHBOARD_MEMORY=512m
WAZUH_ADMIN_PASSWORD=$ADMIN_PASS

# Nginx Configuration
NGINX_CONF_DIR=./nginx_conf
NGINX_VHOST=nginx.conf
NGINX_SSL_DIR=certs

# Logging
LOG_LEVEL=info

# Backup (optional)
BACKUP_ENABLED=false

# SMTP (optional for notifications)
SMTP_SERVER=
SMTP_PORT=587
SMTP_USER=
SMTP_PASSWORD=
EOF
    
    log_success ".env файл создан"
    log_warning "СОХРАНИТЕ ЭТИ ПАРОЛИ В БЕЗОПАСНОМ МЕСТЕ:"
    echo "  Admin пароль: $ADMIN_PASS"
    echo "  Indexer пароль: $INDEXER_PASS"
    echo "  Manager пароль: $MANAGER_PASS"
    
    chmod 600 .env
    log_success "Права доступа установлены (600)"
fi

# ============================================================================
# ИНИЦИАЛИЗАЦИЯ ДИРЕКТОРИЙ
# ============================================================================

log_section "Инициализация директорий"

DIRS=("certs" "wazuh-data" "nginx_conf" "logstash")
for dir in "${DIRS[@]}"; do
    if [ ! -d "$dir" ]; then
        mkdir -p "$dir"
        log_success "Создана директория: $dir"
    else
        log_warning "Директория уже существует: $dir"
    fi
done

# ============================================================================
# ЗАГРУЗКА DOCKER ОБРАЗОВ
# ============================================================================

log_section "Загрузка Docker образов"

read -p "Загрузить Docker образы? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    log_warning "Загрузка образов пропущена"
else
    log_section "Загрузка Docker образов"
    
    IMAGES=(
        "wazuh/wazuh-indexer:4.14.2"
        "wazuh/wazuh-manager:4.14.2"
        "wazuh/wazuh-dashboard:4.14.2"
        "wazuh/wazuh-agent:4.14.2"
        "wazuh/wazuh-certs-generator:0.0.3"
        "nginx:latest"
    )
    
    for image in "${IMAGES[@]}"; do
        log_info "Загрузка: $image"
        if docker pull "$image"; then
            log_success "Успешно: $image"
        else
            log_error "Ошибка загрузки: $image"
            exit 1
        fi
    done
    
    log_success "Загрузка образов завершена"
fi

# ============================================================================
# ГЕНЕРАЦИЯ SSL СЕРТИФИКАТОВ
# ============================================================================

log_section "Генерация SSL сертификатов"

read -p "Сгенерировать SSL сертификаты? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    log_warning "Генерация сертификатов пропущена"
    
    if [ ! -f "certs/root-ca.pem" ]; then
        log_error "ВНИМАНИЕ: Сертификаты не найдены и не были сгенерированы!"
        log_info "Запустите: ./generate-certs.sh"
        exit 1
    fi
else
    if [ ! -x "generate-certs.sh" ]; then
        log_warning "generate-certs.sh не исполняемый, попытка сделать его исполняемым..."
        chmod +x generate-certs.sh
    fi
    
    if [ -f "generate-certs.sh" ]; then
        log_info "Запуск ./generate-certs.sh..."
        if ./generate-certs.sh; then
            log_success "Генерация сертификатов завершена"
        else
            log_error "Ошибка при генерации сертификатов"
            exit 1
        fi
    else
        log_error "generate-certs.sh не найден!"
        exit 1
    fi
fi

# ============================================================================
# ФИНАЛЬНАЯ ПРОВЕРКА
# ============================================================================

log_section "Финальная проверка"

# Проверка Docker образов
log_info "Проверка загруженных Docker образов..."
if docker images | grep -q "wazuh/wazuh-indexer.*4.14.2"; then
    log_success "Образы Wazuh найдены"
else
    log_warning "Образы Wazuh не найдены"
fi

# Проверка сертификатов
log_info "Проверка SSL сертификатов..."
if [ -f "certs/root-ca.pem" ]; then
    log_success "SSL сертификаты найдены"
else
    log_error "SSL сертификаты не найдены!"
    exit 1
fi

# ============================================================================
# ФИНАЛЬНОЕ СООБЩЕНИЕ
# ============================================================================

echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║     ✅ Setup завершен успешно!                           ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""
log_info "Следующие шаги:"
echo ""
echo "  1. Запустить контейнеры:"
echo "     docker-compose up -d"
echo ""
echo "  2. Проверить статус:"
echo "     docker-compose ps"
echo ""
echo "  3. Смотреть логи:"
echo "     docker-compose logs -f"
echo ""
echo "  4. Открыть Dashboard:"
echo "     https://localhost"
echo ""
echo "     Логин: admin"
echo "     Пароль: проверьте .env (WAZUH_ADMIN_PASSWORD)"
echo ""
echo -e "${YELLOW}⚠️  СОХРАНИТЕ ПАРОЛИ ИЗ .env В БЕЗОПАСНОМ МЕСТЕ!${NC}"
echo ""
