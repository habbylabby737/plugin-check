# What stays on your Mac

## Sign-in and network access

Plugin Check does not ask for a password or API key. It starts an installed Codex executable and uses the current ChatGPT sign-in. Codex handles authentication and network requests to OpenAI. Opening a web listing uses your default browser, which can be signed in to another account.

The watcher checks file metadata such as modification times and file numbers for the standard Codex authentication file and plugin cache directories. It does not open the authentication file or read plugin code. A signal triggers a check through Codex. On Macs with a different sign-in layout, automatic detection can take longer. **Check now** is available at any time.

The account service returns an email and may return a workspace name. The app holds those in memory, hides the email until you use the eye control, and shows the target in the install confirmation. The app does not save the email or workspace name in its inventory. Local account keys are derived from a hash of the user and workspace identifiers. Treat them as sensitive pseudonyms.

## Local storage

| Location | Contents |
| --- | --- |
| `~/Library/Application Support/Plugin Check/accounts.json` | Numbered accounts, catalog names and IDs, install state, listing metadata, versions, dates, unread changes and up to 200 history entries per account. |
| `monitor.json` and `scan.lock` in the same folder | Last monitor status and a lock to prevent overlapping inventory writes. |
| macOS app preferences | Saved setups and their titles, stars, monitoring choices, menu bar setting and window preferences. |
| Notification Center | The account number, change count and plugin names by default. Use **Hide plugin names in future alerts** to omit the names. Older delivered alerts can remain in Notification Center. |

The files are local, unencrypted app data. Other software with access to your macOS user files and your backups may include them. Anyone sharing the same macOS login may be able to view the inventory.

To start over, quit Plugin Check and move its Application Support folder somewhere private. That also resets the history used to recognize changes. You can remove saved setups individually from the **…** menu in Saved setups. Removing a setup leaves installed plugins alone.

## Optional startup at login

**Start in the background at login** is off by default. Enabling it writes one local file at `~/Library/LaunchAgents/io.github.plugincheck.mac.start-at-login.plist`.

At graphical sign-in, this job checks whether the installed copy is running. If needed, it opens `/Applications/Plugin Check.app` in the background once. The file contains the app identifier, the fixed path and the launch instructions. It contains no ChatGPT account details, plugin data or credentials. The setting does not unpause monitoring or grant notification permissions.

Turn off the switch to remove the matching file. If the app has already been deleted, use Finder’s **Go → Go to Folder** with `~/Library/LaunchAgents`, inspect the file above and move just that file to the Trash. Changes apply at the next sign-in. A different file at the same path or a symbolic link is left alone by the app.

## Exports and imports

- **Setup JSON** contains the format number, plugin names and catalog IDs. It omits the label you chose, dates, versions, login details and permissions.
- **Inventory CSV** contains plugin names, source, status, versions, setup summary and web check dates. It omits the account label, email and account key.
- **Both** reveal which tools you use. Review the file before sharing it.
- Imported files are size limited. Duplicate IDs, invalid formats and malformed entries are rejected. A name or ID mismatch stays unselectable. Imported content never supplies commands, installation policy or web links.

## When anything can change

Scanning only reads the inventory and saves local state. The install shortcut is limited to explicitly selected, unambiguous skills-only entries. It refreshes details and checks the account before invoking the Codex CLI for each selection. It checks the resulting installation afterward. Stay on the same account until the operation finishes. These checks and the installation are separate operations. A sign-in change during the CLI call cannot be made atomic.

An error stops the remaining selections. Earlier successful installations stay in place. Run **Check now** before retrying an uncertain result. Connections, permissions, onboarding, hooks, servers and other complex setup belong in ChatGPT.

## Public project

The repository uses fictional account states for examples, tests and screenshots. The bundled page-check table contains dated hashes of listing identities with page versions and opening behavior. It does not preload any account’s installation state. The app has no analytics endpoint or crash upload service of its own.

Please keep account exports, support files, access tokens, logs and private screenshots out of public issues and pull requests.
