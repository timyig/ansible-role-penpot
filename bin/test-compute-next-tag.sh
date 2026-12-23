#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Slavi Pantaleev
# SPDX-FileCopyrightText: 2026 Timur Yigit
#
# SPDX-License-Identifier: AGPL-3.0-or-later

# Exercises bin/compute-next-tag.sh against throwaway git repositories.
#
# Usage: bin/test-compute-next-tag.sh
#
# Every scenario creates a repository in a temporary directory, gives it role
# files and a release history, and then replays a series of merges through the
# real script, tagging as it goes just like the autotag workflow does. This
# repository is never touched and no network access is needed.

set -euo pipefail

script_under_test="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/compute-next-tag.sh"

failures=0
workdir=''

cleanup() {
	cd /
	if [ -n "$workdir" ]; then
		rm -rf "$workdir"
		workdir=''
	fi
}

trap cleanup EXIT

# The fixture mirrors the shape of the real defaults/main.yml rather than just
# the one line the script cares about. Penpot runs as three containers off
# three images, and each of them carries its own image tag variable defined in
# terms of `penpot_version`. A script that took the wrong line (the first
# `penpot_` variable, or any line mentioning `penpot_version`) would fail these
# scenarios by reading `{{ penpot_version }}` as if it were a version number.
write_defaults() {
	local version="$1"

	cat > defaults/main.yml <<-EOF
		penpot_identifier: penpot
		penpot_base_path: "/{{ penpot_identifier }}"

		# renovate: datasource=docker depName=penpotapp/backend
		penpot_version: $version

		penpot_backend_container_image_tag: "{{ penpot_version }}"
		penpot_exporter_container_image_tag: "{{ penpot_version }}"
		penpot_frontend_container_image_tag: "{{ penpot_version }}"
	EOF
}

# Starts a scenario with a repository at Penpot 2.20.0 which has already
# seen two releases of it (v2.20.0-0 and v2.20.0-1).
scenario() {
	echo "$1"

	cleanup
	workdir="$(mktemp -d)"

	mkdir -p "$workdir/bin" "$workdir/defaults" "$workdir/meta" "$workdir/tasks" "$workdir/templates"
	cp "$script_under_test" "$workdir/bin/"
	cd "$workdir"

	git init -q -b main .
	git config user.email 'test@example.com'
	git config user.name 'Test'
	git config commit.gpgsign false

	write_defaults 2.20.0
	printf 'placeholder\n' > meta/main.yml
	printf 'placeholder\n' > tasks/main.yml
	printf 'placeholder\n' > templates/env_backend.j2
	printf 'placeholder\n' > README.md
	mkdir -p tests
	printf 'placeholder\n' > tests/verify.yml

	git add -A
	git commit -qm 'Initial commit'

	local release_number
	for release_number in 0 1; do
		git tag "v2.20.0-$release_number"
	done
}

# Applies a change, commits it, and tags whatever the script says it should be.
# Prints the tag, or nothing when the script decided against a release.
merge() {
	local change="$1" tag

	eval "$change"
	git add -A
	git commit -qm 'Merge'

	tag="$(bin/compute-next-tag.sh 2>/dev/null)"

	if [ -n "$tag" ]; then
		git tag "$tag"
	fi

	printf '%s' "$tag"
}

expect() {
	local description="$1" expected="$2" actual="$3"

	if [ "$actual" = "$expected" ]; then
		printf '  ok   | %s -> %s\n' "$description" "${actual:-no release}"
	else
		printf '  FAIL | %s -> expected %s, got %s\n' "$description" "${expected:-no release}" "${actual:-no release}"
		failures=$((failures + 1))
	fi
}

bump_version='write_defaults 2.20.1'
bump_major='write_defaults 3.0.9'
revert_version='write_defaults 2.20.0'
edit_task="printf 'a task\n' >> tasks/main.yml"
edit_template="printf 'a line\n' >> templates/env_backend.j2"
edit_meta="printf 'a line\n' >> meta/main.yml"
edit_readme="printf 'documentation\n' >> README.md"
edit_tests="printf 'a probe\n' >> tests/verify.yml"
edit_script="printf '# a comment\n' >> bin/compute-next-tag.sh"

# The two merge orders below apply the same updates and must each end up with
# every update released exactly once, whichever order they arrive in.

scenario 'A version bump merged before other role changes'
expect 'version bump' v2.20.1-0 "$(merge "$bump_version")"
expect 'task edit'    v2.20.1-1 "$(merge "$edit_task")"
expect 'template'     v2.20.1-2 "$(merge "$edit_template")"

scenario 'A version bump merged after other role changes'
expect 'task edit'    v2.20.0-2 "$(merge "$edit_task")"
expect 'version bump' v2.20.1-0 "$(merge "$bump_version")"

scenario 'A major version bump'
expect 'major bump' v3.0.9-0 "$(merge "$bump_major")"
expect 'meta edit'  v3.0.9-1 "$(merge "$edit_meta")"

scenario 'Commits that do not affect the role'
expect 'README'    ''        "$(merge "$edit_readme")"
expect 'a script'  ''        "$(merge "$edit_script")"
expect 'a test file' '' "$(merge "$edit_tests")"
expect 'a task'    v2.20.0-2  "$(merge "$edit_task")"

scenario 'Release numbers past 9'
for release_number in 2 3 4 5 6 7 8 9 10; do
	git tag "v2.20.0-$release_number"
done
expect 'a task' v2.20.0-11 "$(merge "$edit_task")"

scenario 'Reverting to an already released version'
merge "$bump_version" > /dev/null
# The role is now identical to what v2.20.0-1 already published, so there is
# nothing new to release.
expect 'a revert' '' "$(merge "$revert_version")"

scenario 'Reverting to an already released version, with a change'
merge "$bump_version" > /dev/null
expect 'a revert' v2.20.0-2 "$(merge "$revert_version && $edit_task")"

if [ "$failures" -gt 0 ]; then
	echo >&2 "$failures scenario(s) behaved unexpectedly"
	exit 1
fi

echo 'All scenarios behaved as expected'
