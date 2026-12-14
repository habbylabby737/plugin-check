<p align="center">
  <img src="docs/images/icon.png" width="104" height="104" alt="Plugin Check icon">
</p>
<h1 align="center">Plugin Check</h1>
<p align="center"><strong>Switch ChatGPT accounts without losing track of your OpenAI plugins.</strong></p>
<p align="center">
  <a href="https://github.com/habbylabby737/plugin-check/releases/latest">Download for Mac</a>
  &nbsp; · &nbsp; <a href="#try-the-demo">Try the demo</a>
  &nbsp; · &nbsp; <a href="docs/PRIVACY.md">Privacy</a>
  &nbsp; · &nbsp; <a href="LICENSE">MIT license</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/overview.png">
  <img src="docs/images/day.png" width="100%" alt="Plugin Check overview showing a sample account, installed plugins, changes to review and a link to compare accounts.">
</picture>

Plugin Check is a native macOS app for people who use more than one ChatGPT or Codex account. See the OpenAI listings your sign-in can access, remember a setup you like, and find out what changed after you switch. The screenshots show the app running with fictional account data.

**You choose every install.** Scans, notifications, stars and importing a setup never change your plugins.

## Your first two accounts

1. Open Plugin Check while signed in to ChatGPT or Codex. Your installed list appears first. Let the full catalog finish loading, then choose **Save this setup**.
2. Switch accounts in ChatGPT as usual. Keep Plugin Check running. Use the eye beside the account number to check which sign-in Codex sees.
3. Open **Compare → Missing** to see what the other account has. **Saved setups** tracks the original list even after either account changes.
4. Select the skills-only plugins you want and choose **Review & install**. For listings that need apps, connections or permissions, review setup in ChatGPT.

<img src="docs/images/compare.png" width="100%" alt="The sample Personal and Studio accounts side by side, showing availability, plan restrictions and installed plugins.">

### Remember a setup

Save several lists for different projects or export a setup to another Mac. A setup contains a format number, plugin names and catalog IDs. Plugin Check checks each name and ID against the active account before it can become a selection. The plan separates matches, eligible skills, manual setup and access restrictions. Items that no longer match stay visible for review.

<img src="docs/images/setups.png" width="100%" alt="A saved setup with seven installed plugins, two skills ready to review, one manual setup and one plan restriction.">

## Get the app

**Requirements**

macOS 14 or later. Live inventory requires a compatible Codex CLI signed in with ChatGPT, internet access, and Python 3 at `/usr/bin/python3`. Apple’s Command Line Tools provide the developer tools used here. The demo works without a Codex account.

**Download**

Get the universal ZIP and checksum from [Releases](https://github.com/habbylabby737/plugin-check/releases/latest). Unzip it, move **Plugin Check.app** to Applications, and open it. The release has an ad hoc signature with no Apple Developer ID or notarization. macOS may block a downloaded copy. You can build the source locally using the commands below.

### Start quietly at login

1. Put **Plugin Check.app** in `/Applications` and open it from there.
2. Open **Automatic checks** and turn on **Start in the background at login**. Leave **Watch for account switches** on and allow notifications if you want alerts.
3. At your next Mac sign-in, Plugin Check starts without opening a window. Click its Dock icon to see your inventory.

Startup is optional and off by default. If macOS asks for permission, review the entry under **System Settings → General → Login Items**. **Quit** keeps the app closed for the rest of that session unless you reopen it. Turn the switch off before moving or deleting the app. See [the exact login file and how to remove it](docs/PRIVACY.md).

### Try the demo

With a recent Xcode or Apple Command Line Tools installation, run the following in Terminal.

```sh
git clone https://github.com/habbylabby737/plugin-check.git
cd plugin-check
./script/build_and_run.sh --demo
```

The demo runs with sample accounts, no CLI calls and no install actions. Try **Compare → Differences**, then choose **Saved setups** and preview a selection. To use your actual account, quit the demo and run `./script/build_and_run.sh`. For a build without launching, use `./script/build_and_run.sh --build` and copy `dist/Plugin Check.app` to Applications.

## Everyday controls

| In the app | What happens |
| --- | --- |
| **⌘F** | Search the whole inventory. Try `OpenAI`, `OpenAI Capture` or a package name. |
| **⌘R · Check now** | Read installed items. A possible removal triggers a full check when monitoring is enabled. |
| **⇧⌘R · Find new** | Refresh the signed-in directory, versions and availability. The first full scan can take a few minutes. |
| **⌘1 through ⌘5** | Jump to Overview, All plugins, Compare, Saved setups or History. |
| **Keep on both** | Star just the plugins you care about. **Star installed** starts with every enabled account plugin. |
| **Automatic checks** | Pause checks, start at login, show the menu bar icon or hide plugin names in alerts. |
| **More actions** | Export a CSV of the inventory or explore the interactive demo. |

## What a result means

- **OpenAI** comes from an exact publisher name match in the supported Codex marketplaces. Account plugins and components bundled with the Mac app have separate counts.
- **Installed** means Codex reports installed and enabled. A connected service may still need sign-in. Click a name to see its package, versions and whether it was installed by default.
- **New to you** means the listing first appeared for this account. Rollouts, workspace policies and subscription changes can affect visibility. Plugin Check cannot determine a global release date.
- **No longer installed** and **no longer listed** are separate events. The app waits for a complete catalog before sending either alert. The first scan for each account stays quiet.
- **Web** opens a page previously matched to that entry and publisher. **Details** shows the local record when there is no verified page. A default plugin can be real even if public search cannot find it.

Closing the window keeps automatic checks running while enabled. Quitting stops them. The app refreshes the active catalog on detected account changes and daily while it runs. Other accounts show the time of their last saved scan. Plugin Check never switches accounts or signs you in.

## How it works

SwiftUI and AppKit provide the window, menu bar, Dock badge and notifications. A small Python standard-library helper talks to the local [Codex app server](https://learn.chatgpt.com/docs/app-server) over standard input and output. The plugin calls use an experimental interface. A future Codex release may change what works. The live inventory was tested with Codex 0.177.4 on Apple silicon. The Intel demo also ran under Rosetta on Apple silicon.

The app keeps account history on your Mac. No analytics service, developer backend or plugin account list ships with the app. See [what stays local](docs/PRIVACY.md), [how to test and contribute](CONTRIBUTING.md) and [the official ChatGPT plugin guide](https://help.openai.com/en/articles/20001256-plugins-in-chatgpt).

Created by **habbylabby737**. Independent community software. OpenAI has no affiliation with or sponsorship of this project.
