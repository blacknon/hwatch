#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-/work}"
ACTION="${2:-build-source}"
OUTPUT_DIR="${OUTPUT_DIR:-$REPO_DIR/tmp/debian-source}"
SIGN_SOURCE_PACKAGE="${SIGN_SOURCE_PACKAGE:-0}"
DPUT_TARGET="${DPUT_TARGET:-}"
TMP_DIR="${TMP_DIR:-$REPO_DIR/tmp}"

if [[ ! -f "$REPO_DIR/package/debian/changelog" ]]; then
  echo "package/debian/changelog was not found under: $REPO_DIR" >&2
  exit 1
fi

DEBIAN_VERSION="$(dpkg-parsechangelog -l"$REPO_DIR/package/debian/changelog" -SVersion)"
DEBIAN_VERSION="${DEBIAN_VERSION#*:}"
VERSION="${DEBIAN_VERSION%-*}"
CHANGES_FILE="hwatch_${DEBIAN_VERSION}_source.changes"
RELEASE_URL="https://github.com/blacknon/hwatch/releases/download/$VERSION"

install_build_deps() {
  local builddeps_dir

  apt-get update
  builddeps_dir="$(mktemp -d "$TMP_DIR/mk-build-deps.XXXXXX")"

  (
    cd "$builddeps_dir"
    mk-build-deps \
      --install \
      --remove \
      --tool 'apt-get --no-install-recommends -y' \
      "$REPO_DIR/package/debian/control"
  )

  rm -rf "$builddeps_dir"
}

download_and_verify_upstream_tarball() {
  local orig_tar="$1"
  local tarball_url="$RELEASE_URL/hwatch-${VERSION}.tar.gz"
  local keyring="$WORKDIR/upstream-signing-key.gpg"
  local suffix

  for suffix in "" ".asc"; do
    if ! curl -fsSL -o "${orig_tar}${suffix}" "${tarball_url}${suffix}"; then
      echo "Failed to download ${tarball_url}${suffix}" >&2
      echo "Use mise run debian_prepare_sign for the published Debian package or mise run debian_test for local checks." >&2
      return 1
    fi
  done

  gpg --batch --no-default-keyring --keyring "$keyring" \
    --import "$REPO_DIR/package/debian/upstream/signing-key.asc"
  gpgv --keyring "$keyring" "${orig_tar}.asc" "$orig_tar"
}

build_source_package() {
  if [[ "$ACTION" == "test" ]]; then
    TMP_DIR=/tmp
  fi

  mkdir -p "$TMP_DIR"
  WORKDIR="$(mktemp -d "$TMP_DIR/debian-build.XXXXXX")"
  local orig_tar="$WORKDIR/hwatch_${VERSION}.orig.tar.gz"
  local srcdir="$WORKDIR/hwatch-${VERSION}"

  cleanup() {
    rm -rf "$WORKDIR"
  }
  trap cleanup EXIT

  if [[ "$ACTION" == "test" ]]; then
    echo "Testing local HEAD with the current package/debian files. Release signatures are checked by mise run debian_source."
    git -C "$REPO_DIR" -c safe.directory="$REPO_DIR" archive \
      --format=tar.gz --prefix="hwatch-${VERSION}/" -o "$orig_tar" HEAD
  else
    download_and_verify_upstream_tarball "$orig_tar"
  fi

  mkdir "$srcdir"
  tar -xzf "$orig_tar" --strip-components=1 -C "$srcdir"
  cp -a "$REPO_DIR/package/debian" "$srcdir/debian"
  install_build_deps

  (
    cd "$srcdir"
    dpkg-buildpackage -S -sa -us -uc
  )

  if [[ "$ACTION" == "test" ]]; then
    run_lintian "$WORKDIR"
    return
  fi

  mkdir -p "$OUTPUT_DIR"
  cp -a "$WORKDIR"/hwatch_* "$OUTPUT_DIR"/

  if [[ "$SIGN_SOURCE_PACKAGE" == "1" ]]; then
    debsign "$OUTPUT_DIR/$CHANGES_FILE"
  fi

  if [[ -n "$DPUT_TARGET" ]]; then
    dput "$DPUT_TARGET" "$OUTPUT_DIR/$CHANGES_FILE"
  fi

  echo "Debian source package files are available in: $OUTPUT_DIR"
}

run_lintian() {
  lintian -EvIL +pedantic "$1/$CHANGES_FILE"
}

prepare_signing_files() (
  local base="hwatch_${DEBIAN_VERSION}"
  local info="${base}_source.buildinfo"
  local prepared="$REPO_DIR/out/debian/$DEBIAN_VERSION/source"
  local staging file status
  local files=("$base.dsc" "$base.debian.tar.xz" "hwatch_${VERSION}.orig.tar.gz" "$CHANGES_FILE")

  for file in "$base.dsc" "$info" "$CHANGES_FILE"; do
    if grep -qs '^-----BEGIN PGP SIGNED MESSAGE-----' "$OUTPUT_DIR/$file"; then
      echo "Refusing to overwrite signed file: $OUTPUT_DIR/$file" >&2
      exit 1
    fi
  done

  staging="$(mktemp -d)"
  trap 'rm -rf "$staging"' EXIT
  cd "$staging"
  for file in "${files[@]}"; do
    curl -fsSL -o "$file" "$RELEASE_URL/$file"
  done

  status="$(curl -sSL -w '%{http_code}' -o "$info" "$RELEASE_URL/$info")"
  case "$status" in
    200) ;;
    404)
      # Older releases omitted .buildinfo. Only its checksums and size may
      # differ between the published and locally regenerated .changes files.
      echo "Release omitted $info. Checking the rebuilt files in $prepared."
      if [[ ! -f "$prepared/$info" || ! -f "$prepared/$CHANGES_FILE" ]]; then
        echo "Missing rebuilt $info and matching $CHANGES_FILE in $prepared" >&2
        exit 1
      fi
      cmp "$base.dsc" "$prepared/$base.dsc"
      diff -u <(awk -v name="$info" '$NF != name' "$CHANGES_FILE") \
              <(awk -v name="$info" '$NF != name' "$prepared/$CHANGES_FILE")
      cp "$prepared/$info" "$prepared/$CHANGES_FILE" .
      ;;
    *) echo "Failed to download $RELEASE_URL/$info (HTTP $status)" >&2; exit 1 ;;
  esac

  # These files are unsigned until debsign runs. Validate all references first.
  dscverify --nosigcheck "$base.dsc" "$info" "$CHANGES_FILE"
  mkdir -p "$OUTPUT_DIR"
  cp "${files[@]}" "$info" "$OUTPUT_DIR/"
)

case "$ACTION" in
  build-source|test)
    build_source_package
    ;;
  lintian)
    run_lintian "$OUTPUT_DIR"
    ;;
  prepare-sign)
    prepare_signing_files
    ;;
  sign)
    debsign -k"${DEBSIGN_FINGERPRINT:?}" "$OUTPUT_DIR/$CHANGES_FILE"
    keyring="$(mktemp -d)"
    trap 'rm -rf "$keyring"' EXIT
    gpg --export "$DEBSIGN_FINGERPRINT" > "$keyring/signer.gpg"
    dscverify --no-default-keyrings --keyring "$keyring/signer.gpg" "$OUTPUT_DIR/$CHANGES_FILE"
    ;;
  upload)
    dput "${DPUT_TARGET:?}" "$OUTPUT_DIR/$CHANGES_FILE"
    ;;
  *)
    echo "unknown action: $ACTION" >&2
    echo "usage: hwatch-debian-build [repo-dir] [build-source|lintian|test|prepare-sign|sign|upload]" >&2
    exit 1
    ;;
esac
