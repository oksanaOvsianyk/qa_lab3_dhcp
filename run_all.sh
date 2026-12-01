#!/bin/bash
# Повне виконання ЛР3 (DHCP) на власному комп'ютері.
# Запуск з папки репозиторію:  sudo bash run_all.sh
# Результат: логи в out_my/, захоплення трафіку в pcap_my/

cd "$(dirname "$0")"
LAB=$(pwd)
OUT=$LAB/out_my; PCAP=$LAB/pcap_my
mkdir -p "$OUT" "$PCAP"
USERNAME=${SUDO_USER:-$(whoami)}
HOST=$(hostname)
LEASES=/var/lib/dhcp/dhcpd.leases

run() {   # друкує команду з користувачем, хостом і часом, потім виконує її
  echo "${USERNAME}@${HOST} [$(date '+%Y-%m-%d %H:%M:%S')]\$ $*"
  eval "$@" 2>&1
}
log() { tee "$OUT/$1"; }
cap_start() { ip netns exec "$1" tcpdump -i eth0 -w "$PCAP/$2" -U >/dev/null 2>&1 & CAP=$!; sleep 1; }
cap_stop() { sleep 1; kill $CAP 2>/dev/null; wait $CAP 2>/dev/null; }
dhcpd_start() {   # $1 = конфіг
  pkill dhcpd 2>/dev/null; sleep 1; rm -f /run/dhcpd-pc1.pid
  ip netns exec pc1 dhcpd -4 -cf "$1" -lf $LEASES -pf /run/dhcpd-pc1.pid eth0
}
dhcl() { ip netns exec pc2 dhclient -4 "$@" -pf /run/dhclient-pc2.pid -lf /var/lib/dhcp/dhclient-pc2.leases eth0; }

echo "=== Перевірка пакетів ==="
for c in ip dhcpd dhclient tcpdump traceroute arping arp python3; do
  command -v $c >/dev/null || { echo "Немає команди $c — встанови пакети (див. README)"; exit 1; }
done
python3 -c "import scapy" 2>/dev/null || { echo "Немає python3-scapy: sudo apt install python3-scapy"; exit 1; }

# захист DNS самої WSL від dhclient-script
for ns in pc2 cl; do mkdir -p /etc/netns/$ns; touch /etc/netns/$ns/resolv.conf; done
mkdir -p /var/lib/dhcp; : > $LEASES

{
run whoami; echo "$USERNAME (через sudo)"
run hostname
run date
run uname -a
run "grep PRETTY_NAME /etc/os-release"
run "dhcpd --version"
} | log 00_environment.txt

# ---------- Топологія ----------
bash "$LAB/topology.sh" | log 00_topology.txt

# ---------- 1. Статична адреса ----------
{
run "ip netns exec pc2 ip addr show eth0"
run "ip netns exec pc2 ip addr add 10.0.0.5/8 dev eth0"
run "ip netns exec pc2 ifconfig eth0"
run "ip netns exec pc2 ping -c 3 10.0.0.1"
run "ip netns exec pc2 ping -c 2 -W 1 192.168.50.10"
run "ip netns exec pc2 ip route"
run "ip netns exec pc2 ip addr flush dev eth0"
} | log 01_static.txt

# ---------- 2. DHCP-сервер ----------
cp "$LAB/conf/dhcpd.conf" /etc/dhcp/dhcpd.conf
{
run "cat /etc/dhcp/dhcpd.conf"
run "dhcpd -t -cf /etc/dhcp/dhcpd.conf"
run "dhcpd_start /etc/dhcp/dhcpd.conf"
run "pgrep -a dhcpd"
} | log 02_dhcpd_start.txt

# ---------- 3. Отримання адреси + Wireshark ----------
cap_start pc1 01_dhcp_dora.pcap
{
run "dhcl -v"
run "ip netns exec pc2 ifconfig eth0"
run "ip netns exec pc2 ip route"
run "ip netns exec pc2 route -n"
} | log 03_dhclient.txt
cap_stop
tshark_ok=$(command -v tshark)
{ run "cat $LEASES"; } | log 04_leases.txt

# ---------- 4. Ping, traceroute, маршрути ----------
cap_start pc1 02_ping_traceroute.pcap
{
run "ip netns exec pc2 ping -c 3 10.0.0.1"
run "ip netns exec pc2 ping -c 3 192.168.50.10"
run "ip netns exec pc2 traceroute -n 192.168.50.10"
run "ip netns exec pc1 ip route"
run "ip netns exec pc1 sysctl net.ipv4.ip_forward"
run "ip netns exec pc2 ip route get 192.168.50.10"
run "ip netns exec srv ip route"
} | log 05_ping_traceroute_routes.txt
cap_stop

# ---------- TC-0 ----------
cap_start pc2 03_tc0_arp_resolve.pcap
{
run "ip netns exec pc1 ip link show eth0"
run "ip netns exec pc2 ip neigh flush dev eth0"
run "ip netns exec pc2 ip neigh show 10.0.0.1"
run "ip netns exec pc2 arping -c 1 -I eth0 10.0.0.1"
run "ip netns exec pc2 ping -c 1 10.0.0.1"
run "ip netns exec pc2 ip neigh show 10.0.0.1"
run "ip netns exec pc2 arp -n"
} | log 06_tc0.txt
cap_stop

# ---------- TC-1 ----------
ip netns exec pc2 ping -c 1 10.0.0.1 >/dev/null; sleep 2
cap_start pc2 04_tc1_arp_update.pcap
{
run "ip netns exec pc2 ip neigh show 10.0.0.1"
run "ip netns exec pc1 ip link set eth0 address 02:00:00:00:01:99"
run "ip netns exec pc2 ip neigh show 10.0.0.1"
sleep 1.5
run "ip netns exec pc1 python3 scripts/send_arp_reply.py 02:00:00:00:01:99 10.0.0.10 02:00:00:00:02:01"
sleep 0.5
run "ip netns exec pc2 ip neigh show 10.0.0.1"
run "ip netns exec pc2 ping -c 1 10.0.0.1"
} | log 07_tc1.txt
cap_stop
ip netns exec pc1 ip link set eth0 address 02:00:00:00:01:01; sleep 1

# ---------- TC-2 ----------
cap_start pc2 05_tc2_static_arp.pcap
{
run "ip netns exec pc2 ip neigh flush dev eth0"
run "ip netns exec pc2 arp -s 10.0.0.1 02:00:00:00:01:01"
run "ip netns exec pc2 arp -n"
run "ip netns exec pc2 ip neigh show 10.0.0.1"
run "ip netns exec pc2 ping -c 3 10.0.0.1"
} | log 08_tc2.txt
cap_stop
{
run "ip netns exec pc2 arp -s 10.0.0.1 02:00:00:00:de:ad"
run "ip netns exec pc2 arp -n"
run "ip netns exec pc2 ping -c 3 -W 1 10.0.0.1"
run "ip netns exec pc2 arp -d 10.0.0.1"
} | log 08_tc2_negative.txt

# ---------- TC-3 ----------
cap_start pc1 06_tc3_release_renew.pcap
{
run "ip netns exec pc2 ip -4 addr show eth0"
run "dhcl -r -v"
run "ip netns exec pc2 ip -4 addr show eth0"
run "grep -A8 'lease 10.0.0.10' $LEASES | tail -9"
run "dhcl -v"
run "ip netns exec pc2 ip -4 addr show eth0"
} | log 09_tc3.txt
cap_stop

# ---------- BUG-01: неправильний router ----------
sed 's/option routers 10.0.0.1;/option routers 192.168.1.1;/' conf/dhcpd.conf > conf/dhcpd.conf.defect0
dhcl -r >/dev/null 2>&1
cap_start pc1 07_defect0_wrong_router.pcap
{
run "diff conf/dhcpd.conf conf/dhcpd.conf.defect0"
run "dhcpd -t -cf conf/dhcpd.conf.defect0; echo exit code: \$?"
run "dhcpd_start conf/dhcpd.conf.defect0"
run "dhcl -v"
run "ip netns exec pc2 ip -4 addr show eth0"
run "ip netns exec pc2 ip route"
run "ip netns exec pc2 ping -c 2 10.0.0.1"
run "ip netns exec pc2 ping -c 2 -W 1 192.168.50.10"
run "ip netns exec pc2 traceroute -n -m 3 192.168.50.10"
run "ip netns exec pc2 ip route add default via 192.168.1.1"
} | log 10_bug01_wrong_router.txt
cap_stop

# ---------- BUG-02: без range ----------
sed '/^range/d' conf/dhcpd.conf > conf/dhcpd.conf.defect2
dhcl -r >/dev/null 2>&1; ip netns exec pc2 ip addr flush dev eth0
pkill dhcpd; sleep 1; rm -f /run/dhcpd-pc1.pid; : > $LEASES
ip netns exec pc1 dhcpd -4 -f -d -cf conf/dhcpd.conf.defect2 -lf $LEASES -pf /run/dhcpd-pc1.pid eth0 > "$OUT/11_bug02_dhcpd_log.txt" 2>&1 &
sleep 2
{
run "diff conf/dhcpd.conf conf/dhcpd.conf.defect2"
run "timeout 15 ip netns exec pc2 dhclient -4 -1 -v -pf /run/dhclient-pc2.pid -lf /tmp/dhcl2.leases eth0"
run "ip netns exec pc2 ip -4 addr show eth0"
echo "--- лог dhcpd (PC1) ---"; grep -E 'DHCPDISCOVER' "$OUT/11_bug02_dhcpd_log.txt" | head -3
} | log 11_bug02_no_range.txt
pkill dhcpd; ip netns exec pc2 pkill dhclient; sleep 1

# ---------- BUG-04: range поза підмережею (власна помилка) ----------
sed 's/^range 10.0.0.10 10.0.0.20;/range 192.168.1.50 192.168.1.100;/' conf/dhcpd.conf > conf/dhcpd.conf.defect4
rm -f /run/dhcpd-pc1.pid
{
run "diff conf/dhcpd.conf conf/dhcpd.conf.defect4"
run "dhcpd -t -cf conf/dhcpd.conf.defect4; echo exit code: \$?"
run "ip netns exec pc1 dhcpd -4 -cf conf/dhcpd.conf.defect4 -lf $LEASES -pf /run/dhcpd-pc1.pid eth0"
run "pgrep -a dhcpd || echo '(процес dhcpd не запущений)'"
run "timeout 15 ip netns exec pc2 dhclient -4 -1 -v -pf /run/dhclient-pc2.pid -lf /tmp/dhcl4.leases eth0"
run "ip netns exec pc2 ip -4 addr show eth0 || true"
} | log 12_bug04_bad_range.txt
ip netns exec pc2 pkill dhclient 2>/dev/null; pkill dhcpd 2>/dev/null; sleep 1

# ---------- BUG-03: два DHCP-сервери ----------
bash "$LAB/scripts/topology_two_servers.sh" >/dev/null
: > /tmp/lA; : > /tmp/lB
ip netns exec dA dhcpd -4 -q -cf conf/dhcpd.conf -lf /tmp/lA -pf /run/dA.pid eth0
ip netns exec dB dhcpd -4 -q -cf conf/dhcpd_rogue.conf -lf /tmp/lB -pf /run/dB.pid eth0
sleep 1
ip netns exec cl tcpdump -i eth0 -w "$PCAP/08_two_dhcp_servers.pcap" -U port 67 or port 68 >/dev/null 2>&1 & CAP=$!; sleep 1
{
run "pgrep -a dhcpd"
run "ip netns exec cl dhclient -4 -v -pf /run/dhcl.pid -lf /tmp/dhcl.leases eth0"
run "ip netns exec cl ip -4 addr show eth0"
run "ip netns exec cl ip route"
run "ip netns exec cl ping -c 2 -W 1 10.0.0.1"
} | log 13_bug03_two_servers.txt
cap_stop

# ---------- Прибирання ----------
pkill dhclient 2>/dev/null; pkill dhcpd 2>/dev/null
for ns in pc1 pc2 srv sw dA dB cl; do ip netns del $ns 2>/dev/null; done
chown -R "$USERNAME" "$OUT" "$PCAP" conf 2>/dev/null
{ run date; } | log 99_finished.txt
echo
echo "ГОТОВО. Логи: $OUT   Захоплення: $PCAP"
