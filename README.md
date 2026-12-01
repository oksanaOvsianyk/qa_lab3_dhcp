# Лабораторна робота №3 — DHCP (Овсяник Оксана, ІС-33, варіант 0)

Схему «два комп'ютери» змодельовано на одній Ubuntu-машині через Linux network namespaces.

## Відтворення
```bash
sudo apt-get install isc-dhcp-server isc-dhcp-client iproute2 net-tools tcpdump wireshark traceroute arping
pip install scapy            # лише для TC-1
sudo bash topology.sh        # PC1 (DHCP+router) — PC2 (client) — SRV
sudo cp conf/dhcpd.conf /etc/dhcp/dhcpd.conf
sudo touch /var/lib/dhcp/dhcpd.leases
sudo ip netns exec pc1 dhcpd -4 -cf /etc/dhcp/dhcpd.conf eth0
sudo ip netns exec pc1 wireshark -i eth0 &     # або tcpdump -w
sudo ip netns exec pc2 dhclient -v eth0
sudo ip netns exec pc2 ip route
sudo ip netns exec pc2 traceroute -n 192.168.50.10
```
Команди на «комп'ютері» X виконуються як `sudo ip netns exec X <команда>`.

## Структура
- `topology.sh`, `scripts/topology_two_servers.sh` — топології
- `scripts/send_arp_reply.py` — ARP-reply для TC-1
- `conf/` — робочий конфіг і конфіги з помилками (defect0 = неправильний router, defect2 = без range, rogue = другий сервер)
- `out/` — логи виконання, `pcap/` — захоплення для Wireshark
