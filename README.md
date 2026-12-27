# acer-homelab

Домашний сервер на базе старого ноутбука **Acer TravelMate** (Ubuntu 26.10, i3-7020U, 4 GB RAM, 500 GB HDD). Вся инфраструктура описана в Docker Compose под Git.

> Подробная схема сети и обоснование архитектурных решений — в [ARCHITECTURE.md](./ARCHITECTURE.md).

<img width="1503" height="923" alt="image" src="https://github.com/user-attachments/assets/2923f28b-d0bd-406c-b324-7aa6224ec145" />



## Сервисы

| Стек / Сервис | Назначение | Доступ |
| :--- | :--- | :--- |
| **Homepage** | Единый дашборд с живыми виджетами (CPU/RAM, AdGuard, Kuma) | Tailscale (`:8088`) |
| **AdGuard Home** | Общесетевой DNS-фильтр рекламы и телеметрии (через DHCP роутера) | LAN (`:53`), UI — Tailscale (`:8083`) |
| **Grafana + Prometheus** | Метрики хоста и контейнеров (Node Exporter, cAdvisor) | Tailscale (`:3000`) |
| **Uptime Kuma** | Мониторинг доступности сервисов + алерты в Telegram | Tailscale (`:3001`) |
| **Dockge** | Веб-интерфейс для управления Docker Compose стеками | Tailscale (`:5001`) |

## Безопасность и эксплуатация

* **Сетевая изоляция:** все админки и мониторинг привязаны к интерфейсу Tailscale (`<TAILSCALE_IP>`, задаётся через `.env`), наружу в локальную сеть открыт только DNS-порт AdGuard Home (статический IP `<LAN_IP>` на роутере). Хост закрыт `UFW` (`default deny`).
* **Секреты и конфигурация:** перед запуском скопируйте `.env.example` в `.env` в каждом стеке (`adguardhome`, `homepage`, `monitoring`) и заполните локальные значения; `.env` и рантайм-данные контейнеров исключены через `.gitignore`.
* **Бэкапы:** скрипт `backup.sh` запускается ежедневно по `cron` в 03:30, архивирует конфиги и Docker-тома (Grafana, Uptime Kuma, AdGuard Home) с ротацией 14 дней.

## Структура репозитория

```text
acer-homelab/
├── ARCHITECTURE.md          # Схема сети и архитектурные решения
├── README.md                # Обзор проекта
├── backup.sh                # Скрипт ежедневного бэкапа конфигов и volumes
├── .gitignore               # Исключение .env, backups/ и рантайм-данных
└── stacks/
    ├── adguardhome/         # DNS-фильтрация
    ├── homepage/            # Дашборд + YAML-конфиги виджетов
    └── monitoring/          # Prometheus, Node Exporter, cAdvisor, Grafana, Uptime Kuma
