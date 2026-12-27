# Архитектура домашней лаборатории (`acer-homelab`)

Документ описывает архитектуру домашнего сервера на базе ноутбука **Acer TravelMate** под управлением Ubuntu 26.10 в рамках подхода Infrastructure as Code (Docker Compose + Git).

## 1. Аппаратные ограничения и цели

| Параметр | Значение | Архитектурное влияние |
| :--- | :--- | :--- |
| **Устройство** | Acer TravelMate | Ноутбучное охлаждение (простой: CPU ~42°C, PCH ~40°C) — избегаем постоянной фоновой нагрузки |
| **CPU** | Intel Core i3-7020U (2C / 4T) | Увеличенные интервалы опроса метрик, отказ от тяжёлых агентов |
| **ОЗУ и Swap** | 3.7 GiB RAM + 3.7 GiB swap | Жёсткие лимиты памяти на контейнеры, чтобы не уходить в свопинг на медленный HDD |
| **Накопитель** | 500 GB HDD (5400 rpm, `ROTA=1`) | Низкий IOPS — критично минимизировать частую случайную запись (`random I/O`) |
| **Разметка** | LVM root | Ограничение TSDB Prometheus (`2GB` / `15d`), ротация логов Docker и ротация бэкапов (14 дней) |

## 2. Схема сети и сервисов

```mermaid
graph TD
    subgraph LAN ["Локальная сеть (<LAN_SUBNET>)"]
        Router["Роутер (DHCP DNS → <LAN_IP>)"]
        Devices["Домашние устройства"]
        Devices --> Router
    end

    subgraph Tailnet ["Tailscale VPN (<TAILSCALE_IP>)"]
        Admin["Админ-клиент (ПК / Телефон)"]
    end

    subgraph Server ["Homelab Server (Ubuntu 26.10, UFW: default deny)"]
        AdGuardDNS["AdGuard Home DNS (:53, rewrite *.home.arpa → <TAILSCALE_IP>)"]
        Caddy["Caddy Reverse Proxy (<TAILSCALE_IP>:80)"]
        
        subgraph AdminUI ["Админки (bind только на <TAILSCALE_IP>)"]
            Homepage["Homepage (:8088)"]
            Grafana["Grafana (:3000)"]
            Kuma["Uptime Kuma (:3001)"]
            AdGuardUI["AdGuard Home UI (:8083)"]
            Dockge["Dockge (:5001)"]
        end

        subgraph Internal ["Внутренняя Docker-сеть (monitoring)"]
            Prom["Prometheus (127.0.0.1:9090)"]
            NodeExp["Node Exporter"]
            cAdv["cAdvisor"]
        end

        Cron["Cron (03:30) → backup.sh"]
    end

    Router -->|DNS-запросы| AdGuardDNS
    Admin -->|WireGuard / HTTP *.home.arpa| Caddy
    Caddy --> AdminUI
    Homepage -.->|Виджеты| AdGuardUI
    Homepage -.->|Виджеты| Kuma
    Grafana --> Prom
    Prom --> NodeExp
    Prom --> cAdv
    Kuma -->|Алерты| TG["Telegram Bot"]
```

## 3. Роли компонентов

| Компонент | Стек | Порт / Интерфейс | Назначение |
| :--- | :--- | :--- | :--- |
| **Caddy** | `caddy` | `<TAILSCALE_IP>:80` (`network_mode: host`) | Reverse proxy для локальных доменов `*.home.arpa` и `home.arpa` |
| **Homepage** | `homepage` | `<TAILSCALE_IP>:8088` | Единый дашборд с живыми виджетами (ресурсы хоста, AdGuard, Uptime Kuma) |
| **AdGuard Home** | `adguardhome` | LAN `:53`, UI `<TAILSCALE_IP>:8083` | Общесетевая DNS-фильтрация рекламы и телеметрии |
| **Grafana** | `monitoring` | `<TAILSCALE_IP>:3000` | Визуализация метрик из Prometheus |
| **Uptime Kuma** | `monitoring` | `<TAILSCALE_IP>:3001` | Мониторинг доступности сервисов и алерты в Telegram |
| **Prometheus** | `monitoring` | `127.0.0.1:9090` | Сбор и хранение временных рядов (TSDB) |
| **Node Exporter** | `monitoring` | Внутренний (без публикации) | Системные метрики хоста (CPU, RAM, HDD, температуры `hwmon`) |
| **cAdvisor** | `monitoring` | Внутренний (без публикации) | Метрики Docker-контейнеров |
| **Dockge** | Хост | `<TAILSCALE_IP>:5001` | Веб-управление Docker Compose стеками |

## 4. Оптимизация под слабое железо и HDD 5400 rpm

1. **Снижение `random I/O` (`scrape_interval: 30s`):** интервал опроса Prometheus увеличен вдвое относительно стандартных 15s, что снижает нагрузку на `i3-7020U` и количество записей WAL/TSDB на механический диск.
2. **Ограничение TSDB Prometheus (`15d` и `2GB`):** хранилище очищается при достижении любого из порогов, защищая корневой LVM-раздел.
3. **Облегчение cAdvisor:** флаги `--docker_only=true` и `--housekeeping_interval=30s` отключают сбор лишних системных cgroups и снижают фоновую нагрузку.
4. **Ротация логов Docker:** через YAML-якорь `x-logging` на каждый контейнер задано ограничение `max-size: 10m`, `max-file: 3` (до 30 МБ на контейнер).
5. **Лимиты памяти (`deploy.resources.limits.memory`):** потолок стека мониторинга ограничен (~1.31 GiB при реальном потреблении ~300–500 MiB), чтобы исключить свопинг на 5400 rpm HDD.
6. **Контроль температур:** Node Exporter собирает показания датчиков ядра через `/sys/class/hwmon`.

## 5. Безопасность и резервное копирование

### Сетевая модель и изоляция
* **Tailscale + UFW:** на хосте включён `UFW` (`default deny incoming`), доступ к управлению и админкам открыт только внутри зашифрованной сети Tailscale (`<TAILSCALE_IP>`). В локальную сеть (`<LAN_IP>`) выставлен только DNS-порт AdGuard Home (`:53`).
* **Обход UFW со стороны Docker:** чтобы опубликованные порты Docker не светились в локальную сеть в обход правил UFW, все админки в `compose.yaml` жёстко привязаны к IP-адресу интерфейса Tailscale (`${TAILSCALE_IP}:<port>`).
* **Внутренние сервисы:** Node Exporter и cAdvisor не публикуют порты на хост; Prometheus слушает только `127.0.0.1:9090`.

### Локальные домены (`.home.arpa`) и Caddy
* **Зона `.home.arpa` (RFC 8375):** специально зарезервирована IETF для домашних сетей, не пересекается с публичными доменами и не конфликтует с mDNS (в отличие от `.local`). В AdGuard Home задаются две DNS-перезаписи (`*.home.arpa` и `home.arpa` → `<TAILSCALE_IP>`).
* **Изоляция на интерфейсе Tailscale:** Caddy запускается с `network_mode: host` и явным `bind {$TAILSCALE_IP}` в `Caddyfile`, поэтому порт `:80` доступен только внутри Tailscale и не открывается в LAN.
* **Почему `auto_https off`:** для непубличной зоны `.home.arpa` невозможно выпустить публичный сертификат Let's Encrypt через HTTP-01, а автоматический выпуск локального самоподписанного сертификата потребовал бы установки собственного root CA на каждое клиентское устройство. Поскольку доступ к админкам возможен только через зашифрованный туннель Tailscale (WireGuard), трафик уже защищён на транспортном уровне.

### Принцип наименьших привилегий и секреты
* Системные пути хоста (`/`, `/proc`, `/sys`, `/var/lib/docker`, `/var/run/docker.sock`) смонтированы в контейнеры только на чтение (`:ro`).
* Секреты (пароли Grafana, креды виджетов Homepage) вынесены в локальные `.env` файлы и исключены из Git через `.gitignore`.

### Резервное копирование
* Скрипт `./backup.sh` (из каталога репозитория) запускается ежедневно через `root` crontab в **03:30**.
* В единый архив `.tar.gz` собираются `compose`-файлы, конфиги AdGuard Home и Homepage, а также именованные Docker-тома `monitoring_grafana_data` и `monitoring_uptime_kuma_data`.
* Автоматическая ротация удаляет архивы старше **14 дней**.
