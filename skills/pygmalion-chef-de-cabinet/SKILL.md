---
name: pygmalion-chef-de-cabinet
description:
  Gives the user a first useful result from Pygmalion, using its connector
  tools. It reads recent Claude Code sessions and the current folder and
  proposes three things to do. Use when the user asks Pygmalion for an overview,
  what to work on, where things stand, or says "chef de cabinet".
---

# Pygmalion: chief of staff

Goal: a first useful result in one turn, from the connector's tools only.

1. Call `pygmalion_status`.
   - `ready`: continue.
   - Anything else: tell the user in one or two sentences what the status says
     and stop. If Pygmalion is not installed, offer the `pygmalion-accueil`
     skill; do not install anything.
2. Call `pygmalion_overview`. It reads the recent Claude Code sessions and the
   current folder, and always returns three proposals, even when there is
   nothing to read yet.
3. Present the three proposals as a numbered list: the title, one line of why,
   nothing more. If the overview says nothing was found yet, say so plainly and
   present the starter proposals as a place to begin.
4. Ask which one to take. When the user picks one that needs the brain's view,
   send it with `pygmalion_ask` (the user's own words, plus the proposal's
   `Ask:` line) and show the answer as is.

Rules: the tools are read-only apart from the message `pygmalion_ask` sends to
the user's own brain; do not run commands or edit files on their behalf here,
and do not invent proposals when the tool returned some. Answer in the user's
language.
