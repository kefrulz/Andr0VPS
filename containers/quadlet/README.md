# Quadlet Note

The default runtime in this repo is Docker, so the compose files are the primary deployment artifacts.

This quadlet file exists for Tier 2 testing when you want to validate Podman on `beyond0lte` without changing the repo's Docker-first recommendation.

Install with:

1. copy `hello-http.container` into `/etc/containers/systemd/`
2. run `systemctl daemon-reload`
3. run `systemctl enable --now hello-http.service`

