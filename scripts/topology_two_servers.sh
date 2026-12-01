#!/bin/bash
# Один L2-сегмент (bridge "sw"): легітимний DHCP (dA), другий/«чужий» DHCP (dB), клієнт (cl)
set -e
for ns in sw dA dB cl; do ip netns del $ns 2>/dev/null || true; done
for ns in sw dA dB cl; do ip netns add $ns; ip -n $ns link set lo up; done
ip -n sw link add br0 type bridge; ip -n sw link set br0 up
i=1
for ns in dA dB cl; do
  ip link add $ns-e0 type veth peer name sw-p$i
  ip link set $ns-e0 netns $ns; ip -n $ns link set $ns-e0 name eth0
  ip link set sw-p$i netns sw; ip -n sw link set sw-p$i master br0; ip -n sw link set sw-p$i up
  i=$((i+1))
done
ip -n dA link set eth0 address 02:00:00:00:0a:01
ip -n dB link set eth0 address 02:00:00:00:0b:01
ip -n cl link set eth0 address 02:00:00:00:0c:01
ip -n dA addr add 10.0.0.1/8 dev eth0
ip -n dB addr add 192.168.1.1/24 dev eth0
for ns in dA dB cl; do ip -n $ns link set eth0 up; done
