#!/bin/sh
set -eu

REPO="${HARUN_REPO:-ahmethacibalgil/harun}"
VERSION="${HARUN_VERSION:-latest}"
BIN_DIR="${HARUN_BIN_DIR:-${HOME}/.local/bin}"
LIB_DIR="${HARUN_HOME:-${HOME}/.local/lib/harun}"

if [ -z "${HOME:-}" ]; then
  echo "error: HOME is not set" >&2
  exit 1
fi

detect_host() {
  os="$(uname -s)"
  arch="$(uname -m)"
  case "${os}:${arch}" in
    Darwin:arm64)
      HOST="macos-arm64"
      LIB_NAME="libtls-client.dylib"
      ;;
    Linux:x86_64)
      HOST="linux-x86_64"
      LIB_NAME="libtls-client.so"
      ;;
    *)
      echo "error: no prebuilt harun binary for ${os} ${arch} (build from source with Blood v0.0.23)" >&2
      exit 1
      ;;
  esac
}

resolve_version() {
  if [ "$VERSION" != "latest" ]; then
    case "$VERSION" in
      v*) TAG="$VERSION" ;;
      *) TAG="v${VERSION}" ;;
    esac
    return
  fi
  latest_url="$(curl -fsSLI --proto '=https' --tlsv1.2 -o /dev/null -w '%{url_effective}' "https://github.com/${REPO}/releases/latest")"
  TAG="${latest_url##*/}"
  if [ -z "$TAG" ] || [ "$TAG" = "latest" ] || [ "$TAG" = "releases" ]; then
    echo "error: could not resolve latest release tag for ${REPO}; set HARUN_VERSION=v0.1.0 explicitly" >&2
    exit 1
  fi
}

verify_sha256() {
  dir="$1"
  archive="$2"
  (
    cd -- "$dir"
    if ! grep "  ${archive}\$" SHA256SUMS.txt > archive.sha256; then
      echo "error: ${archive} not listed in SHA256SUMS.txt" >&2
      exit 1
    fi
    if command -v sha256sum >/dev/null 2>&1; then
      sha256sum -c archive.sha256
    else
      shasum -a 256 -c archive.sha256
    fi
  )
}

detect_host
resolve_version

ARCHIVE="harun-${TAG}-${HOST}.tar.gz"
BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"

TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "Downloading ${BASE_URL}/${ARCHIVE}"
curl -fsSL --proto '=https' --tlsv1.2 "${BASE_URL}/${ARCHIVE}" -o "${TMP_DIR}/${ARCHIVE}"
curl -fsSL --proto '=https' --tlsv1.2 "${BASE_URL}/SHA256SUMS.txt" -o "${TMP_DIR}/SHA256SUMS.txt"
verify_sha256 "$TMP_DIR" "$ARCHIVE"

mkdir -p "${TMP_DIR}/extract"
tar -xzf "${TMP_DIR}/${ARCHIVE}" -C "${TMP_DIR}/extract"

STAGE_DIR="${TMP_DIR}/extract/harun-${TAG}-${HOST}"
if [ ! -x "${STAGE_DIR}/harun" ] || [ ! -s "${STAGE_DIR}/${LIB_NAME}" ]; then
  echo "error: archive is missing harun binary or ${LIB_NAME}" >&2
  exit 1
fi

mkdir -p "$BIN_DIR" "$LIB_DIR"

# Atomically replace binary and native library inside LIB_DIR.
tmp_bin="$(mktemp "${LIB_DIR}/.harun.XXXXXX")"
cp -p "${STAGE_DIR}/harun" "$tmp_bin"
chmod 0755 "$tmp_bin"
mv -f "$tmp_bin" "${LIB_DIR}/harun"

tmp_lib="$(mktemp "${LIB_DIR}/.${LIB_NAME}.XXXXXX")"
cp -p "${STAGE_DIR}/${LIB_NAME}" "$tmp_lib"
chmod 0755 "$tmp_lib"
mv -f "$tmp_lib" "${LIB_DIR}/${LIB_NAME}"

if [ "$(uname -s)" = "Darwin" ]; then
  ln -sf "${LIB_DIR}/harun" "${BIN_DIR}/harun"
else
  tmp_wrap="$(mktemp "${BIN_DIR}/.harun.XXXXXX")"
  cat > "$tmp_wrap" <<EOF
#!/bin/sh
exec env LD_LIBRARY_PATH="${LIB_DIR}\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}" "${LIB_DIR}/harun" "\$@"
EOF
  chmod 0755 "$tmp_wrap"
  mv -f "$tmp_wrap" "${BIN_DIR}/harun"
fi

echo "Installed: ${BIN_DIR}/harun"
"${BIN_DIR}/harun" --version

case ":${PATH:-}:" in
  *":${BIN_DIR}:"*) ;;
  *)
    echo "Add ${BIN_DIR} to your PATH:"
    echo "  export PATH=\"${BIN_DIR}:\$PATH\""
    ;;
esac
