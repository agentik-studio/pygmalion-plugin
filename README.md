# Pygmalion plugin for Claude Code

A Claude Code plugin that connects Claude Code to Pygmalion, a local assistant
that runs on your own computer. The plugin itself installs nothing: it
describes, checks and connects.

> Licence: Apache-2.0 (plugin and installer; see `LICENSE`). Install address:
> `https://pygmalion.sh/install`. App id: `@agentik/pygmalion`.

## What is in it

| Piece                              | What it does                                                                                                                                                                                                                                                                                            |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `hooks/session-start.sh`           | At `startup` and `resume`: if the Pygmalion daemon answers on `127.0.0.1:18790/health`, says nothing. If not, adds one note for the model offering the installation (or `agentproto daemon start` when agentproto is already there). Runs in under a second, never installs or starts anything, exit 0. |
| `.mcp.json` + `bin/pygmalion-mcp`  | The local connector: runs `pygmalion mcp` from `~/.agentproto/npm/bin`, `~/.agentproto/bin` or `PATH`. If Pygmalion is absent it prints one line on stderr and exits cleanly.                                                                                                                           |
| `skills/pygmalion-accueil`         | What Pygmalion is, what gets installed, the command, the footprint, how to remove everything. Describes; never runs an installation without your explicit yes.                                                                                                                                          |
| `skills/pygmalion-chef-de-cabinet` | A first result through the connector: recent sessions + current folder, three proposals.                                                                                                                                                                                                                |

The connector has three tools (`pygmalion_status`, `pygmalion_ask`,
`pygmalion_overview`). None runs a command, edits a file or installs anything.

## Install the plugin in Claude Code

From a local copy of this folder (for trials):

```text
/plugin marketplace add <path to this folder>
/plugin install pygmalion@pygmalion
```

From the public repository, the first line is
`/plugin marketplace add agentik-studio/pygmalion-plugin`. To try it without installing:
`claude --plugin-dir <path to this folder>`.

## Install Pygmalion itself

The plugin works without it (it only offers). To install:

```sh
curl -fsSL https://pygmalion.sh/install | sh
```

The address redirects to `install.sh` of this repository. By default it
installs the latest release archive of the repository and checks it against the
`pygmalion.tgz.sha256` published next to it (this guards against a corrupted
download, not against a compromised release). Flags: `--uninstall`,
`--purge-data`, and `PYGMALION_PACKAGE_SPEC=<tgz|url>` with `--sha256` to install
a specific archive. Read the script before running it:
`curl -fsSL https://pygmalion.sh/install -o install.sh`, then open it.

What it puts on the computer, all in your home folder, without `sudo` or
Homebrew:

- Node.js LTS in `~/.agentproto/node` (only if no recent Node is found), SHA-256
  checked;
- the `agentproto` CLI and the `pygmalion` package in `~/.agentproto/npm`,
  linked from `~/.agentproto/bin`;
- a block in your shell profile (`# >>> agentproto >>>`) adding it to `PATH`;
- a background daemon on `127.0.0.1:18790` (loopback only; launchd on macOS,
  `agentproto daemon start` on Linux);
- your data in `~/.pygmalion`.

## Other clients

Both use the same command: the connector over stdio, found in the install
folders (with the installer's Node put on `PATH` first), then `PATH`.

**Codex**

```sh
codex mcp add pygmalion -- sh -c 'PATH="$HOME/.agentproto/node/bin:$PATH"; for d in "$HOME/.agentproto/bin" "$HOME/.agentproto/npm/bin"; do [ -x "$d/pygmalion" ] && exec "$d/pygmalion" mcp; done; exec pygmalion mcp'
```

(Syntax checked against `codex mcp add --help`, codex-cli 0.170.0:
`codex mcp add <NAME> -- <COMMAND>...`.) Remove with
`codex mcp remove pygmalion`.

**Cursor**:
[Add to Cursor](cursor://anysphere.cursor-deeplink/mcp/install?name=pygmalion&config=eyJjb21tYW5kIjoic2giLCJhcmdzIjpbIi1jIiwiUEFUSD1cIiRIT01FLy5hZ2VudHByb3RvL25vZGUvYmluOiRQQVRIXCI7IGZvciBkIGluIFwiJEhPTUUvLmFnZW50cHJvdG8vYmluXCIgXCIkSE9NRS8uYWdlbnRwcm90by9ucG0vYmluXCI7IGRvIFsgLXggXCIkZC9weWdtYWxpb25cIiBdICYmIGV4ZWMgXCIkZC9weWdtYWxpb25cIiBtY3A7IGRvbmU7IGV4ZWMgcHlnbWFsaW9uIG1jcCJdfQ==)

The `config` parameter is the base64 of
`{"command":"sh","args":["-c","<same one-liner>"]}`.

## Remove

- Plugin: `/plugin uninstall pygmalion`.
- Pygmalion: `curl -fsSL https://pygmalion.sh/install | sh -s -- --uninstall`.
  It stops and removes the daemon service,
  `~/.agentproto/node`, `~/.agentproto/npm`, `~/.agentproto/bin` and the `PATH`
  block. It never deletes `~/.agentproto` as a whole and keeps `~/.pygmalion`
  unless you add `--purge-data`.
- Codex / Cursor entries: `codex mcp remove pygmalion`; delete `pygmalion` from
  Cursor's MCP settings.
