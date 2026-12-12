# PrAImate Server with Cloudflare Tunnel

PrAImate runs in headless mode and listens on `127.0.0.1:8844`. Cloudflared shares its network namespace and forwards tunnel traffic to that port. Cloudflare terminates HTTPS. The deployment publishes no host ports.

In Cloudflare Zero Trust, create a remotely managed tunnel and add a public hostname that points to `http://127.0.0.1:8844`. Save the connector token for the secret setup below. Set `PRAIMATE_REMOTE_ORIGINS` to the corresponding HTTPS origin, with no path or trailing slash. [PrAImate Server documentation](https://github.com/sPROFFEs/PrAImate/blob/v1.3.16/docs/REMOTE-SERVER.md)

## Build the image and choose CLI tools

The Dockerfile installs the official Server edition for Linux amd64 or arm64 and verifies the archive's SHA-256 checksum before extracting it. `PRAIMATE_VERSION` accepts a version such as `1.3.16` or its tag `v1.3.16`. It also accepts older `server-v…` tags that publish the server archive and its checksum in the same format. [PrAImate releases](https://github.com/sPROFFEs/PrAImate/releases)

```bash
podman build -t localhost/praimate-server:local \
  --build-arg PRAIMATE_VERSION=1.3.16 .
```

The example release includes `praimate-cli` and `praimate-code`. To add external CLI tools, set `PRAIMATE_CLI_PACKAGES` to a space-separated list of npm packages. The build installs Node.js and npm when the list contains packages. This example adds specific versions of Codex and OpenCode. You can also pass a single package.

```bash
podman build -t localhost/praimate-server:local \
  --build-arg PRAIMATE_VERSION=1.3.16 \
  --build-arg 'PRAIMATE_CLI_PACKAGES=@openai/codex@0.80.0 opencode-ai@1.1.1' .
```

Configure authentication for each CLI at runtime. The container user's home directory is `/data/home`. It persists alongside the PrAImate profile at `/data/profile`. Projects are mounted at `/workspace`.

## Deploy with Podman Quadlet

Use rootless Podman with a systemd user manager and cgroups v2. These examples were prepared with Podman 6.2. Run the build and installation commands under the same account. [Quadlet documentation](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html)

From this directory, install the units and create the configuration and persistent directories.

```bash
deploy_dir="$HOME/.local/share/praimate-deploy"
quadlet_dir="${XDG_CONFIG_HOME:-$HOME/.config}/containers/systemd"
install -d -m 700 "$deploy_dir" "$deploy_dir/data" "$deploy_dir/workspace"
mkdir -p "$quadlet_dir"
install -m 600 .env.example "$deploy_dir/.env"
install -m 644 quadlets/*.pod quadlets/*.container "$quadlet_dir/"
```

Edit `$deploy_dir/.env` and set the public origin. For a new database, set `PRAIMATE_INITIALIZE_DB=1`. To generate the first pairing code, also set `PRAIMATE_PAIR=1`. Use `PRAIMATE_INITIALIZE_DB=0` if you already have a profile.

Create the secrets directory. Save the database password in `secrets/db_password` and the connector token in `secrets/cf_token`. Each file should contain only its corresponding value.

```bash
mkdir -p -m 700 secrets
```

Once both files exist, import the secrets and start the services.

```bash
chmod 600 secrets/db_password secrets/cf_token
podman secret create praimate-db-password secrets/db_password
podman secret create praimate-cf-token secrets/cf_token
systemctl --user daemon-reload
systemctl --user start praimate-server.service praimate-cloudflared.service
journalctl --user -u praimate-server.service -u praimate-cloudflared.service -f
```

Open the public HTTPS address and enter the eight-digit code from the journal. The code can be used once and expires after five minutes. After pairing, set `PRAIMATE_INITIALIZE_DB=0` and `PRAIMATE_PAIR=0` in `$deploy_dir/.env` and run `systemctl --user restart praimate-server.service`. The pod keeps the shared network namespace while PrAImate restarts.

The units start with the systemd user manager. To start them at host boot and keep them running after logout, run `loginctl enable-linger "$USER"` if your account has permission. To apply a new version or change the CLI tools, rebuild the image with the same tag and restart `praimate-server.service`.

## Deploy with Docker Compose

Copy `.env.example` to `.env` and set the public origin. You can set `PRAIMATE_VERSION` and `PRAIMATE_CLI_PACKAGES` in this file so Compose passes them to the Dockerfile. If the data directory already exists, keep its ownership, profile, and database password.

```bash
cp .env.example .env
mkdir -p data workspace secrets
```

Prepare `secrets/db_password` and `secrets/cf_token` as described in the Quadlet setup. For a standard Docker installation, set `PRAIMATE_UID` and `PRAIMATE_GID` in `.env` to the output of `id -u` and `id -g` for the account that owns both directories and both secret files. The server needs write access to `data` and `workspace`. Each container needs read access to its secret file with permissions `0600`.

```bash
chmod 600 .env secrets/db_password secrets/cf_token
# New database and first pairing
PRAIMATE_INITIALIZE_DB=1 PRAIMATE_PAIR=1 docker compose up -d --build
docker compose logs -f praimate-server
```

Omit `PRAIMATE_INITIALIZE_DB=1` when opening an existing profile. After pairing in the browser, recreate both containers so the connector joins the new server's network namespace.

```bash
docker compose up -d --force-recreate
```
