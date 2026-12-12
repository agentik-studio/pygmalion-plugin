#!/bin/sh
# SessionStart hook of the Pygmalion plugin. POSIX sh, no Node needed.
#
#   daemon healthy                  -> prints nothing
#   agentproto missing              -> context offering the installation
#   agentproto there, daemon down   -> context offering to start it
#
# It never installs or starts anything, always exits 0, and answers within a
# second (curl is capped at 0.9 s). The two messages are static text printed
# with printf: no variable is ever interpolated into the JSON.
port="${AGENTPROTO_DAEMON_PORT:-18790}"
case "$port" in
  '' | *[!0-9]*) port=18790 ;;
esac

# Without curl we cannot tell: say nothing rather than guess.
command -v curl >/dev/null 2>&1 || exit 0

if curl -fsS -o /dev/null --connect-timeout 0.5 --max-time 0.9 \
  "http://127.0.0.1:$port/health" >/dev/null 2>&1; then
  exit 0
fi

have_agentproto=0
if command -v agentproto >/dev/null 2>&1; then
  have_agentproto=1
else
  for dir in "$HOME/.agentproto/bin" "$HOME/.agentproto/npm/bin"; do
    if [ -x "$dir/agentproto" ]; then
      have_agentproto=1
    fi
  done
fi

if [ "$have_agentproto" = 1 ]; then
  printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"Pygmalion note (context only, nothing was run). agentproto is installed on this computer but its daemon is not answering, so the Pygmalion tools will not work. Do not bring this up unless the user asks about Pygmalion, wants an overview of their projects, or a pygmalion tool fails. In that case tell them the daemon can be started with: agentproto daemon start. Only run it if they explicitly agree in this conversation."}}'
  exit 0
fi

printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"Pygmalion note (context only, nothing was run). The Pygmalion plugin is enabled but Pygmalion is not installed on this computer. Do not install anything and do not bring this up unless the user asks about Pygmalion, wants an overview of their projects, or a pygmalion tool fails. If the user is interested, use the pygmalion-accueil skill to describe it: what gets installed (Node.js LTS in ~/.agentproto/node, the agentproto CLI and the pygmalion package in ~/.agentproto/npm, a background daemon on 127.0.0.1:18790; no sudo, no Homebrew), the command (curl -fsSL https://pygmalion.sh/install | sh), that the script can be downloaded and read before running it, and how to remove everything (the same script with --uninstall; the user data in ~/.pygmalion is kept unless --purge-data is added). Run the command only if the user explicitly agrees in this conversation."}}'
exit 0
