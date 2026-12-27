# acer-homelab

Домашний сервер на базе старого ноутбука **Acer TravelMate** (Ubuntu 26.10, i3-7020U, 4 GB RAM, 500 GB HDD). Вся инфраструктура описана в Docker Compose под Git.

> Подробная схема сети и обоснование архитектурных решений — в [ARCHITECTURE.md](./ARCHITECTURE.md).

<img width="1503" height="923" alt="image" src="https://github.com/user-attachments/assets/2923f28b-d0bd-406c-b324-7aa6224ec145" />



## Сервисы

| Стек / Сервис | Назначение | Доступ |
| :--- | :--- | :--- |
| **Caddy** | Reverse proxy для локальных доменов `*.home.arpa` / `home.arpa` | Tailscale (`:80`) |
| **Homepage** | Единый дашборд с живыми виджетами (CPU/RAM, AdGuard, Kuma) | Tailscale (`:8088`, `home.arpa`, `dash.home.arpa`) |
| **AdGuard Home** | Общесетевой DNS-фильтр рекламы и телеметрии (через DHCP роутера) | LAN (`:53`), UI — Tailscale (`:8083`, `adguard.home.arpa`) |
| **Grafana + Prometheus** | Метрики хоста и контейнеров (Node Exporter, cAdvisor) | Tailscale (`:3000`, `grafana.home.arpa`) |
| **Uptime Kuma** | Мониторинг доступности сервисов + алерты в Telegram | Tailscale (`:3001`, `kuma.home.arpa`) |
| **Dockge** | Веб-интерфейс для управления Docker Compose стеками | Tailscale (`:5001`, `dockge.home.arpa`) |

## Безопасность и эксплуатация

* **Сетевая изоляция:** все админки и мониторинг привязаны к интерфейсу Tailscale (`<TAILSCALE_IP>`, задаётся через `.env`), наружу в локальную сеть открыт только DNS-порт AdGuard Home (статический IP `<LAN_IP>` на роутере). Хост закрыт `UFW` (`default deny`).
* **Секреты и конфигурация:** перед запуском скопируйте `.env.example` в `.env` в каждом стеке (`adguardhome`, `caddy`, `homepage`, `monitoring`) и заполните локальные значения; `.env` и рантайм-данные контейнеров исключены через `.gitignore`.
* **Бэкапы:** скрипт `backup.sh` запускается ежедневно по `cron` в 03:30, архивирует конфиги и Docker-тома (Grafana, Uptime Kuma, AdGuard Home) с ротацией 14 дней.

## Локальные домены (`.home.arpa`) и Caddy

Чтобы открывать сервисы по коротким именам вместо портов (поверх зашифрованного туннеля Tailscale), используется стек `stacks/caddy/`:

1. **Запуск Caddy:**
   ```bash
   cp stacks/caddy/.env.example stacks/caddy/.env
   # Укажите реальный TAILSCALE_IP в stacks/caddy/.env
   docker compose -f stacks/caddy/compose.yaml up -d
   ```
2. **DNS-перезаписи в AdGuard Home** (*Фильтры → Перезаписи DNS*): добавьте две записи, указывающие на `<TAILSCALE_IP>` сервера:
   * `*.home.arpa` → `<TAILSCALE_IP>`
   * `home.arpa` → `<TAILSCALE_IP>`
3. **Разрешённые хосты в Homepage:** добавьте `home.arpa,dash.home.arpa` в `HOMEPAGE_ALLOWED_HOSTS` (пример в `stacks/homepage/.env.example`) и перезапустите стек `homepage`, чтобы Homepage принимал запросы через Caddy. Опционально можно перевести ссылки `href:` в `stacks/homepage/config/services.yaml` на адреса `http://*.home.arpa`.
4. **Примечание по клиентскому DNS:**
   * Если в браузере включён **DoH (Secure DNS)**, запросы к `.home.arpa` могут уходить в публичный резолвер в обход AdGuard Home — отключите DoH для локальной сети или используйте системный DNS.
   * При одновременной работе стороннего VPN (перехватывающего системный DNS) настройте **Split DNS** для зоны `home.arpa` на локальный DNS-сервер или пропишите нужные домены в локальный файл `hosts` клиента.

## Структура репозитория

```text
acer-homelab/
├── ARCHITECTURE.md          # Схема сети и архитектурные решения
├── README.md                # Обзор проекта
├── backup.sh                # Скрипт ежедневного бэкапа конфигов и volumes
├── .gitignore               # Исключение .env, backups/ и рантайм-данных
└── stacks/
    ├── adguardhome/         # DNS-фильтрация
    ├── caddy/               # Reverse proxy для локальных доменов *.home.arpa
    ├── homepage/            # Дашборд + YAML-конфиги виджетов
    └── monitoring/          # Prometheus, Node Exporter, cAdvisor, Grafana, Uptime Kuma
```
