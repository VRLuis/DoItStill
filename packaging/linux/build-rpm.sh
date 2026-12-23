#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
bundle_dir="$project_root/build/linux/x64/release/bundle"

if [[ ! -f /etc/fedora-release ]]; then
  printf 'Build the RPM on Fedora Linux.\n' >&2
  exit 1
fi

if [[ "$(uname -m)" != "x86_64" ]]; then
  printf 'The current Flutter bundle and RPM spec target x86_64.\n' >&2
  exit 1
fi

if ! command -v rpmbuild >/dev/null 2>&1; then
  printf 'rpmbuild is required; install it with: sudo dnf install rpm-build\n' >&2
  exit 1
fi

if [[ ! -x "$bundle_dir/do_it_still" ]]; then
  printf 'Release bundle not found. Run: flutter build linux --release\n' >&2
  exit 1
fi

pubspec_version="$(sed -n 's/^version:[[:space:]]*//p' "$project_root/pubspec.yaml")"
version="${pubspec_version%%+*}"
version="${version//-/~}"
build_number=1
if [[ "$pubspec_version" == *+* ]]; then
  build_number="${pubspec_version##*+}"
fi

if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(~[A-Za-z0-9._]+)?$ ]]; then
  printf 'Unsupported package version in pubspec.yaml: %s\n' "$pubspec_version" >&2
  exit 1
fi

if [[ ! "$build_number" =~ ^[0-9]+$ ]]; then
  printf 'Expected a numeric build number after + in pubspec.yaml: %s\n' "$pubspec_version" >&2
  exit 1
fi

mkdir -p "$project_root/build"
work_dir="$(mktemp -d "$project_root/build/rpm-work.XXXXXX")"
trap 'rm -rf -- "$work_dir"' EXIT

source_root="$work_dir/SOURCES/doitstill-$version"
rpm_topdir="$work_dir/rpmbuild"
mkdir -p "$source_root/packaging" \
  "$rpm_topdir/BUILD" \
  "$rpm_topdir/BUILDROOT" \
  "$rpm_topdir/RPMS" \
  "$rpm_topdir/SOURCES" \
  "$rpm_topdir/SPECS" \
  "$rpm_topdir/SRPMS"

cp -a "$bundle_dir" "$source_root/bundle"
cp "$project_root/LICENSE" "$source_root/LICENSE"
cp "$project_root/packaging/linux/doitstill.desktop" "$source_root/packaging/doitstill.desktop"
cp "$project_root/assets/icons/logo.png" "$source_root/packaging/doitstill.png"

tar -C "$work_dir/SOURCES" -czf "$rpm_topdir/SOURCES/doitstill-$version.tar.gz" "doitstill-$version"

rpmbuild -bb \
  --define "_topdir $rpm_topdir" \
  --define "doitstill_version $version" \
  --define "doitstill_release $build_number" \
  "$project_root/packaging/linux/doitstill.spec"

shopt -s nullglob
rpm_files=("$rpm_topdir"/RPMS/x86_64/*.rpm)
if (( ${#rpm_files[@]} != 1 )); then
  printf 'Expected one RPM output, found %s.\n' "${#rpm_files[@]}" >&2
  exit 1
fi

output_dir="$project_root/build/rpm"
mkdir -p "$output_dir"
cp "${rpm_files[0]}" "$output_dir/"
printf 'RPM created: %s\n' "$output_dir/${rpm_files[0]##*/}"