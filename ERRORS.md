# ChargerBar error codes

Every error ChargerBar shows has a code like `CB-201`. Find your code below to see
what happened and what to try.

**Getting help from an AI assistant:** click **Copy Error Details** in the alert, then paste it into your assistant
together with a link to this page (or its plain-text version:
https://raw.githubusercontent.com/jonpikereally/ChargerBar/main/ERRORS.md). The
details include the code, what went wrong, and your ChargerBar and macOS versions.

Where errors show up:

- **Alerts** show the code, plus **Copy Error Details** and **Open Error List**
  buttons. Hovering over the error text points you here.
- **Background problems** appear as a **⚠️ Problem CB-xxx** row in the menu.
- **The installers** (install.sh, Install ChargerBar.command) print their code in
  the Terminal window.
- Every error is also logged to `~/Library/Application Support/ChargerBar/errors.log`.

## Updates (1xx)

| Code | What happened | What to try |
|---|---|---|
| CB-101 | No update source is set. | Set one with **Update Source…** in the menu, or leave it empty to use the built-in source. |
| CB-102 | The update source isn't a web link or a file path. | Fix it with **Update Source…**, or empty it to use the built-in source. |
| CB-103 | Couldn't reach the update source. | Check your internet connection and try again. |
| CB-104 | The update server returned an error. | Try again in a few minutes. If it keeps happening, download the latest version from GitHub. |
| CB-105 | The update information is damaged or in the wrong format. | The published update is broken. Download the latest version from GitHub instead. |
| CB-106 | Couldn't download the update. | Try again in a few minutes, or download the latest version from GitHub. |
| CB-107 | Couldn't unpack the downloaded update. | Download the latest version from GitHub instead. |
| CB-108 | The downloaded update doesn't contain ChargerBar. | Download the latest version from GitHub instead. |
| CB-109 | The downloaded update is a different app. | Download the latest version from GitHub instead. |
| CB-110 | The downloaded update is damaged. | Download the latest version from GitHub instead. |
| CB-111 | Couldn't start installing the update. | Make sure ChargerBar is in ~/Applications and that the folder isn't locked, then try again. |
| CB-112 | Installing the update failed, so the previous version was kept. | Make sure ChargerBar is in ~/Applications and that the folder isn't locked, then try again. |
| CB-113 | The download was an older version than the update announced, so nothing was installed. | GitHub was still serving a cached copy. Wait five minutes and choose Check for Updates again. |

## Reading the Mac's power information (2xx)

| Code | What happened | What to try |
|---|---|---|
| CB-201 | This Mac doesn't report any power information (no battery or charger controller was found). | ChargerBar needs a MacBook (Apple silicon). Desktop Macs have no battery or charger ports to report. |
| CB-202 | This Mac doesn't report per-port charger information, so only the charger in use can be shown. | Per-port details come from Apple silicon MacBooks. On this Mac ChargerBar can still show the charger in use and the live power draw. |

## Login item (4xx)

| Code | What happened | What to try |
|---|---|---|
| CB-401 | Couldn't change Open at Login. | Add ChargerBar yourself in **System Settings → General → Login Items**. |

## Installers (6xx)

| Code | What happened | What to try |
|---|---|---|
| CB-601 | The installer couldn't copy ChargerBar into ~/Applications. | Check that ~/Applications exists and isn't locked, then run the installer again. |
| CB-602 | The installer couldn't sign ChargerBar for this Mac. | Install Apple's Command Line Tools (`xcode-select --install`) and run the installer again. |
| CB-603 | ChargerBar was installed but couldn't be opened. | Open ChargerBar from ~/Applications yourself. |

## Anything else (9xx)

| Code | What happened | What to try |
|---|---|---|
| CB-999 | Something unexpected went wrong. | Try again. If it keeps happening, copy the details and ask for help. |
