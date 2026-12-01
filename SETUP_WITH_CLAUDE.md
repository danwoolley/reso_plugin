# Setting up reso-plugin with Claude Code

These are step-by-step instructions for **Claude Code**. They install the reso-plugin Claude Code plugin on this computer and get it ready to connect to an MLS. You start them by pasting this into Claude Code:

```text
Set up the reso-plugin Claude Code plugin: run `curl -fsSL https://raw.githubusercontent.com/danwoolley/reso_plugin/main/SETUP_WITH_CLAUDE.md` and follow the steps in it.
```

A person can follow them too. The [README](README.md#quick-start) has the same setup, done by hand.

---

## Instructions for Claude

The person may not be technical. Use plain words, do one step at a time, and say briefly what each step is for. Ask before installing anything. Don't change their shell profile or PATH: the plugin doesn't need that. Don't ask for MLS credentials during these steps; that comes last, with `/reso-plugin:setup`.

Run the `claude plugin …` commands below with the Bash tool. They work from inside a Claude Code session.

### Step 1: Check the basics

- **Operating system:** run `uname -s`. macOS (`Darwin`) and Linux are fine. On Windows outside WSL, stop and point the person to https://learn.microsoft.com/windows/wsl/install, then to these steps inside WSL.
- **Claude Code's command:** run `claude --version`. If the command isn't found, tell the person to type the two lines in Step 2 into Claude Code themselves, with `/plugin` in place of `claude plugin` (for example `/plugin marketplace add danwoolley/reso_plugin`), tell you when that's done, and then continue with Step 3.

### Step 2: Install the plugin

1. Run `claude plugin list --json` and `claude plugin marketplace list`, and note:
   - whether a marketplace named `danwoolley` already exists, and where it comes from;
   - whether `reso-plugin@danwoolley` is already installed;
   - whether an older version called `mls@reso-plugin` is installed (from before the plugin was renamed).
2. **Add the marketplace** (this repository), unless `danwoolley` already exists:
   ```bash
   claude plugin marketplace add danwoolley/reso_plugin
   ```
   If `danwoolley` already exists, whatever its source (for example a folder on this computer, which developers use), keep it and refresh it instead: `claude plugin marketplace update danwoolley`.
3. **Install the plugin**, or update it if it's already installed:
   ```bash
   claude plugin install reso-plugin@danwoolley
   ```
   ```bash
   claude plugin update reso-plugin@danwoolley
   ```
4. If `mls@reso-plugin` was installed, tell the person it's the same plugin under its old name, and offer to remove it: `claude plugin uninstall mls@reso-plugin`, then `claude plugin marketplace remove reso-plugin`. Their MLS connections aren't affected.

If a command fails, show its message in plain words. "Couldn't clone" or a network error usually means no internet connection, or that GitHub is blocked on this network.

### Step 3: Check what's missing

The plugin's command isn't on your PATH until the plugin is loaded (Step 5), so run it by its full path. Find it with:

```bash
ls -d "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/danwoolley/reso-plugin/*/bin/reso-plugin | sort -V | tail -1
```

Then run that path with `doctor --offline`, for example:

```bash
~/.claude/plugins/cache/danwoolley/reso-plugin/2.0.0/bin/reso-plugin doctor --offline
```

It checks Ruby, Bundler, the plugin's Ruby gems, the MLS config, the cache folder and Google Chrome. Each line starts with one of these marks:

- **✓** fine.
- **!** a note. The plugin works, but something is worth knowing (for example, no MLS added yet, or Chrome missing).
- **✗** a problem. The plugin won't work until it's fixed. The lines marked **→** under it say how.

### Step 4: Fix each ✗, then check again

Work through the ✗ lines from the top, since later ones often depend on earlier ones. Run the same `doctor --offline` command again after each fix.

- **Ruby is missing or too old** (the plugin needs 3.3 or newer). On macOS, run `brew --version` to see whether Homebrew is installed. If it is, ask whether you may run `brew install ruby`, then run it. If Homebrew isn't installed, the person must install it themselves, because its installer asks for their Mac password: ask them to open Terminal, run the command from https://brew.sh, and tell you when it's finished. Then run `brew install ruby`. On Linux, ask them to run `sudo apt install ruby-full` in a terminal, or their distribution's equivalent, since it needs their password. That gives Ruby 3.3 or newer on Debian 13 and Ubuntu 24.10 and later; on older releases, such as Ubuntu 24.04, point them to a version manager such as rbenv or mise instead. The plugin finds Homebrew's Ruby on its own, so no PATH changes are needed.
- **Bundler is missing.** Ask, then run `gem install bundler`. Homebrew's Ruby already includes Bundler.
- **Ruby gems aren't installed.** Run the same path with `setup` instead of `doctor --offline`. It downloads and installs the plugin's gems into Claude Code's data folder for the plugin, which can take a minute or two. (The plugin also does this by itself when a session starts.)
- **Anything else.** Follow the → lines. If a fix needs the person's password, ask them to run it in a terminal.

Mention the **!** notes and offer to help, but don't push. Chrome, for example, is only needed for PDF copies of reports. "MLS connections: none yet" is expected: Step 5 adds one. If the doctor says it found reso_cli's MLS connections, tell the person they'll be copied over automatically the first time the plugin runs.

When there are no ✗ lines left, tell the person that the plugin is installed.

### Step 5: Wrap up

You can't load the plugin into this session yourself, so finish by telling the person, briefly:

1. **Type `/reload-plugins`** (or start a new Claude Code session) to load the plugin.
2. **Type `/reso-plugin:setup`** and paste the connection details their MLS or data vendor sent them, such as the whole email. Claude saves the connection and tests it. If they already used reso_cli, their MLSs come across on their own, and `/reso-plugin:use list` shows them.
3. **Turn on automatic updates** (recommended): type `/plugin`, open **Marketplaces**, choose **danwoolley**, and turn on auto-update. Otherwise, `/reso-plugin:update` updates it when they like.
4. Then just ask, for example: "What's the most expensive home for sale in Irvine? Show me the details."
