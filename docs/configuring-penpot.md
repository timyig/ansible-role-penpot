<!--
SPDX-FileCopyrightText: 2020 Aaron Raimist
SPDX-FileCopyrightText: 2020 Chris van Dijk
SPDX-FileCopyrightText: 2020 Dominik Zajac
SPDX-FileCopyrightText: 2020 Mickaël Cornière
SPDX-FileCopyrightText: 2020-2024 MDAD project contributors
SPDX-FileCopyrightText: 2020-2024 Slavi Pantaleev
SPDX-FileCopyrightText: 2022 François Darveau
SPDX-FileCopyrightText: 2022 Julian Foad
SPDX-FileCopyrightText: 2022 Warren Bailey
SPDX-FileCopyrightText: 2023 Antonis Christofides
SPDX-FileCopyrightText: 2023 Felix Stupp
SPDX-FileCopyrightText: 2023 Julian-Samuel Gebühr
SPDX-FileCopyrightText: 2023 Pierre 'McFly' Marty
SPDX-FileCopyrightText: 2023-2025 MASH project contributors
SPDX-FileCopyrightText: 2024 Thomas Miceli
SPDX-FileCopyrightText: 2024 Tiz
SPDX-FileCopyrightText: 2024 noah
SPDX-FileCopyrightText: 2024-2026 Suguru Hirahara
SPDX-FileCopyrightText: 2026 Timur Yigit

SPDX-License-Identifier: AGPL-3.0-or-later
-->

# Setting up Penpot

This is an [Ansible](https://www.ansible.com/) role which installs [Penpot](https://penpot.app/) to run as three [Docker](https://www.docker.com/) containers (backend, exporter and frontend), each wrapped in a systemd service.

Penpot is an open-source design and prototyping platform for design and code collaboration.

See the project's [documentation](https://help.penpot.app/technical-guide/) to learn what Penpot does and why it might be useful to you.

**Note**: this role has not been run on a real host yet. Open points are called out below where they affect you.

## What the role installs

| Service | Image | Purpose |
| --- | --- | --- |
| `penpot-backend` | `penpotapp/backend` | The API server. It talks to PostgreSQL and Valkey and keeps assets on disk. |
| `penpot-exporter` | `penpotapp/exporter` | Renders exports (PNG, PDF and similar) with a headless browser. It talks to Valkey and to the frontend. |
| `penpot-frontend` | `penpotapp/frontend` | An nginx server which serves the web application and forwards API requests to the backend and the exporter. It is the only service that is exposed, through Traefik labels. |

The service names above use the default `penpot_identifier`. With the MASH playbook they carry the `mash-` prefix, for example `mash-penpot-backend.service`. All three images use the version set with `penpot_version`.

The frontend requires the backend and exporter services, because nginx resolves their names when it starts.

Not supported by this role:

- Penpot's admin console and its MCP server. The role always passes the `disable-admin-console` flag, and it refuses to run if `penpot_flags_custom` contains `enable-admin-console` or `enable-mcp`.
- Hosting under a subpath. `penpot_path_prefix` must stay `/`.
- Storing assets in S3. Assets are kept on disk. S3 settings can be passed through the additional-variables hooks (see [Extending the configuration](#extending-the-configuration)), but the role does not model them.

## Prerequisites

Penpot needs the following services:

- A [PostgreSQL](https://www.postgresql.org/) database. Upstream recommends PostgreSQL 15 or newer. Penpot 2.20.0 has not been verified against PostgreSQL 18, which a new install of the MASH Postgres role provides, nor with a database owner who is not a superuser.
- A [Valkey](https://valkey.io/) (or Redis) data-store. Upstream ships Valkey 8.1; Penpot has not been verified against Valkey 9.2, which the MASH Valkey role installs. Valkey carries notifications and export jobs only, so it holds nothing worth keeping.
- A reverse proxy. The role adds [Traefik](https://traefik.io/) labels to the frontend container and nothing else is exposed.
- Optionally, an SMTP server for emails such as account verification and password recovery.

If you are looking for Ansible roles for them, check out [ansible-role-postgres](https://github.com/mother-of-all-self-hosting/ansible-role-postgres) and [ansible-role-valkey](https://github.com/mother-of-all-self-hosting/ansible-role-valkey), both maintained by the [Mother-of-All-Self-Hosting (MASH)](https://github.com/mother-of-all-self-hosting) team. They are part of the [MASH playbook](https://github.com/mother-of-all-self-hosting/mash-playbook), which is the intended way to use this role.

## Adjusting the playbook configuration

To enable Penpot with this role, add the following configuration to your `vars.yml` file.

**Note**: the path should be something like `inventory/host_vars/mash.example.com/vars.yml` if you use the MASH playbook.

```yaml
########################################################################
#                                                                      #
# penpot                                                               #
#                                                                      #
########################################################################

penpot_enabled: true

penpot_hostname: penpot.example.com

########################################################################
#                                                                      #
# /penpot                                                              #
#                                                                      #
########################################################################
```

The role refuses to run unless these settings are defined: `penpot_hostname`, `penpot_uid`, `penpot_gid`, `penpot_secret_key`, `penpot_database_hostname`, `penpot_database_password` and `penpot_redis_hostname`. The sections below set them. When the role runs inside the MASH playbook, the user and group IDs, the secret key, the exporter's shared key and the Postgres connection are filled in from the playbook, as described in each section.

### Set the hostname

Make sure to replace `penpot.example.com` with your own value. After adjusting the hostname, make sure to adjust your DNS records to point the domain to your server.

The hostname is used for both the public address of Penpot (`penpot_public_uri`, which is `https://` followed by the hostname) and the Traefik router. The scheme comes from `penpot_scheme`, which defaults to `https`.

### Set the user and group IDs

The three containers run as the user and group given with `penpot_uid` and `penpot_gid`. The MASH playbook sets them to its own user and group. Without it, set them yourself:

```yaml
penpot_uid: 1000
penpot_gid: 1000
```

The upstream images are built for the user and group 1001, and running them as other IDs has not been verified yet. In particular, the exporter runs a headless browser, which may expect a home directory. If a container does not start, check its logs with `journalctl -fu mash-penpot-exporter` and similar.

### Set a secret key

Penpot 2.20.0 and newer refuses to start without a secret key, which it uses to sign sessions and tokens. Generate a random string, for example with `pwgen -s 64 1`, and add the following configuration to your `vars.yml` file:

```yaml
penpot_secret_key: YOUR_SECRET_KEY_HERE
```

The role rejects the placeholder `change-this-insecure-key` from the upstream compose file. With the MASH playbook the key is derived from `mash_playbook_generic_secret_key` and you do not need to set it.

Changing the secret key later invalidates existing sessions and tokens, so keep it in your backup.

Upstream advises giving the exporter a separate service key instead of the master key. If you set `penpot_exporter_shared_key`, the exporter receives it and no longer receives the secret key. The MASH playbook derives it as well. Leave it empty if you do not want it; the role then gives the exporter the secret key. Exports with only the shared key in the exporter have not been verified yet.

### Configure PostgreSQL

Penpot needs a PostgreSQL database. The role does not create it by itself. The default database name and user are both `penpot`.

If you use the MASH playbook with the Postgres role enabled, the database and its user are created for you and the connection settings are filled in. Add the following to your `vars.yml` file:

```yaml
postgres_enabled: true
```

The backend is connected to the container network of the Postgres service and starts after it.

If you use another PostgreSQL server, create the database and user yourself, and set the connection:

```yaml
penpot_database_hostname: YOUR_POSTGRES_SERVER_HOSTNAME_HERE
penpot_database_port: 5432
penpot_database_name: penpot
penpot_database_username: penpot
penpot_database_password: YOUR_DATABASE_PASSWORD_HERE
```

Make sure the backend container can reach the server. If it runs as a container on the same host, connect the backend to its network with `penpot_backend_container_additional_networks_custom` and make the backend start after it with `penpot_backend_systemd_required_services_list_custom`, in the same way as for Valkey below. The migrations of Penpot 2.20 create their own tables and need no PostgreSQL extension.

### Configure Valkey

Both the backend and the exporter connect to Valkey, so both containers need to be joined to its container network and to start after its service. This is why every setting below is given twice.

In the MASH playbook, no component connects to Valkey for you. If Penpot is the only service on your server which requires Valkey, it is fine to set up a single shared instance. **If other services use Valkey too, install a dedicated instance for Penpot instead**, because sharing an instance has security concerns and can cause data conflicts. Refer to the documentation of the MASH playbook for details about Valkey.

#### Setting up a shared Valkey instance

To install the single instance and hook Penpot to it, add the following configuration to `inventory/host_vars/mash.example.com/vars.yml`:

```yaml
valkey_enabled: true

penpot_redis_hostname: "{{ valkey_identifier }}"

# Connect both services to the container network of the shared Valkey instance
penpot_backend_container_additional_networks_custom:
  - "{{ valkey_container_network }}"
penpot_exporter_container_additional_networks_custom:
  - "{{ valkey_container_network }}"

# Make both services start after the shared Valkey service (mash-valkey.service)
penpot_backend_systemd_required_services_list_custom:
  - "{{ valkey_identifier }}.service"
penpot_exporter_systemd_required_services_list_custom:
  - "{{ valkey_identifier }}.service"
```

Running the installation command will create the shared Valkey instance named `mash-valkey`.

#### Setting up a dedicated Valkey instance

To create a dedicated instance for Penpot, follow the same steps as for other MASH components: add a supplementary host to your `inventory/hosts` file, give it its own `vars.yml` with the service name prefix `mash-penpot-` (`mash_playbook_service_identifier_prefix: 'mash-penpot-'` and `mash_playbook_service_base_directory_name_prefix: 'penpot-'`) and `valkey_enabled: true`, and point Penpot to it in the `vars.yml` of the main host. Refer to the [documentation about running multiple instances](https://github.com/mother-of-all-self-hosting/mash-playbook/blob/main/docs/running-multiple-instances.md) and the Funkwhale component's README of the MASH playbook for the full procedure. The Penpot part of the main `vars.yml` file is:

```yaml
# Point Penpot to its dedicated Valkey instance
penpot_redis_hostname: mash-penpot-valkey

# Connect both services to the container network of the dedicated Valkey instance
penpot_backend_container_additional_networks_custom:
  - "mash-penpot-valkey"
penpot_exporter_container_additional_networks_custom:
  - "mash-penpot-valkey"

# Make both services start after the dedicated Valkey service
penpot_backend_systemd_required_services_list_custom:
  - "mash-penpot-valkey.service"
penpot_exporter_systemd_required_services_list_custom:
  - "mash-penpot-valkey.service"
```

Install the supplementary host (`mash.example.com-penpot-deps`) first, then the main host.

#### Limiting the memory of Valkey

Upstream's compose file starts its Valkey with `--maxmemory 128mb --maxmemory-policy volatile-lfu`, which keeps the notification and export data from growing without bound. The Valkey role of the MASH playbook accepts extra command-line arguments for its process. To use the same limit, add the following to the `vars.yml` file of the host which runs Valkey (the supplementary host, for a dedicated instance):

```yaml
valkey_process_extra_arguments_custom:
  - "--maxmemory 128mb"
  - "--maxmemory-policy volatile-lfu"
```

On a shared Valkey instance these arguments apply to every service that uses it, and the eviction policy can remove their keys as well as Penpot's, so set them only if that suits all of those services, or use a dedicated instance.

Passing the limit this way, and Penpot's behavior with it, have not been verified yet.

#### Using a password-protected or non-default Valkey

If your Valkey server requires a password, or listens on another port or database, set `penpot_redis_password`, `penpot_redis_port` (default `6379`) and `penpot_redis_database` (default `0`). The role builds `penpot_redis_uri` from these and the hostname.

### Configure single sign-on with OpenID Connect (optional)

Penpot can authenticate users with an OpenID Connect (OIDC) provider such as Pocket ID, Authentik or Keycloak. The backend registers the provider once, when it starts.

First, create a client at your provider with these settings:

- The redirect (callback) URL is `https://penpot.example.com/api/auth/oidc/callback`, that is, the public URI of Penpot followed by `/api/auth/oidc/callback`.
- Penpot 2.20.0 sends no PKCE parameters, so the client must not require PKCE.
- Penpot requests the scopes `openid profile email` by default. Set `penpot_oidc_scopes` to a list of scopes to request others.

Then add the following configuration to your `vars.yml` file:

```yaml
penpot_oidc_enabled: true
penpot_oidc_name: Pocket ID
penpot_oidc_client_id: YOUR_CLIENT_ID_HERE
penpot_oidc_client_secret: YOUR_CLIENT_SECRET_HERE
penpot_oidc_base_uri: https://id.example.com/
```

`penpot_oidc_name` is optional. It is the label of the login button.

The role requires the client ID, the client secret and `penpot_oidc_base_uri`. Penpot 2.20.0 does not set up the provider without a base URI, even when all endpoint URIs are given. The base URI is your provider's issuer URL, and it must end with a slash (`/`): Penpot resolves `.well-known/openid-configuration` relative to it, so an issuer with a path, such as `https://id.example.com/realms/example/`, loses its last segment without the slash. The role rejects a base URI without a trailing slash.

With the base URI alone, the backend discovers the endpoints from the provider's `.well-known/openid-configuration` document when it starts. **If discovery fails at that moment (the provider is down or unreachable), the backend only logs "unable to initialize auth provider" and OIDC stays off until the backend is restarted.** Setting all three of `penpot_oidc_auth_uri`, `penpot_oidc_token_uri` and `penpot_oidc_user_uri` in addition to the base URI skips discovery, so Penpot starts with OIDC no matter whether the provider is reachable:

```yaml
penpot_oidc_auth_uri: https://id.example.com/authorize
penpot_oidc_token_uri: https://id.example.com/api/oidc/token
penpot_oidc_user_uri: https://id.example.com/api/oidc/userinfo
penpot_oidc_jwks_uri: https://id.example.com/.well-known/jwks.json
```

The role always passes `PENPOT_OIDC_BASE_URI` to the backend when OIDC is enabled, and passes each endpoint only when it is set. Take the actual endpoint URLs from your provider's discovery document.

Set `penpot_oidc_registration_enabled: true` (it adds the `enable-oidc-registration` flag) to let new users register through OIDC. If you want OIDC to be the only way to log in, also set `penpot_login_with_password_enabled: false`, and consider setting `penpot_registration_enabled: false`.

Some providers report the `email_verified` claim as false unless it is set per user (Pocket ID does this by default). If sign-in fails, check that claim for the user at your provider.

#### Allowing an OIDC provider on a private network

The backend refuses to contact hosts which resolve to private address ranges (including the carrier-grade NAT range `100.64.0.0/10`). This applies to discovery and to the JWKS, token and user info requests. If your provider is on a private network, for example another container or a host with a private or Tailscale address, Penpot cannot reach it and OIDC fails.

To allow it, list the provider's host name in `penpot_ssrf_allowed_hosts_custom`:

```yaml
penpot_ssrf_allowed_hosts_custom:
  - id.example.com
```

Entries must be lower-case host names, without scheme, port, slash or space. The role rejects anything else.

**Warning**: this switches Penpot's protection against server-side request forgery (SSRF) off for the listed hosts. The role never fills this list in by itself, not even for the OIDC provider. List only the hosts you trust, and nothing more.

### Configure the mailer (optional)

Penpot sends emails for account verification and password recovery. Without an SMTP server these features do not work, and with the default `penpot_email_verification_enabled` (which follows `penpot_smtp_enabled`) email verification stays off.

To use an SMTP server, add the following configuration to your `vars.yml` file:

```yaml
penpot_smtp_enabled: true
penpot_smtp_host: smtp.example.com
penpot_smtp_port: 587
penpot_smtp_username: YOUR_SMTP_USERNAME_HERE
penpot_smtp_password: YOUR_SMTP_PASSWORD_HERE
penpot_smtp_tls: true
penpot_smtp_ssl: false
penpot_smtp_default_from: penpot@example.com
```

`penpot_smtp_host` and `penpot_smtp_default_from` are required. `penpot_smtp_default_reply_to` follows the sender address unless you set it. The username and password are passed only when set, so a relay which does not require authentication works with both left empty. Use `penpot_smtp_ssl: true` and `penpot_smtp_tls: false` for a port which expects a TLS connection from the start (usually 465).

The role does not connect Penpot to the exim-relay service of the MASH playbook automatically. If you want to use it, set the host, port and networks yourself. Wiring Penpot to a mailer has not been verified yet.

Once your users have registered, consider setting `penpot_registration_enabled: false`, because a public instance with open registration lets anyone sign up.

### Telemetry

Penpot's telemetry is off by default. The role turns it off in two ways: `penpot_telemetry_enabled` (default `false`) sets the `PENPOT_TELEMETRY_ENABLED` variable, and the matching `disable-telemetry` flag is added to `PENPOT_FLAGS`. Upstream's compose file sets the variable to `true`, but the flag wins over the variable, so the result does not depend on the variable.

**Caveat**: even with telemetry off, a Penpot job still sends the email addresses of users who opted into the newsletter. The tick boxes for the newsletter appear in the onboarding dialogs the first time a user logs in. To remove the prompt, add the `disable-onboarding` flag:

```yaml
penpot_flags_custom:
  - disable-onboarding
```

This also disables the other onboarding dialogs.

### Set the flags

Penpot is configured with feature flags in `PENPOT_FLAGS`. The role models the flags it depends on as variables, and sends the same list to all three containers:

| Variable | Default | Flag |
| --- | --- | --- |
| `penpot_registration_enabled` | `true` | `enable-registration` or `disable-registration` |
| `penpot_login_with_password_enabled` | `true` | `enable-login-with-password` or `disable-login-with-password` |
| `penpot_email_verification_enabled` | follows `penpot_smtp_enabled` | `enable-email-verification` or `disable-email-verification` |
| `penpot_secure_session_cookies_enabled` | `true` when `penpot_scheme` is `https` | `enable-secure-session-cookies` or `disable-secure-session-cookies` |
| `penpot_telemetry_enabled` | `false` | `enable-telemetry` or `disable-telemetry` |
| `penpot_prepl_server_enabled` | `false` | `enable-prepl-server` |

The flags `enable-smtp`, `enable-login-with-oidc` and `enable-oidc-registration` follow `penpot_smtp_enabled`, `penpot_oidc_enabled` and `penpot_oidc_registration_enabled`. Any other flag goes into `penpot_flags_custom`, a list of flag names. See the [configuration guide](https://help.penpot.app/technical-guide/configuration/) of Penpot for the list.

A flag must not appear both enabled and disabled, for example `enable-registration` together with `disable-registration`: Penpot's backend and exporter do not apply the flags in list order, so which of the two wins is undefined. The role rejects such a pair. To change a flag the role manages, set its variable from the table above instead of adding the opposite flag to `penpot_flags_custom`.

### Memory tuning

By default, nothing limits the memory of the three containers.

- **Backend**: it runs on a JVM, which sizes its heap from the memory it sees. On a small server, or in a container with a memory limit, set the heap explicitly with `penpot_backend_java_opts`, for example `-Xmx1g`. The role passes the value as `JAVA_OPTS`, and upstream's start script appends it to its own options.
- **Frontend**: nginx sizes its workers itself (the image uses the CPUs the container can use, or one worker per CPU of the host) and allows 65535 connections per worker, and each worker reserves memory for its connections at start. Set `penpot_frontend_http_server_worker_processes` (a positive number or `auto`) and `penpot_frontend_http_server_worker_connections` (a positive number) to lower them. When they are empty, the image's defaults apply.
- **Container limit**: add a limit to any of the services with its extra-arguments list, for example:

  ```yaml
  penpot_backend_container_extra_arguments_custom:
    - "--memory=2g"
  penpot_exporter_container_extra_arguments_custom:
    - "--memory=1g"
  ```

  Choose a limit above the heap size you set, since the JVM needs memory outside the heap. The exporter runs a headless browser, so give it enough memory for large exports.

The exporter's own limits (such as `PENPOT_EXPORTER_MAX_CONCURRENT_JOBS`) go through `penpot_exporter_environment_variables_additional_variables`.

### Security headers

The role adds no response headers at the Traefik level by default: the `penpot_frontend_container_labels_traefik_additional_response_headers_auto` dictionary is empty. Penpot's frontend sets its own headers:

- It always sends `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy` and `X-Frame-Options`.
- It sends a `Content-Security-Policy`, which is **report-only** by default: browsers report violations to the developer console and block nothing. `PENPOT_CSP_MODE` can be `report-only`, `enforce` or `disabled`. Upstream keeps enforcing opt-in because the plugin runtime needs `eval`.
- It sends `Strict-Transport-Security` (`max-age=31536000`) on its own when the public URI uses `https`, which is the default.

Upstream variables tune them: `PENPOT_CSP_MODE`, `PENPOT_CSP_POLICY`, `PENPOT_CSP_REPORT_URI`, `PENPOT_CSP_SCRIPT_SRC_EXTRA` (and the matching `_STYLE_SRC_EXTRA`, `_IMG_SRC_EXTRA`, `_FONT_SRC_EXTRA`, `_CONNECT_SRC_EXTRA` and `_FRAME_SRC_EXTRA`) and `PENPOT_HSTS_VALUE`. They are read by the frontend container, so pass them through `penpot_frontend_environment_variables_additional_variables`:

```yaml
penpot_frontend_environment_variables_additional_variables: |
  PENPOT_HSTS_VALUE=max-age=63072000
```

See the "Security headers" section of Penpot's configuration guide for details. If you also set headers in Traefik, they are added to the ones above. Headers set in both places can conflict, for example two `Content-Security-Policy` headers make the browser apply both. To add headers at Traefik, use the `_custom` dictionaries `penpot_frontend_container_labels_traefik_additional_response_headers_custom` and `penpot_frontend_container_labels_traefik_additional_request_headers_custom`.

### Extending the configuration

There are some additional things you may wish to configure about the service.

Take a look at:

- [`defaults/main.yml`](../defaults/main.yml) for the variables that you can customize via your `vars.yml` file, such as the container images, networks, extra arguments, systemd dependencies and Traefik settings of each service.
- `penpot_backend_environment_variables_additional_variables`, `penpot_exporter_environment_variables_additional_variables` and `penpot_frontend_environment_variables_additional_variables` to set environment variables that have no variable of their own. They are lines of `NAME=value` added to the environment file of the service.

Do not use the additional-variables hooks for settings the role already sets: `PENPOT_FLAGS`, `PENPOT_PUBLIC_URI`, `PENPOT_SECRET_KEY`, `PENPOT_EXPORTER_SHARED_KEY`, the database and Valkey connection, the object storage backend and directory, the OIDC and SMTP settings, `PENPOT_SSRF_ALLOWED_HOSTS`, `PENPOT_BACKEND_URI` and `PENPOT_EXPORTER_URI`. Use the role's variables for them.

Refer to [the configuration guide](https://help.penpot.app/technical-guide/configuration/) of Penpot for the complete list of its options, including S3 storage for assets. `penpot_http_server_max_body_size` (350 MiB by default) sets the upload limit of the backend and of the frontend's nginx. `penpot_http_server_max_multipart_body_size` (also 350 MiB) is passed to the backend only for parity with upstream's compose file: the Penpot 2.20.0 backend does not read it.

## Installing

After configuring the playbook, run the installation command of your playbook as below:

```sh
ansible-playbook -i inventory/hosts setup.yml --tags=setup-all,start
```

If you use the MASH playbook, the shortcut commands with the [`just` program](https://github.com/mother-of-all-self-hosting/mash-playbook/blob/main/docs/just.md) are also available: `just install-all` or `just setup-all`.

The role does not start or restart the services itself; the service manager of the MASH playbook does it. If you run the role in another way, start `penpot-backend`, `penpot-exporter` and `penpot-frontend` yourself, in that order.

If you decided to install a dedicated Valkey instance, run the installation command for the supplementary host first.

## Usage

After running the command for installation, Penpot becomes available at the URL specified with `penpot_hostname`, such as `https://penpot.example.com`.

Open it with a web browser and register the first user, or sign in with your OIDC provider. If `penpot_registration_enabled` is `true`, anyone who reaches the instance can register.

## Backup

Back up the following:

- The Penpot database in PostgreSQL. A dump of the `penpot` database is enough.
- The assets directory, `assets` inside the base path of the role (`/mash/penpot/assets` with the MASH playbook), which holds uploaded files, fonts and exported media.
- The secret key and the exporter's shared key (`penpot_secret_key`, `penpot_exporter_shared_key`). With the MASH playbook they come from `mash_playbook_generic_secret_key`, so keep that in your backup.

Valkey holds nothing worth keeping. The database is not part of the base path, so dump it separately.

## Upgrading

Penpot migrates its database when the backend starts. Migrations are not reversible, so a version change cannot be rolled back by going back to the old image.

Before each version change:

1. Take a database dump and a copy of the assets directory.
2. Read the release notes of the target version.
3. Move one minor version at a time (for example from 2.18 to 2.19 and then 2.20), and not several at once. Upstream strongly recommends small increments rather than updating between two distant versions; one minor version at a time is this role's advice.

The version is set with `penpot_version` (default `2.20.0`), which all three images follow. If you use the MASH playbook, update the playbook and the role as usual, which changes the default. To pin a version, set `penpot_version` in your `vars.yml` file. Then run the installation command again.

Do not use tags for individual images unless you have a reason to: Penpot releases the three images together and expects them to be on the same version. The variables `penpot_backend_container_image_tag`, `penpot_exporter_container_image_tag` and `penpot_frontend_container_image_tag` exist for that case.

## Uninstalling

To uninstall Penpot, set `penpot_enabled: false` and run the setup command with the `setup-all` tag. This removes the three services, the container network, and the environment and labels files. **It keeps the assets directory and the database.** Delete them by hand if you do not need them anymore.
