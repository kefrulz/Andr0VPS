# Networking

## Primary Goal

The device must be administrable headlessly.

## Preferred Order

1. Wi-Fi with known SSID and PSK
2. USB-C Ethernet adapter
3. optional USB gadget networking if the kernel exposes it cleanly

## Wi-Fi

Recommended stack:

- `wpa_supplicant`
- `systemd-networkd`
- `systemd-resolved`

This is lighter than a full mobile UI stack and works well for a server-first target.

## Wired Networking

USB-C Ethernet dongles are often the cleanest recovery path when Wi-Fi is unstable.

Use DHCP first.

Benefits:

- easier log collection
- fewer radio variables
- easier initial SSH setup

## USB Gadget Networking

Treat gadget networking as useful but not guaranteed.

Nearby S10-family postmarketOS support reports working USB networking, which is encouraging, but `beyond0lte` still needs direct validation.

## Headless Requirements

Before you call the system usable, verify:

- interface gets carrier or association
- IP address is assigned
- default route appears
- DNS works
- `sshd` listens on `0.0.0.0:22` or the intended interfaces

## Firewall Guidance

Default stance:

- allow inbound SSH
- allow inbound Portainer only on trusted networks
- allow container bridge forwarding only when Docker is enabled

Because nearby family kernels expose `iptables`-style features more clearly than `nftables`, this repo is conservative about modern netfilter assumptions.

