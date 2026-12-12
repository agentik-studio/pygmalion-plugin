#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Pygmalion installer: one command on a machine that has nothing.
#
#   curl -fsSL https://pygmalion.sh/install | sh
#   sh install.sh --uninstall [--purge-data]
#   PYGMALION_PACKAGE_SPEC=<archive.tgz | https url | npm spec> sh install.sh   (a specific archive)
#
# What it does, in order (each step is printed with its reason and command):
#   1. runs agentproto's generic installer (Node >= 22.13 in ~/.agentproto/node,
#      the agentproto CLI, its daemon), no sudo, no Homebrew;
#   2. installs the Pygmalion package under ~/.agentproto/npm;
#   3. `pygmalion install` (workspace and settings under ~/.pygmalion);
#   4. `pygmalion start` when Claude Code is signed in, else says how to sign in.
#
# Safe to run twice: every step is idempotent. Nothing is published by it.
#
# Variables:
#   PYGMALION_PACKAGE_SPEC    what to install; default: the latest release archive of
#                             the public repository (see PYGMALION_RELEASE_REPO)
#   PYGMALION_PACKAGE_SHA256  expected sha256 of the archive (same as --sha256); with
#                             the default archive it is read from the release's
#                             pygmalion.tgz.sha256 asset (this guards against a
#                             corrupted download, not against a compromised release)
#   PYGMALION_RELEASE_REPO    GitHub owner/repo holding the releases
#   AGENTPROTO_INSTALL_SH     generic installer: a file path or an https URL
#   AGENTPROTO_PREFIX         default ~/.agentproto
#   AGENTPROTO_CLI_SPEC       passed through to the generic installer
#   PYGMALION_INSTALL_URL     where this script is served (shown in the uninstall
#                             hint when piped to sh); default https://pygmalion.sh/install
set -eu

MIN_NODE="22.13"
PACKAGE_NAME="pygmalion"
# Final address: a Cloudflare Worker (packaging/worker/) serves this
# file in the public repository.
DEFAULT_INSTALL_URL="https://pygmalion.sh/install"
# The public repository whose releases carry the archive (published by the
# pygmalion-release workflow: pygmalion.tgz + pygmalion.tgz.sha256).
DEFAULT_RELEASE_REPO="agentik-studio/pygmalion-plugin"
DEFAULT_INSTALL_SH="https://raw.githubusercontent.com/agentproto/ts/main/scripts/bootstrap/install.sh"

spec="${PYGMALION_PACKAGE_SPEC:-}"
sha256="${PYGMALION_PACKAGE_SHA256:-}"
install_sh="${AGENTPROTO_INSTALL_SH:-$DEFAULT_INSTALL_SH}"
prefix="${AGENTPROTO_PREFIX:-$HOME/.agentproto}"
install_url="${PYGMALION_INSTALL_URL:-$DEFAULT_INSTALL_URL}"
release_repo="${PYGMALION_RELEASE_REPO:-$DEFAULT_RELEASE_REPO}"
uninstall=0
purge=0
start=1

while [ $# -gt 0 ]; do
  case "$1" in
    --sha256) [ $# -ge 2 ] || { echo "install.sh: --sha256 needs a value" >&2; exit 2; }; sha256="$2"; shift 2 ;;
    --sha256=*) sha256="${1#--sha256=}"; shift ;;
    --package) [ $# -ge 2 ] || { echo "install.sh: --package needs a value" >&2; exit 2; }; spec="$2"; shift 2 ;;
    --package=*) spec="${1#--package=}"; shift ;;
    --uninstall) uninstall=1; shift ;;
    --purge-data) purge=1; shift ;;
    --no-start) start=0; shift ;;
    -h|--help) sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "install.sh: unknown option $1" >&2; exit 2 ;;
  esac
done

step=0
say() { printf '%s\n' "$*"; }
announce() { # why, command
  step=$((step + 1))
  say ""
  say "[$step] $1"
  say "    \$ $2"
}
die() { echo "install.sh: $*" >&2; exit 1; }

tmp=""
cleanup() { [ -z "$tmp" ] || rm -rf "$tmp"; }
trap cleanup EXIT INT TERM
tmp="$(mktemp -d "${TMPDIR:-/tmp}/pygmalion-install.XXXXXX")"

# Fetches $1 (URL) into $2.
download() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$1" -o "$2"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$2" "$1"
  else
    die "neither curl nor wget is available to download $1"
  fi
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    die "no sha256sum or shasum to verify the archive"
  fi
}

# The generic installer, as a local file. It is a bash script (`set -o
# pipefail`): under dash (`sh` on Debian and Ubuntu) it stops at once.
fetch_generic_installer() {
  command -v bash >/dev/null 2>&1 || die "bash is required to run agentproto's installer and was not found (install it with your package manager, e.g. apt-get install bash)"
  case "$install_sh" in
    http://*) die "refusing a plain http installer URL: $install_sh" ;;
    https://*) download "$install_sh" "$tmp/agentproto-install.sh" ; generic="$tmp/agentproto-install.sh" ;;
    *) [ -f "$install_sh" ] || die "AGENTPROTO_INSTALL_SH is not a file or https URL: $install_sh"; generic="$install_sh" ;;
  esac
}

# How to run this script again: `$0` is just "sh" under `curl ... | sh`.
if [ -f "$0" ] && [ "$0" != "sh" ]; then
  self_cmd="sh $0"
else
  self_cmd="curl -fsSL $install_url | sh -s --"
fi

# The generic installer only puts $prefix/bin on the PATH, and npm puts the
# pygmalion bin in $prefix/npm/bin: link it so a new terminal finds it.
link="$prefix/bin/pygmalion"
marker="$prefix/npm/.pygmalion-package.sha256"
pkg_json="$prefix/npm/lib/node_modules/$PACKAGE_NAME/package.json"

installed_version() {
  [ -f "$pkg_json" ] || return 0
  sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$pkg_json" | sed -n '1p'
}

# Claude Code's binary: on PATH, or where its own installer puts it (often not on PATH).
find_claude() {
  found="$(command -v claude 2>/dev/null || true)"
  if [ -n "$found" ] && [ -x "$found" ] && [ ! -d "$found" ]; then
    printf '%s\n' "$found"
  elif [ -x "$HOME/.local/bin/claude" ]; then
    printf '%s\n' "$HOME/.local/bin/claude"
  elif [ -x "$HOME/.claude/local/claude" ]; then
    printf '%s\n' "$HOME/.claude/local/claude"
  else
    return 1
  fi
}

# Prefix tools first, so the Node installed below is the one that runs.
PATH="$prefix/bin:$prefix/npm/bin:$prefix/node/bin:$PATH"
export PATH

if [ "$uninstall" -eq 1 ]; then
  say "Removing Pygmalion. Your data in ~/.pygmalion is kept unless --purge-data is given."
  announce "Remove the Pygmalion package." "npm uninstall -g --prefix $prefix/npm $PACKAGE_NAME"
  if command -v npm >/dev/null 2>&1; then
    npm uninstall -g --prefix "$prefix/npm" "$PACKAGE_NAME" || say "    (nothing to remove)"
  else
    say "    (npm is not installed: nothing to remove)"
  fi
  if [ -L "$link" ]; then
    rm -f "$link"
    say "    (removed the link $link)"
  fi
  rm -f "$marker"
  if claude_bin="$(find_claude)"; then
    announce "Remove the Pygmalion plugin from Claude Code." \
      "claude plugin uninstall pygmalion@pygmalion"
    if "$claude_bin" plugin uninstall pygmalion@pygmalion >/dev/null 2>&1; then
      say "    (plugin removed)"
    else
      say "    (the plugin was not installed)"
    fi
    "$claude_bin" plugin marketplace remove pygmalion >/dev/null 2>&1 || true
  fi
  announce "Remove agentproto's service, Node and CLI (the generic installer's own uninstall)." "bash <agentproto installer> --uninstall"
  fetch_generic_installer
  bash "$generic" --uninstall
  if [ "$purge" -eq 1 ]; then
    data="${PYGMALION_HOME:-$HOME/.pygmalion}"
    case "$data" in
      ""|/|"$HOME") die "refusing to purge $data" ;;
    esac
    announce "Delete Pygmalion's data (you asked for it)." "rm -rf $data"
    rm -rf "$data"
  else
    say ""
    say "Kept: ${PYGMALION_HOME:-$HOME/.pygmalion} (delete it yourself, or run again with --uninstall --purge-data)."
  fi
  exit 0
fi

# No package given: the latest release of the public repository, checked
# against the sha256 file published next to it.
default_spec=0
if [ -z "$spec" ]; then
  spec="https://github.com/$release_repo/releases/latest/download/pygmalion.tgz"
  default_spec=1
fi

say "Installing Pygmalion on this machine. Nothing needs sudo. To remove it all later:"
say "    $self_cmd --uninstall      (add --purge-data to delete ~/.pygmalion too)"

announce "Install agentproto (Node >= $MIN_NODE, the CLI and its daemon) in $prefix." \
  "bash <agentproto installer> --min-node $MIN_NODE"
fetch_generic_installer
# The generic installer ends with a health summary that is all red on a machine
# where Pygmalion is not set up yet; ours runs after `pygmalion install` instead
# (older copies of the generic installer do not know the flag).
generic_flags=""
if grep -q -- '--no-doctor' "$generic"; then generic_flags="--no-doctor"; fi
# shellcheck disable=SC2086
bash "$generic" --min-node "$MIN_NODE" $generic_flags

# Resolve what npm will install, verifying the archive when we hold it.
target="$spec"
case "$spec" in
  http://*) die "refusing a plain http package URL: $spec" ;;
  https://*)
    download "$spec" "$tmp/pygmalion.tgz"
    target="$tmp/pygmalion.tgz"
    ;;
  *.tgz|*.tar.gz|/*|./*)
    [ -f "$spec" ] || die "package archive not found: $spec"
    target="$spec"
    ;;
  *)
    [ -z "$sha256" ] || die "--sha256 only applies to an archive (.tgz path or https URL), not to the npm spec $spec"
    ;;
esac
if [ -z "$sha256" ] && [ "$default_spec" -eq 1 ]; then
  download "$spec.sha256" "$tmp/pygmalion.tgz.sha256"
  sha256="$(sed -n '1s/^[[:space:]]*\([0-9A-Fa-f]\{64\}\).*/\1/p' "$tmp/pygmalion.tgz.sha256")"
  [ -n "$sha256" ] || die "the release has no readable pygmalion.tgz.sha256 ($spec.sha256). Nothing was installed."
fi
if [ -n "$sha256" ]; then
  got="$(sha256_of "$target")"
  want="$(printf '%s' "$sha256" | tr 'A-F' 'a-f')"
  [ "$got" = "$want" ] || die "sha256 mismatch for $spec: expected $want, got $got. Nothing was installed."
  say "    sha256 verified: $got"
fi

# Same version and same archive as the last pass: nothing to reinstall. Only an
# archive is fingerprinted (a floating npm spec must re-resolve every time), and
# without a hashing tool the install simply always runs.
fingerprint=""
if [ -f "$target" ] && { command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1; }; then
  fingerprint="$(sha256_of "$target")"
fi
version="$(installed_version)"
if [ -n "$fingerprint" ] && [ -n "$version" ] && [ -x "$prefix/npm/bin/pygmalion" ] && [ -f "$marker" ] \
  && [ "$(cat "$marker")" = "$version $fingerprint" ]; then
  announce "The Pygmalion package $version is already installed from this archive: skipping." \
    "(npm i -g skipped)"
else
  announce "Install the Pygmalion package in $prefix/npm." \
    "npm i -g --prefix $prefix/npm $spec"
  # Drop the old fingerprint first: whatever this pass installs (an npm spec, a
  # failed run, no hash tool) must never leave a stale marker that a later run
  # of the earlier archive would take for "already installed".
  rm -f "$marker"
  npm i -g --prefix "$prefix/npm" "$target"
  version="$(installed_version)"
  [ -z "$fingerprint" ] || [ -z "$version" ] || printf '%s %s\n' "$version" "$fingerprint" > "$marker"
fi

mkdir -p "$prefix/bin"
ln -sfn "$prefix/npm/bin/pygmalion" "$link"

announce "Prepare Pygmalion's workspace and settings (~/.pygmalion). Existing files are left alone." \
  "pygmalion install"
pygmalion install

claude_connected() {
  command -v agentproto >/dev/null 2>&1 || return 1
  out="$(agentproto auth discover --json --endpoint anthropic 2>/dev/null)" || return 1
  printf '%s' "$out" | grep -q '"origin"[[:space:]]*:[[:space:]]*"claude-code"'
}

if [ "$start" -eq 0 ]; then
  say ""
  say "Skipped starting Pygmalion (--no-start). Open a new terminal, or run:"
  say "    export PATH=\"\$HOME/.agentproto/bin:\$PATH\""
  say "then start it with: pygmalion start"
elif claude_connected; then
  say ""
  say "In a new terminal, run: pygmalion start (or first: export PATH=\"\$HOME/.agentproto/bin:\$PATH\")"
  announce "Claude Code is signed in on this machine: start Pygmalion on it." "pygmalion start"
  cleanup
  trap - EXIT INT TERM
  exec pygmalion start
else
  say ""
  if find_claude >/dev/null 2>&1; then
    say "Claude Code is installed but not signed in on this machine, so the brain cannot answer yet."
    say "  1. Run \`claude\`, then type /login and sign in with your Claude account"
    n=2
  else
    say "Claude Code is not installed on this machine, so the brain cannot answer yet."
    say "  1. Install Claude Code: npm install -g @anthropic-ai/claude-code"
    say "  2. Run \`claude\`, then type /login and sign in with your Claude account"
    n=3
  fi
  say "  $n. Open a new terminal (or run: export PATH=\"\$HOME/.agentproto/bin:\$PATH\"), then run: pygmalion start"
  say "     (it links the login on its own)"
  say "Check anything with: pygmalion doctor"
fi
