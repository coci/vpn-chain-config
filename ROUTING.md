# Routing and DNS

## Network topology

The helper creates a temporary NetworkManager WireGuard profile `vpn-chain-ws` on `ws-chain`, cloned from `ws-bkk`. It sends Windscribe's encrypted transport over the selected first hop. The `pri` mode expects a manually connected Pritunl IPv4 TUN interface `tun0`, gateway `192.168.233.1`, and the previously observed Pritunl endpoint; it refuses unexpected configurations rather than guessing. Company policy must permit VPN chaining.

| Table | Function |
| --- | --- |
| 55021 | Outer tunnel / first hop; unreachable fallback for marked Windscribe transport |
| 55022 | Windscribe exit (general internet) |
| 55023 | Dedicated local VM subnet, independent of missing main-table bridge route |
| main (254) | Existing LAN and Docker routes |

In all modes, 192.168.150.0/24 uses routing table 55023 with `virbr-bmtest` and source 192.168.150.1. Its fallback is unreachable, so addresses in the local range cannot fall through to Windscribe when the bridge route is unavailable. If the bridge is missing or the route cannot be installed, start the bridge and restart the VPN-chain to install that route. Priority 9012 reserves this subnet. Local Docker and LAN routes remain exceptions as configured by each mode.

## Company exceptions: pri only

| Destination | Path |
| --- | --- |
| 192.168.150.3 (GitLab) | Pritunl, overrides the VM subnet |
| 10.20.50.34–39 (includes SSH 10.20.50.35) | Pritunl |
| 10.20.50.43 | Pritunl |
| 10.20.50.111 (company DNS) | Pritunl |
| 185.143.233.235 and 185.143.234.235 | Pritunl |
| Windscribe endpoint (resolved at startup) | Pritunl transport |
| Public traffic including Claude | Windscribe exit |

Company DNS suffixes: `abanicon.com`, `abanchange.me`, `abansite.com`, `abantether.com`. Windscribe DNS is 10.255.255.3 for ordinary queries; systemd-resolved is configured per-link and company DNS is restored on normal stop. The company IP exceptions are fixed IPv4 routes, not an application-layer proxy. Unrelated hosts sharing an exception IP also follow Pritunl; unlisted DNS answers or unknown IPv6 addresses are not covered. The startup check refuses unexpected known host addresses. Browser/app secure DNS or proxies may behave differently.

## Disconnect protection

In pri mode, independently installed IPv4 and IPv6 policy rules end with an unreachable rule at priority 9021. They are intended to block ordinary traffic if the temporary Windscribe connection disappears, until an intentional stop removes the rules. Company and local exceptions are earlier. The original SHT22 and VS11.65.6 modes retain their original NetworkManager-managed rules; do not assume the pri-specific persistent fallback applies to those modes. Unexpected disconnect protection was not live-tested.

## Diagnostics

```bash
ip -4 rule show
ip -6 rule show
ip -4 route show table 55021
ip -4 route show table 55022
ip -4 route show table 55023
ip -4 route get 1.1.1.1
ip -4 route get 192.168.150.10
ip -4 route get 192.168.150.3
resolvectl status
vpn-chain status
```

Never flush routing tables or policy rules indiscriminately. Use `vpn-chain stop` to remove script-managed resources. The helper preflights reserved tables and priorities to avoid overwriting other configurations.
