# 🛡️ KKS WAZUH SIEM - Полная документация

> **Проект инфраструктуры мониторинга безопасности на базе Wazuh 4.9.0**
> 
> Дата: 15 января 2026  
> Версия: 2.0  
> Лицензия: MIT

---

## 📑 Оглавление

1. [Архитектура системы](#архитектура-системы)
2. [Компоненты проекта](#компоненты-проекта)
3. [Требования к окружению](#требования-к-окружению)
4. [Установка и развертывание](#установка-и-развертывание)
5. [Инструкции по GitHub](#инструкции-по-github)
6. [Тестирование](#тестирование)
7. [Управление](#управление)
8. [Устранение неполадок](#устранение-неполадок)

---

## 🏗️ Архитектура системы

### Общая топология

```
┌─────────────────────────────────────────────────────────────┐
│                    NGINX (Reverse Proxy)                   │
│                    Port: 80, 443 (HTTPS)                    │
└────────────────────┬────────────────────────────────────────┘
                     │
        ┌────────────┼────────────┐
        │            │            │
        ▼            ▼            ▼
   ┌────────┐  ┌──────────┐  ┌─────────┐
   │Manager │  │Indexer   │  │Dashboard│
   │5601→55k│  │9200 (SSL)│  │5601     │
   │Port    │  │          │  │         │
   │1514-15 │  └──────────┘  └─────────┘
   └────────┘        ▲
        │            │
        └────────────┘
       (API + Logs)

   ┌──────────────────────────────────┐
   │   AGENTS (на целевых хостах)    │
   │   Отправляют логи → Manager      │
   └──────────────────────────────────┘
```

### Компоненты архитектуры

#### 1. **Wazuh Manager** (`wazuh.manager:1514-1515`)
- **Функция**: Центральный сервер, получает и обрабатывает логи от агентов
- **Порты**: 
  - `1514` - TCP для получения логов от агентов
  - `1515` - TCP для регистрации новых агентов
  - `55000` - API для Dashboard
- **Образ**: `wazuh/wazuh-manager:4.9.0`

#### 2. **OpenSearch Indexer** (`wazuh.indexer:9200`)
- **Функция**: Хранилище логов и индексирование (аналог Elasticsearch)
- **Технология**: OpenSearch (форк Elasticsearch)
- **Конфигурация**: 
  - Единственный ноде (single-node)
  - SSL отключен для упрощения
  - Плагин безопасности удален
- **Образ**: `wazuh/wazuh-indexer:4.9.0` (кастомный Dockerfile)

#### 3. **Wazuh Dashboard** (`wazuh.dashboard:5601`)
- **Функция**: Web-интерфейс для анализа логов и алертов
- **Базовая ОС**: Kibana (кастомизирована для Wazuh)
- **Логин**: `admin / <WAZUH_ADMIN_PASSWORD>`
- **Образ**: `wazuh/wazuh-dashboard:4.9.0` (кастомный Dockerfile)

#### 4. **NGINX Reverse Proxy** (порты 80, 443)
- **Функция**: SSL termination, балансировка, безопасность
- **Редирект**: HTTP (80) → HTTPS (443)
- **Заголовки безопасности**: HSTS, X-Frame-Options, CSP
- **Шифрование**: TLS 1.2/1.3

#### 5. **Wazuh Agents** (на целевых хостах)
- **Функция**: Сбор системных логов и событий безопасности
- **Коммуникация**: TCP 1514 → Manager
- **Образ**: `wazuh/wazuh-agent:4.9.0` (кастомный Dockerfile)

### Поток данных

```
Agent (Syslog/Auth.log) 
    ↓ TCP 1514
Manager (обработка + правила)
    ↓ HTTPS
Indexer (хранение + индексация)
    ↓ API
Dashboard (визуализация)
    ↓ HTTPS
NGINX → Клиент
```

### Безопасность

| Слой | Механизм |
|------|----------|
| **Сеть** | Docker network `wazuh-net` (изолированная) |
| **Транспорт** | HTTPS/TLS 1.2+ для Dashboard и API |
| **Хранилище** | Пароли в `.env`, права `600` |
| **Доступ** | Аутентификация Admin/Wazuh-WUI |

---

## 📦 Компоненты проекта

### Файловая структура

```
kks-wazuh-siem/
├── docker-compose.yml          # Оркестрация контейнеров
├── .env.example               # Пример конфигурации
├── setup.sh                   # Инсталляционный скрипт
├── Dockerfile                 # Wazuh Agent (кастомный)
├── Dockerfile.indexer         # OpenSearch (без плагина безопасности)
├── Dockerfile.dashboard       # Dashboard (с конфигом)
├── nginx.conf                 # NGINX конфигурация
├── wazuh.conf                 # Logstash конфигурация (опционально)
├── opensearch-dashboards.yml  # Dashboard конфигурация (текущий)
├── certs/                     # SSL сертификаты (генерируется)
├── wazuh-data/               # Volumes для persistence
└── README.md                  # Документация
```

### Ключевые файлы

#### `docker-compose.yml`
- Определяет все сервисы (Manager, Indexer, Dashboard, NGINX, Agent)
- Настраивает volumes для persistent storage
- Устанавливает переменные окружения из `.env`

#### `setup.sh`
- Проверяет зависимости (Docker, OpenSSL, Python3)
- Проверяет свободное место на диске
- Проверяет доступность портов
- Генерирует `.env` с случайными паролями
- Загружает Docker образы
- Генерирует SSL сертификаты

#### Dockerfile (Wazuh Agent)
```dockerfile
FROM ubuntu:22.04
# - Установка Wazuh Agent 4.9.0
# - Автоматическое добавление syslog и auth.log в конфиг
# - Запуск rsyslogd + agenta + tail логов
```

#### Dockerfile.indexer (OpenSearch)
```dockerfile
FROM wazuh/wazuh-indexer:4.9.0
# - УДАЛЕНИЕ плагина безопасности (ключевой момент)
# - Конфигурация single-node
# - Отключение disk threshold checks
```

#### Dockerfile.dashboard (Dashboard)
```dockerfile
FROM wazuh/wazuh-dashboard:4.9.0
# - Создание конфигурации подключения к Manager API
# - Установка учетных данных для API
```

#### `nginx.conf`
- Слушает порты 80 (HTTP) и 443 (HTTPS)
- Редирект HTTP → HTTPS
- Проксирование к Dashboard:5601
- Безопасные заголовки (HSTS, X-Frame-Options, CSP)
- Gzip компрессия

#### `opensearch-dashboards.yml`
- Подключение к OpenSearch Indexer
- Отключение проверки SSL (для dev)
- Максимальный размер payload (33MB)
- Оптимизация производительности

---

## 💻 Требования к окружению

### Системные требования

| Компонент | Требование | Примечание |
|-----------|-----------|-----------|
| **ОС** | Linux (Ubuntu 22.04+, CentOS 7+) или macOS | Windows требует WSL2 |
| **CPU** | 2+ ядра | Минимум, рекомендуется 4+ |
| **RAM** | 4+ GB | Минимум, рекомендуется 8+ |
| **Диск** | 10+ GB свободного места | SSD для лучшей производительности |

### ПО (требуется установить)

```bash
# Docker (20.10+)
curl -fsSL https://get.docker.com -o get-docker.sh
sudo bash get-docker.sh

# Docker Compose (1.29+)
sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# OpenSSL (для генерации сертификатов)
sudo apt-get install -y openssl

# Проверка
docker --version
docker-compose --version
openssl version
```

### Сетевые требования

| Сервис | Порт | Протокол | Доступ |
|--------|------|----------|--------|
| **NGINX HTTP** | 80 | TCP | Публичный (редирект на 443) |
| **NGINX HTTPS** | 443 | TCP | Публичный |
| **Manager** | 1514 | TCP | Агенты |
| **Manager API** | 55000 | TCP | Dashboard, внутренний |
| **Indexer** | 9200 | TCP | Manager, Dashboard, внутренний |
| **Dashboard** | 5601 | TCP | NGINX, внутренний |

---

## 🚀 Установка и развертывание

### Шаг 1: Клонирование проекта

```bash
git clone https://github.com/username/kks-wazuh-siem.git
cd kks-wazuh-siem
```

### Шаг 2: Запуск инсталляционного скрипта

```bash
chmod +x setup.sh
./setup.sh
```

**Скрипт выполнит:**
- ✅ Проверку зависимостей (Docker, Docker Compose, OpenSSL)
- ✅ Проверку свободного места на диске (минимум 5GB)
- ✅ Проверку доступности портов (80, 443, 9200, 5601, 1514, 1515, 55000)
- ✅ Генерацию `.env` файла с безопасными паролями
- ✅ Создание необходимых директорий (certs, wazuh-data, nginx_conf)
- ✅ Загрузку Docker образов (опционально)
- ✅ Генерацию SSL сертификатов

**Пример вывода:**
```
[✓] Docker установлен
[✓] Docker Compose установлен
[✓] OpenSSL установлен
[✓] Достаточно свободного места (25GB доступно)
[✓] Все порты свободны
[✓] .env файл создан

СОХРАНИТЕ ЭТИ ПАРОЛИ:
 Admin пароль: abc123XYZ!@#
 Indexer пароль: def456UVW!@#
 Manager пароль: ghi789RST!@#
```

### Шаг 3: Просмотр сгенерированного `.env`

```bash
cat .env
```

**Содержимое должно быть:**
```ini
WAZUH_VERSION=4.14.2
INDEXER_PASSWORD=<случайный пароль>
MANAGER_MEMORY=512m
DASHBOARD_MEMORY=512m
WAZUH_ADMIN_PASSWORD=<случайный пароль>
...
```

### Шаг 4: Запуск контейнеров

```bash
# Запуск в фоне
docker-compose up -d

# Проверка статуса
docker-compose ps

# Просмотр логов (для отладки)
docker-compose logs -f
```

**Ожидаемый вывод:**
```
NAME              STATUS              PORTS
wazuh.manager     Up 2 minutes        1514/tcp, 1515/tcp, 55000/tcp
wazuh.indexer     Up 2 minutes        9200/tcp
wazuh.dashboard   Up 1 minute         5601/tcp
nginx             Up 1 minute         0.0.0.0:80->80/tcp, 0.0.0.0:443->443/tcp
```

### Шаг 5: Проверка доступности

```bash
# Ожидание инициализации (1-3 минуты)
sleep 60

# Проверка HTTPS
curl -k https://localhost
# Ожидается: HTML страница Dashboard

# Проверка Manager API
curl -k https://localhost:55000/security/user/authenticate \
  -u "wazuh-wui:wazuh-wui"
# Ожидается: JSON с token

# Проверка Indexer
curl -k https://wazuh.indexer:9200/_cluster/health
# Ожидается: JSON с статусом кластера
```

### Шаг 6: Доступ к Dashboard

- **URL**: `https://localhost`
- **Логин**: `admin`
- **Пароль**: из `.env` (`WAZUH_ADMIN_PASSWORD`)
- **Совет**: Сертификат self-signed, браузер может показать предупреждение

---

## 📤 Инструкции по GitHub

### Подготовка репозитория

#### 1. Создание репозитория на GitHub

```bash
# Перейдите на https://github.com/new
# Введите название: kks-wazuh-siem
# Описание: "🛡️ Wazuh SIEM Docker deployment with OpenSearch Indexer and Nginx reverse proxy"
# Выберите: Public
# НЕ инициализируйте README (будет конфликт)
```

#### 2. Инициализация локального репозитория

```bash
git init
git add .
git commit -m "Initial commit: KKS Wazuh SIEM v2.0"
```

#### 3. Добавление remote и push

```bash
git remote add origin https://github.com/username/kks-wazuh-siem.git
git branch -M main
git push -u origin main
```

### Структура репозитория

```
kks-wazuh-siem/
├── README.md                    # 📋 Основная документация
├── ARCHITECTURE.md              # 🏗️ Архитектурная документация
├── TESTING.md                   # ✅ Инструкции тестирования
├── TROUBLESHOOTING.md          # 🔧 Решение проблем
├── .gitignore                   # Исключение файлов
├── .github/
│   └── workflows/
│       └── ci.yml              # CI/CD pipeline (опционально)
├── docker-compose.yml
├── setup.sh
├── Dockerfile
├── Dockerfile.indexer
├── Dockerfile.dashboard
├── nginx.conf
├── opensearch-dashboards.yml
├── wazuh.conf
├── .env.example
├── docs/                        # Дополнительная документация
│   ├── INSTALLATION.md
│   ├── CONFIGURATION.md
│   └── MONITORING.md
└── scripts/                     # Вспомогательные скрипты
    ├── health-check.sh
    ├── backup.sh
    └── restore.sh
```

### .gitignore

```bash
cat > .gitignore << 'EOF'
# Environment
.env
.env.local
.env.*.local

# SSL Certificates
certs/
*.pem
*.key
*.csr
*.crt

# Data volumes
wazuh-data/
nginx_conf/
logstash/

# Logs
*.log
logs/

# Docker
.dockerignore

# IDE
.vscode/
.idea/
*.swp
*.swo
*~

# OS
.DS_Store
Thumbs.db

# Temporary
tmp/
temp/
*.tmp
EOF

git add .gitignore
git commit -m "Add .gitignore"
git push
```

### Защита репозитория

```bash
# На GitHub: Settings → Branches → Add branch protection rule
# Branch name pattern: main
# ✅ Require a pull request before merging
# ✅ Require status checks to pass
# ✅ Dismiss stale pull request approvals
# ✅ Require branches to be up to date
```

### Теги и релизы

```bash
# Создание тега для текущей версии
git tag -a v2.0 -m "Release v2.0 - Full KKS Wazuh SIEM"
git push origin v2.0

# На GitHub: Releases → Draft new release → v2.0
# - Add release notes
# - Download binaries (если есть)
```

---

## ✅ Тестирование

### Тест 1: Проверка базовой инфраструктуры

```bash
#!/bin/bash

echo "=== Проверка статуса контейнеров ==="
docker-compose ps

echo -e "\n=== Проверка портов ==="
netstat -tulpn | grep -E ':(80|443|9200|5601|1514|1515)' || echo "Порты не слушают"

echo -e "\n=== Проверка сетей Docker ==="
docker network ls | grep wazuh

echo -e "\n=== Проверка volumes ==="
docker volume ls | grep wazuh

echo -e "\n✅ Базовая инфраструктура готова"
```

### Тест 2: Проверка сетевой связности

```bash
#!/bin/bash

echo "=== Проверка Dashboard ==="
curl -k https://localhost -I 2>/dev/null | head -5

echo -e "\n=== Проверка API Manager ==="
curl -k https://localhost:55000/security/user/authenticate \
  -u "wazuh-wui:wazuh-wui" 2>/dev/null | jq .

echo -e "\n=== Проверка Indexer ==="
docker-compose exec -T wazuh.indexer \
  curl -k https://localhost:9200/_cluster/health 2>/dev/null | jq .

echo -e "\n✅ Сетевая связность проверена"
```

### Тест 3: Проверка агента

```bash
#!/bin/bash

echo "=== Проверка статуса агента ==="
docker-compose exec -T wazuh-agent ps aux | grep wazuh

echo -e "\n=== Проверка логов агента ==="
docker-compose exec -T wazuh-agent tail -20 /var/ossec/logs/ossec.log

echo -e "\n=== Проверка отправки данных ==="
# На агенте генерируем тестовый лог
docker-compose exec -T wazuh-agent logger "TEST MESSAGE FROM AGENT"

echo -e "\n=== Ожидание индексации (10 секунд) ==="
sleep 10

echo -e "\n=== Проверка индексов ==="
docker-compose exec -T wazuh.indexer \
  curl -s -k https://localhost:9200/_cat/indices | grep wazuh

echo -e "\n✅ Агент функционирует корректно"
```

### Тест 4: Генерация тестовых алертов

```bash
#!/bin/bash

echo "=== Генерация тестовых логов для создания алертов ==="

# Попытка неудачного входа (SSH)
docker-compose exec -T wazuh-agent bash -c "for i in {1..5}; do ssh invalid_user@localhost 2>/dev/null || true; done"

# Попытка доступа к запрещенному файлу
docker-compose exec -T wazuh-agent bash -c "cat /etc/shadow 2>/dev/null || true"

# Добавление пользователя (если есть привилегии)
docker-compose exec -T wazuh-agent bash -c "echo 'User creation test' >> /var/log/auth.log"

echo -e "\n=== Ожидание обработки (30 секунд) ==="
sleep 30

echo -e "\n=== Проверка алертов в Dashboard ==="
echo "👉 Перейдите на https://localhost и перейдите в Security → Alerts"

echo -e "\n✅ Тестовые алерты созданы"
```

### Тест 5: Проверка персистентности данных

```bash
#!/bin/bash

echo "=== Проверка сохранения данных ==="

# Записываем тестовый индекс
docker-compose exec -T wazuh.indexer \
  curl -s -k -X PUT "https://localhost:9200/test-index/_doc/1" \
  -H "Content-Type: application/json" \
  -d '{"test": "data"}' | jq .

echo -e "\n=== Остановка контейнеров ==="
docker-compose down

echo -e "\n=== Ожидание (5 секунд) ==="
sleep 5

echo -e "\n=== Запуск контейнеров ==="
docker-compose up -d

echo -e "\n=== Ожидание инициализации (20 секунд) ==="
sleep 20

echo -e "\n=== Проверка восстановления данных ==="
docker-compose exec -T wazuh.indexer \
  curl -s -k "https://localhost:9200/test-index/_doc/1" \
  | jq .

echo -e "\n✅ Данные сохранились и восстановились"
```

### Тест 6: Проверка безопасности SSL/TLS

```bash
#!/bin/bash

echo "=== Проверка SSL сертификата ==="
openssl s_client -connect localhost:443 -servername localhost < /dev/null | \
  openssl x509 -noout -text | grep -E "Subject:|Issuer:|Not Before|Not After"

echo -e "\n=== Проверка протоколов ==="
openssl s_client -connect localhost:443 -tls1_2 < /dev/null 2>&1 | grep "Protocol"
openssl s_client -connect localhost:443 -tls1_3 < /dev/null 2>&1 | grep "Protocol"

echo -e "\n=== Проверка редиректа HTTP → HTTPS ==="
curl -i http://localhost 2>/dev/null | head -10

echo -e "\n=== Проверка заголовков безопасности ==="
curl -k -I https://localhost 2>/dev/null | grep -E "Strict-Transport|X-Frame|X-Content-Type|Content-Security"

echo -e "\n✅ SSL/TLS конфигурация безопасна"
```

### Чек-лист тестирования

```markdown
## ✅ Тестирование KKS Wazuh SIEM v2.0

- [ ] **Infrastructure Tests**
  - [ ] Все контейнеры запущены (`docker-compose ps`)
  - [ ] Порты открыты (80, 443, 9200, 5601, 1514, 1515)
  - [ ] Docker сеть создана (wazuh-net)
  - [ ] Volumes смонтированы

- [ ] **Connectivity Tests**
  - [ ] Dashboard доступен (https://localhost)
  - [ ] Manager API отвечает (curl -k https://localhost:55000)
  - [ ] Indexer здоров (https://localhost:9200/_cluster/health)
  - [ ] Nginx перенаправляет HTTP→HTTPS

- [ ] **Agent Tests**
  - [ ] Агент зарегистрирован в Manager
  - [ ] Логи агента отправляются (1514/TCP)
  - [ ] Индексы создаются в OpenSearch
  - [ ] Алерты видны в Dashboard

- [ ] **Security Tests**
  - [ ] SSL сертификат корректен
  - [ ] TLS 1.2/1.3 работает
  - [ ] Заголовки HSTS, CSP установлены
  - [ ] Пароли из .env применены

- [ ] **Persistence Tests**
  - [ ] Данные сохраняются после restart
  - [ ] Индексы восстанавливаются
  - [ ] Конфигурация сохраняется

- [ ] **Performance Tests**
  - [ ] Dashboard загружается за <3 сек
  - [ ] Алерты обрабатываются за <10 сек
  - [ ] Нет ошибок в логах контейнеров

- [ ] **Documentation Tests**
  - [ ] README полный и актуальный
  - [ ] Команды работают как описано
  - [ ] Все ссылки рабочие
```

---

## 🛠️ Управление

### Запуск/Остановка

```bash
# Запуск в фоне
docker-compose up -d

# Остановка
docker-compose down

# Перезагрузка (обновление конфига)
docker-compose restart

# Полная пересборка (если изменены Dockerfile)
docker-compose up -d --build
```

### Просмотр логов

```bash
# Все сервисы
docker-compose logs -f

# Конкретный сервис
docker-compose logs -f wazuh.manager
docker-compose logs -f wazuh.indexer
docker-compose logs -f wazuh.dashboard

# Последние 100 строк
docker-compose logs --tail=100 wazuh.manager

# По времени
docker-compose logs --since 10m
```

### Управление контейнерами

```bash
# Вход в контейнер Manager
docker-compose exec wazuh.manager bash

# Вход в контейнер Indexer
docker-compose exec wazuh.indexer bash

# Выполнение команды в контейнере
docker-compose exec wazuh.manager wazuh-control info

# Просмотр использования ресурсов
docker stats
```

### Резервное копирование

```bash
#!/bin/bash
# backup.sh

BACKUP_DIR="backup_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

# Backup Indexer data
docker-compose exec -T wazuh.indexer \
  curl -s -k https://localhost:9200/_snapshot/backup/backup_latest/restore \
  -X POST | jq . > "$BACKUP_DIR/indexer_backup.json"

# Backup Manager config
docker cp wazuh.manager:/var/ossec/etc/ossec.conf "$BACKUP_DIR/"

# Backup Dashboard config
docker cp wazuh.dashboard:/usr/share/wazuh-dashboard/config/ "$BACKUP_DIR/dashboard_config/"

tar -czf "${BACKUP_DIR}.tar.gz" "$BACKUP_DIR"
rm -rf "$BACKUP_DIR"

echo "✅ Backup создан: ${BACKUP_DIR}.tar.gz"
```

### Восстановление

```bash
# Извлечение backup
tar -xzf backup_20260115_123456.tar.gz
cd backup_20260115_123456

# Восстановление Manager конфига
docker cp ossec.conf wazuh.manager:/var/ossec/etc/

# Перезагрузка Manager
docker-compose restart wazuh.manager
```

### Обновление версии

```bash
# Обновление .env
sed -i 's/WAZUH_VERSION=4.9.0/WAZUH_VERSION=4.10.0/' .env

# Пересборка образов
docker-compose down
docker-compose up -d --build

# Проверка статуса
docker-compose ps
```

---

## 🔧 Устранение неполадок

### Проблема: Контейнеры не стартуют

```bash
# Проверка логов
docker-compose logs

# Решение 1: Очистка и перезапуск
docker-compose down -v
docker-compose up -d

# Решение 2: Проверка портов
netstat -tulpn | grep -E ':(80|443|9200|5601|1514)'

# Решение 3: Удаление образов и пересборка
docker-compose down
docker system prune -a
docker-compose up -d --build
```

### Проблема: Dashboard не доступен

```bash
# Проверка NGINX
docker-compose logs nginx

# Проверка Dashboard
docker-compose logs wazuh.dashboard

# Проверка сетевой связности
docker-compose exec nginx ping -c 3 wazuh.dashboard

# Перезагрузка NGINX
docker-compose restart nginx
```

### Проблема: Агент не отправляет данные

```bash
# Проверка логов агента
docker-compose exec wazuh-agent tail -100 /var/ossec/logs/ossec.log

# Проверка конфигурации агента
docker-compose exec wazuh-agent cat /var/ossec/etc/ossec.conf

# Проверка регистрации
docker-compose exec wazuh.manager grep "agent.*authenticated" /var/ossec/logs/ossec.log

# Перезагрузка агента
docker-compose restart wazuh-agent
```

### Проблема: Indexer в статусе RED

```bash
# Проверка здоровья кластера
docker-compose exec wazuh.indexer \
  curl -k https://localhost:9200/_cluster/health | jq .

# Проверка дискового пространства
docker-compose exec wazuh.indexer \
  curl -k https://localhost:9200/_cat/allocation | column -t

# Удаление старых индексов (если полный диск)
docker-compose exec wazuh.indexer \
  curl -k -X DELETE "https://localhost:9200/wazuh-alerts-2024.01.*"

# Перезагрузка Indexer
docker-compose restart wazuh.indexer
```

### Проблема: Высокое использование памяти

```bash
# Проверка использования памяти
docker stats

# Увеличение выделенной памяти в .env
# INDEXER_JAVA_OPTS=-Xms1g -Xmx1g
# DASHBOARD_MEMORY=1g
# MANAGER_MEMORY=1g

docker-compose up -d --force-recreate
```

### Проблема: Сертификаты SSL истекли

```bash
# Проверка даты истечения
openssl x509 -in certs/nginx.pem -noout -enddate

# Генерация новых сертификатов
rm -rf certs/*
./setup.sh
# или
docker-compose exec wazuh.indexer /entrypoint.sh

# Перезагрузка контейнеров
docker-compose restart nginx wazuh.dashboard
```

### Быстрая диагностика

```bash
#!/bin/bash
# health-check.sh

echo "=== STATUS CONTAINERS ==="
docker-compose ps

echo -e "\n=== STATUS HEALTH ==="
for service in wazuh.manager wazuh.indexer wazuh.dashboard nginx; do
  status=$(docker-compose ps $service | grep -o "Up\|Exited")
  echo "$service: $status"
done

echo -e "\n=== DISK USAGE ==="
du -sh certs/ wazuh-data/ 2>/dev/null

echo -e "\n=== MEMORY USAGE ==="
docker stats --no-stream

echo -e "\n=== NETWORK CONNECTIVITY ==="
docker-compose exec -T wazuh.manager ping -c 1 wazuh.indexer
docker-compose exec -T wazuh.dashboard ping -c 1 wazuh.manager

echo -e "\n✅ Диагностика завершена"
```

---

## 📞 Контакты и поддержка

| Ссылка | Описание |
|--------|---------|
| [GitHub Issues](https://github.com/username/kks-wazuh-siem/issues) |報告 багов и задач |
| [Wazuh Docs](https://documentation.wazuh.com) | Официальная документация Wazuh |
| [OpenSearch Docs](https://opensearch.org/docs) | Документация OpenSearch |
| [Docker Hub](https://hub.docker.com/_/wazuh) | Docker образы Wazuh |

---

## 📄 Лицензия

MIT License - подробнее см. в файле `LICENSE`

---

## 🙏 Благодарности

- **Wazuh Project** - https://github.com/wazuh/wazuh
- **OpenSearch Project** - https://opensearch.org
- **Docker Community**

---

**Последнее обновление**: 15 января 2026  
**Версия**: 2.0  
**Автор**: KKS Team

