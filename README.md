# VPN chain configuration backup

Private recovery repository for the working Omarchy/Linux setup. This is a backup of the installed NetworkManager VPN-chain helper, not a new VPN client.

## Files

- `vpn-chain`: exact copy of the installed executable.
- `ROUTING.md`: policy routing, DNS, company exceptions, VM and Docker routing.
- `FIREWALL.md`: known UFW DHCP rule and libvirt/dnsmasq recovery procedure.
- `backup-profiles.sh`: creates an encrypted `profiles.tar.gpg` from selected persistent NetworkManager profiles and optionally reviewed extra files.
- `.gitignore`: rejects common plaintext VPN credential formats.

Keep this repository private, and only back up company configuration if company policy permits it. Never commit unencrypted private keys, tokens, VPN profiles, certificates with private keys, passwords, or authentication exports. The encrypted archive is deliberately not created until its owner supplies a local encryption passphrase.

## Installation and dependencies

Requires Linux, Bash, NetworkManager (`nmcli`), iproute2, WireGuard utilities (`wg`), systemd-resolved (`resolvectl`), and the existing persistent NetworkManager profiles `SHT22`, `VS11.65.6`, and `ws-bkk` for the modes you use. The `ws-bkk` profile must be WireGuard with autoconnect disabled. Pritunl is installed separately and must be connected manually for `pri`.

Install only when the chain is stopped:

```bash
bash -n vpn-chain
mkdir -p ~/.local/bin
if [ -e ~/.local/bin/vpn-chain ]; then
    cp -p ~/.local/bin/vpn-chain ~/.local/bin/vpn-chain.backup.$(date +%Y%m%d-%H%M%S)
fi
install -m 755 vpn-chain ~/.local/bin/vpn-chain
```

### Usage

```bash
vpn-chain start SHT22
vpn-chain start VS11.65.6
# Or connect Pritunl manually, then:
vpn-chain start pri

vpn-chain status
vpn-chain stop
vpn-chain stop --all
```

Do not start a second mode before stopping the active chain. In the two original modes, `stop` leaves the first hop connected and `stop --all` disconnects it. In `pri`, both stop variants leave manually connected Pritunl alone.

### Verification

```bash
ip -4 route get 1.1.1.1
ip -4 route get 192.168.150.10
ip -4 route get 192.168.150.20
ip -4 route get 192.168.150.3
ip -4 rule show
ip -6 rule show
resolvectl status
vpn-chain status
```

General traffic should use `ws-chain`; the local VM subnet should use `virbr-bmtest` when available. In `pri` only, company GitLab at 192.168.150.3 should use `tun0`. See ROUTING.md for caveats.

## Encrypted profile backup

From the repository, on the actual laptop:

```bash
./backup-profiles.sh
```

Enter your sudo password and choose a strong GPG passphrase locally. Never send the passphrase in chat or commit it. The helper reads only the three named persistent NetworkManager profiles by default. If one is not installed, select existing profiles explicitly, e.g.:

```bash
./backup-profiles.sh --profile VS11.65.6 --profile ws-bkk
```

Add individually reviewed external certificate/key files or a company-approved Pritunl profile export using repeatable `--extra /absolute/path/to/file`. NetworkManager profiles may reference external files; check them privately and include any required dependencies. Do not export company credentials unless permitted.

For a recovery archive containing the VM network definition and UFW policy too, if those files exist:

```bash
./backup-profiles.sh \
  --extra /etc/ufw/user.rules \
  --extra /etc/ufw/user6.rules \
  --extra /etc/libvirt/qemu/networks/bytemaker-test.xml
```

The helper streams tar directly into GPG encryption, without a plaintext tar on disk. It writes `profiles.tar.gpg` only after successful encryption. Keep a secure offline copy and remember the passphrase.

Verify the encrypted archive locally without extracting it:

```bash
gpg --decrypt profiles.tar.gpg | tar -tf -
```

### Restore profiles (manual review required)

Decrypt and extract into a new private temporary directory, not directly into the root filesystem:

```bash
umask 077
restore_dir=$(mktemp -d)
set -o pipefail
gpg --decrypt profiles.tar.gpg | tar -xf - -C "$restore_dir"
```

Review the extracted paths. Restore only the needed NetworkManager profile files under `/etc/NetworkManager/system-connections/` with owner root:root and mode 0600, then use `sudo nmcli connection reload`. Restore any referenced certificate files to their original paths. Review firewall and VM configuration individually instead of replacing active system files blindly. Remove the temporary plaintext directory securely when done; retain the encrypted copy. Re-import approved Pritunl profiles through its client and authenticate as appropriate.

## Update this backup

```bash
cp -p ~/.local/bin/vpn-chain ./vpn-chain
bash -n vpn-chain
git add vpn-chain README.md ROUTING.md FIREWALL.md backup-profiles.sh .gitignore
git commit -m "Update VPN chain backup"
git push
```

After generating the encrypted archive, explicitly stage it with `git add profiles.tar.gpg` if company policy permits. Review `git diff --cached --stat` and `git status --short` before pushing. Never force-push this backup repository.

## Validation and limitations

The copied helper includes the tested whole-subnet VM routing change and earlier working company routing. The latest VM routing was tested with VS11.65.6; SHT22 and pri passed offline rule checks but have not been live-tested with this latest change. The DHCP reservation and UFW exception were fixed separately from the script. Profile files and current firewall state require the local privileged backup step; this repository does not contain plaintext credentials.
