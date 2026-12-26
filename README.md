<!--
SPDX-FileCopyrightText: 2023 Julian-Samuel Gebühr
SPDX-FileCopyrightText: 2023 Slavi Pantaleev
SPDX-FileCopyrightText: 2025, 2026 Suguru Hirahara
SPDX-FileCopyrightText: 2026 Timur Yigit

SPDX-License-Identifier: AGPL-3.0-or-later
-->

# Penpot Ansible role

This is an [Ansible](https://www.ansible.com/) role which installs [Penpot](https://penpot.app/), an open-source design and prototyping platform, to run as three [Docker](https://www.docker.com/) containers (backend, exporter and frontend), each wrapped in a systemd service.

The role is written for the [Mother-of-All-Self-Hosting (MASH) Ansible playbook](https://github.com/mother-of-all-self-hosting/mash-playbook), whose conventions it follows. It is adapted from the MASH roles for Funkwhale and reitti. It has not been run on a real host yet.

Penpot needs a PostgreSQL database and a Valkey data-store, which come from their own roles. The role adds Traefik labels to the frontend container, supports OpenID Connect sign-in and SMTP, and keeps uploaded assets on disk. It does not run Penpot's admin console or MCP server, and it does not support hosting under a subpath.

See [`docs/configuring-penpot.md`](docs/configuring-penpot.md) for how to set it up, including the database, Valkey, OpenID Connect, memory tuning, backups and upgrades.

## Uninstalling

Set `penpot_enabled: false` and run the setup tag of your playbook. The three services, the container network and the environment and labels files are removed. The assets directory and the database are kept.

## Development

Please refer to [this page](https://github.com/mother-of-all-self-hosting/mash-playbook/blob/main/docs/developer-documentation.md) on the MASH playbook for general guidelines about development.

### Tests

The dev container has no Docker, so the tests run offline. `tests/verify.yml` checks the variables and templates of the role and, through `tests/reject.yml`, that invalid settings are refused. It says nothing about whether Penpot starts. `tests/mash-component/penpot/` holds the MASH component files for Penpot, which MASH does not ship yet, and `tests/mash-wiring.yml` is a check of how they wire the role. Run the offline test from the role directory with:

```sh
ansible-playbook -i localhost, tests/verify.yml
```

### pre-commit

You can optionally install a Git pre-commit hook (via [mise](https://mise.jdx.dev/) + [prek](https://prek.j178.dev/)) that runs formatting and linting checks before each commit. See [`.pre-commit-config.yaml`](./.pre-commit-config.yaml) for which hooks are to be executed.

To install the hook, run the [`just`](https://github.com/casey/just) command below:

```sh
just prek-install-git-pre-commit-hook
```

### Releases

Tags are created on the GitHub workflow by [`.github/workflows/autotag.yml`](.github/workflows/autotag.yml), which runs on every push to `main` and asks [`bin/compute-next-tag.sh`](bin/compute-next-tag.sh) what the commit should be released as. The script reads `penpot_version` from `defaults/main.yml`. While no tag `v<version>-<n>` exists for that version, it answers `v<version>-0` whatever the commit touches, so the first commit pushed to `main` for a version, including the very first one of the repository, is released. Once such a tag exists, it answers the next number only if something under `defaults/`, `meta/`, `tasks/` or `templates/` has changed since the highest tag of that version, and nothing otherwise: a commit that only touches documentation, tests or CI is then not released.

[`bin/test-compute-next-tag.sh`](bin/test-compute-next-tag.sh) exercises that script against throwaway repositories, and runs as a prek hook.

## License

This role is licensed under AGPL-3.0-or-later. Penpot itself is licensed under MPL-2.0; this role only names its images and variables.
