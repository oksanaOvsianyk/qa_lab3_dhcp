#!/bin/bash
# Віртуальна топологія для ЛР (Linux network namespaces)
#
#   PC2 (клієнт DHCP)          PC1 (DHCP-сервер + маршрутизатор)          SRV
#   eth0 (DHCP) ---- 10.0.0.0/8 ---- eth0 10.0.0.1 | eth1 192.168.50.1 ---- eth0 192.168.50.10
#
set -e
for ns in pc1 pc2 srv; do ip netns del $ns 2>/dev/null || true; done
for ns in pc1 pc2 srv; do ip netns add $ns; ip -n $ns link set lo up; done

ip link add pc1-eth0 type veth peer name pc2-eth0
ip link add pc1-eth1 type veth peer name srv-eth0
ip link set pc1-eth0 netns pc1; ip -n pc1 link set pc1-eth0 name eth0
ip link set pc2-eth0 netns pc2; ip -n pc2 link set pc2-eth0 name eth0
ip link set pc1-eth1 netns pc1; ip -n pc1 link set pc1-eth1 name eth1
ip link set srv-eth0 netns srv; ip -n srv link set srv-eth0 name eth0

# Фіксовані MAC-адреси, щоб їх було легко впізнати у Wireshark
ip -n pc1 link set eth0 address 02:00:00:00:01:01
ip -n pc1 link set eth1 address 02:00:00:00:01:02
ip -n pc2 link set eth0 address 02:00:00:00:02:01
ip -n srv link set eth0 address 02:00:00:00:03:01

ip -n pc1 addr add 10.0.0.1/8 dev eth0
ip -n pc1 addr add 192.168.50.1/24 dev eth1
ip -n srv addr add 192.168.50.10/24 dev eth0
for i in "pc1 eth0" "pc1 eth1" "pc2 eth0" "srv eth0"; do set -- $i; ip -n $1 link set $2 up; done
ip -n srv route add default via 192.168.50.1
ip netns exec pc1 sysctl -qw net.ipv4.ip_forward=1
echo "topology ready"
