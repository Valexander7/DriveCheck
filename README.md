<p align="center">
  <img src="Docs/Icon.png" width="92" height="92" alt="">
</p>
<h1 align="center">DriveCheck</h1>
<p align="center">
  <strong>How much space does Google Drive really use on your Mac?</strong><br>
  Compare file size with space on disk. Spot online files that still take up room.
</p>
<p align="center">
  <a href="https://github.com/Valexander7/DriveCheck/releases/latest/download/DriveCheck.dmg"><img src="Docs/Download.svg" width="264" height="50" alt="Download for Mac"></a><br>
  macOS 14 or later · Apple silicon and Intel · Free and open source<br>
  <a href="https://github.com/Valexander7/DriveCheck/releases/latest/download/DriveCheck.zip">ZIP download</a> · <a href="https://github.com/Valexander7/DriveCheck/releases/latest">Release notes and checksums</a>
</p>

## Install in three steps

1. [Download DriveCheck.dmg](https://github.com/Valexander7/DriveCheck/releases/latest/download/DriveCheck.dmg) and open it.
2. Drag **DriveCheck** onto **Applications** and eject the disk image.
3. Open **DriveCheck** from Applications. Pick a Google Drive folder and click **Scan this folder**.

You need Google Drive for desktop running in **Stream files** mode. No Terminal, separate DriveCheck account or Google sign-in inside the app is required.

**First open** · This build is locally signed and has not been notarized by Apple. macOS may block it. If you trust this release, follow [Apple’s first-open instructions](https://support.apple.com/en-us/102445) in System Settings → Privacy & Security. Keep system security enabled.

<p align="center">
  <img src="Docs/DriveCheck.png" width="656" alt="Sample recording folder with 61.53 GiB of files using 19.53 GiB on the Mac">
</p>

**Read-only by design.** The scanner runs with network access, writes and file-content reads blocked for the selected folder. It skips online-only directories and links. It stops if the protections cannot start. The screenshot uses invented files.

## Find what uses space

1. Start Google Drive for desktop in streaming mode. Open DriveCheck and pick an account. Open **My Drive** and browse to a project. You can also paste the folder path with **Go to folder**.
2. Choose **Scan this folder**. The two numbers are allocated local blocks and the sum of file sizes. They use binary units, so the labels may differ from Finder.
3. Choose **Online + local** to see placeholders that still use space. **Using space** includes every file with allocated blocks. Search matches folder and file names. The footer shows the selection total.
4. Select a file to see its exact byte counts and optional upload comparison. **Read-only** explains the results. Click the skipped count or partial scan warning to see omissions.

Command-R refreshes the view. Command-[ goes back. Stop cancels a scan. Closing the window clears the results and leaves the menu bar icon available. Click the icon to reopen or use Command-Q to quit. No login item, automatic scan, Google credentials or analytics.

## Reading the results

| Label | What macOS reported |
| --- | --- |
| Online only | A dataless placeholder with no allocated blocks |
| Online + local | A dataless placeholder with some allocated blocks. These may include cached bytes or metadata |
| On this Mac | Allocated blocks without the dataless flag |
| Unclear | A nonempty file with no allocated blocks or placeholder flag. Sparse files can look this way |
| Empty file | Zero bytes and zero blocks without the placeholder flag |

This is a snapshot. The folder can change during or after a scan. Storage accounting is per file. Clones may share blocks, tiny files may occupy a full block and separate provider caches are outside the tree. A cloud account can contain files or folders invisible on this Mac. The totals cannot tell you how much space you could reclaim. **Never use this report as permission to delete a file.**

## Compare an upload

Local storage alone cannot establish whether Google has the right version. A comparison needs both the SHA-256 recorded for the original and a recent Google Drive metadata record for the selected file. DriveCheck never hashes the Drive file or contacts Google.

Open the file's details, select **Compare fingerprints**, then paste both values. **Copy lookup request** puts a request and the selected file ID on the clipboard only when pressed. Use it only with a trusted tool that can read your Drive metadata. Nothing is sent by the app. Do not paste passwords, access tokens or file contents.

The [Google Drive files resource](https://developers.google.com/workspace/drive/api/reference/rest/v3/files) provides the file ID, size as a byte string, and SHA-256 where available. DriveCheck also understands the connector field `sha256_checksum`. The selected ID and size must agree, and records explicitly marked as trashed are rejected. A positive result covers the supplied fingerprint and that reported version only. This offline check relies on the metadata you supply. It cannot authenticate the response or guarantee a backup. Missing IDs, Google Docs, shortcuts, stale records and missing hashes may prevent verification. Comparison results are cleared when the report closes or refreshes.

## Help fund Apple notarization

Our first goal is **US$99** for one year of the [Apple Developer Program](https://developer.apple.com/programs/enroll/). Membership would let us sign DriveCheck and submit it to Apple for notarization. On Macs with default settings, an approved build would show the standard first-open confirmation instead of blocking the app.

[Sponsor DriveCheck on GitHub](https://github.com/sponsors/Valexander7) · DriveCheck is free and open source.

## Build and test

macOS 14 or later, Apple Command Line Tools with a modern Swift compiler, and the built-in `sandbox-exec` utility. Python 3 is used for development tests only. No package downloads. Build from a local checkout outside the Drive folder.

```sh
./build.sh
./Tests/run.sh
```

The build creates a locally signed app for your current Mac architecture in `.build/DriveCheck.app`. Use `./build.sh --universal` for both architectures. `./package.sh` builds, tests and verifies a disk image and ZIP. For the optional Finder icon layout, install `ds-store==1.3.2` in a separate Python environment before packaging.

The [verification guide](Docs/Verification.md) explains the file guards, limitations and opt-in comparison with a live folder. To contribute, use synthetic test cases only. Never include private filenames, account names, IDs, fingerprints or raw inventory output in a public issue. Code and original artwork are available under the [MIT license](LICENSE).
