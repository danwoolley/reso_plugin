---
name: update
description: Update the MLS plugin to the latest version, install anything new it needs, check the setup, and summarize what changed in plain words. Use for "/reso_plugin:update", "update my mls app", "update reso_plugin", "update the MLS plugin", "get the latest version", "is there a newer version?", "what's new in the MLS plugin?".
allowed-tools: Bash(reso_plugin update), Bash(reso_plugin doctor), Bash(reso_plugin doctor *), Bash(git diff *), Bash(git status *)
---

# MLS Update Skill

Brings the MLS plugin up to date. The person may not be technical, so keep the summary short and in plain words.

## Step 1: Update

Run `reso_plugin update`. When the plugin was installed from its marketplace (the usual case), it:

1. Asks Claude Code to refresh the plugin's marketplace and install the newest version (`claude plugin update`).
2. Prints `Updated the MLS plugin from <OLD> to <NEW>.` followed by **What's new**: the CHANGELOG sections for every version since the old one. Or it says the plugin is **already up to date**.
3. Installs any new Ruby gems the new version needs, then runs `reso_plugin doctor --offline` from the new version.

MLS connections live in `~/.config/reso_plugin`, outside the plugin, so updating never touches them.

If it says **already up to date**, tell the person that, mention any ✗ lines from the doctor output, and stop.

## Step 2: Summarize what's new

Turn the "What's new" lines into a short summary of what matters to the person: new things they can ask for, changed commands, and anything they need to do. For example:

> The MLS plugin is up to date (version 1.2.0). What's new:
> - You can now ask for … (for example, "…").

Leave out internal changes (tests, refactoring) unless they affect the person. Don't paste the raw CHANGELOG.

Then:

- **Tell them to run `/reload-plugins`** (or start a new session) so the new skills and hooks load. The `reso_plugin` command already runs the new version, but the skills in this session are still the old ones until then.
- If the doctor output has **✗** lines, help fix them. The **→** lines under each one say how.

## When the update can't run

- **"Couldn't find the claude command"**: the update has to go through Claude Code itself. Tell the person to type `/plugin`, open **Marketplaces**, choose `danwoolley` and update it, then update the `reso_plugin` plugin under **Installed**. Mention that they can turn on **auto-update** for that marketplace there, so future versions arrive on their own.
- **"Couldn't check for updates" / "Couldn't update the plugin"**: usually a network problem. Show the message in plain words and suggest trying again.

## Development copies (a git checkout)

If the plugin was loaded from a git checkout (for example with `claude --plugin-dir`), `reso_plugin update` runs `git pull` instead. It lists the new commits, and prints `The CHANGELOG changed. To see how: git diff <OLD> <NEW> -- CHANGELOG.md` (and the same for the README) when they changed. Run those `git diff` commands exactly as printed and summarize them as in Step 2.

If it stops because some of the plugin's files were edited locally, don't discard anything without asking. Explain that updating could overwrite those edits, and offer: keep the edits and update anyway (`git stash`, `reso_plugin update`, `git stash pop`; stop and explain if the pop conflicts), throw the edits away (only if they say so clearly: `git checkout -- <the files listed>`, then `reso_plugin update`), or leave it for now.
