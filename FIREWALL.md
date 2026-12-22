# Firewall and local VM recovery

The VPN helper does not manage UFW or flush firewall rules. Preserve the firewall and add only targeted exceptions required by local services.

## Verified local libvirt network

- Network and VM: `bytemaker-test`
- Bridge: `virbr-bmtest`
- Network: 192.168.150.0/24
- Host gateway: 192.168.150.1
- VM reservation: 192.168.150.10
- DHCP dynamic pool: 192.168.150.100–192.168.150.200
- NAT networking, bridge MTU 1280, network autostart enabled.

## DHCP firewall exception

The working fix allowed only inbound IPv4 DHCP to the server on the virtual bridge:

```bash
sudo ufw allow in on virbr-bmtest proto udp \
  from 0.0.0.0/0 port 68 to 0.0.0.0/0 port 67
```

Check existing rules before adding duplicates:

```bash
sudo ufw status verbose
sudo ufw show added
```

Previously observed policy: incoming deny, outgoing allow, routed deny. Do not disable UFW or open DHCP on the physical or VPN interfaces. Other existing rules are not changed.

## dnsmasq DHCP reservation permissions

The libvirt-generated `bytemaker-test.addnhosts` and `bytemaker-test.hostsfile` files were root:root mode 0600 while the DHCP process ran as nobody. Logs confirmed permission denied. Fix only those two data files if the issue recurs and the process still runs as nobody:

```bash
sudo ls -l /var/lib/libvirt/dnsmasq/bytemaker-test.{addnhosts,hostsfile}
ps -eo user,group,pid,args | grep '[d]nsmasq'
sudo chgrp nobody /var/lib/libvirt/dnsmasq/bytemaker-test.{addnhosts,hostsfile}
sudo chmod 640 /var/lib/libvirt/dnsmasq/bytemaker-test.{addnhosts,hostsfile}
sudo pkill -HUP -u nobody -f '/var/lib/libvirt/dnsmasq/bytemaker-test.conf'
```

Do not broadly change permissions of all libvirt or dnsmasq files. Libvirt may regenerate the data files on reboot; the permanent generation/ownership cause was not diagnosed. Recheck logs and permissions after a reboot rather than assuming the permission fix persists.

## Verify the VM

```bash
virsh -c qemu:///system net-list --all
virsh -c qemu:///system list --all
virsh -c qemu:///system net-dhcp-leases bytemaker-test
ip -br addr show virbr-bmtest
ip -4 route get 192.168.150.10
ip neigh show dev virbr-bmtest
ping -c 3 192.168.150.10
```

Observe DHCP traffic without changing configuration:

```bash
sudo tcpdump -ni virbr-bmtest -vv 'udp port 67 or udp port 68'
journalctl -b -t dnsmasq --no-pager -n 50
```

The missing DHCP Offer was resolved after the targeted UFW rule, following correction of file permissions. Actual guest address assignment and ARP are separate from policy routing. When the bridge is unavailable the VPN script intentionally blocks the VM subnet rather than leaking it into either VPN.

For encrypted recovery of the actual UFW rules and libvirt network XML, run backup-profiles.sh with the individually reviewed extra paths in README.md. Do not blindly restore a firewall snapshot over a live system.
