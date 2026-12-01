# Лабораторна робота №3 — DHCP

Дисципліна «Тестування та контроль якості (QA) вбудованих систем»
Овсяник Оксана, група ІС-33, варіант 0 (номер у списку 15, 15 mod 3 = 0)

Роботу виконано на власному комп'ютері: Ubuntu 26.04.1 LTS у WSL2, користувач `oksana`, хост `DESKTOP-523JC61`, 1 грудня 2026.
Схему «два комп'ютери» змодельовано через Linux network namespaces: PC1 (DHCP-сервер і маршрутизатор), PC2 (клієнт), SRV (вузол в іншій мережі).

## Запуск
```bash
sudo apt install -y isc-dhcp-server isc-dhcp-client iproute2 net-tools traceroute tcpdump arping python3-scapy
sudo bash run_all.sh
```
Скрипт виконує всі кроки роботи і друкує перед кожною командою користувача, хост і час.
Нові логи він пише в `out_my/`, захоплення трафіку — в `pcap_my/`.
Окрема команда на «комп'ютері» X: `sudo ip netns exec X <команда>`.

## Структура
| Шлях | Вміст |
| --- | --- |
| `run_all.sh` | Виконання всієї роботи |
| `topology.sh` | Топологія PC1 — PC2 — SRV |
| `scripts/topology_two_servers.sh` | Топологія для BUG-03 (два DHCP-сервери) |
| `scripts/send_arp_reply.py` | Відправка ARP-reply для TC-1 |
| `conf/dhcpd.conf` | Робочий конфіг DHCP-сервера |
| `conf/dhcpd.conf.defect0` | BUG-01: маршрутизатор з чужої підмережі (варіант 0) |
| `conf/dhcpd.conf.defect2` | BUG-02: без `range` |
| `conf/dhcpd.conf.defect4` | BUG-04: `range` поза підмережею (власна помилка) |
| `conf/dhcpd_rogue.conf` | BUG-03: другий DHCP-сервер у сегменті |
| `out/` | Логи виконання кожного кроку |
| `pcap/` | Захоплення трафіку для Wireshark |
| `history_lab3.txt` | Історія команд терміналу |

## Тест-кейси і дефекти
- TC-0 (варіант): отримання MAC-адреси за відомою IP — Passed
- TC-1: оновлення ARP-таблиці при ARP-reply — Passed
- TC-2: статичний ARP-запис і ping — Passed
- TC-3 (власний): DHCP release/renew — Passed
- BUG-01 (варіант): неправильно вказаний маршрутизатор
- BUG-02: не вказано діапазон адрес
- BUG-03: конфлікт двох DHCP-серверів
- BUG-04 (власна помилка): діапазон адрес поза підмережею
