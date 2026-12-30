# DriveCheck verification

## Safeguards

The app has a built-in folder navigator so a general file picker never needs to generate previews. It launches a separate scan worker through the macOS sandbox utility. The bundled policy denies filesystem writes, networking, forks and regular file data reads under both the requested location and the user's CloudStorage directory. Folder arguments go to the process as separate parameters.

Before handling any path, the worker sets the Darwin dataless materialization policy to off for both process and thread and checks the result. It only opens directories, with no-follow and directory-only flags. It checks directory identity before and after opening, skips dataless folders, and uses descriptor-relative metadata reads for entries. No preview, file hash, copy, purge, sync command, file opener or URL handler runs in the worker. Selecting one file separately requests a named Google Drive item-ID attribute, with a second file identity check. That attribute is an implementation detail and can be missing.

The worker counts 512-byte allocation units and uses the dataless flag independently of size. It skips symbolic links and other volumes, counts hard links once, includes hidden files in scans and excludes hidden folders from the picker. Limits include 120,000 entries, 24 MiB of relative path data, 62 nested levels and a time budget. Review omissions on a partial scan. Scan a smaller folder if a limit is reached.

The protection is scoped to DriveCheck's worker. It does not freeze Google Drive for desktop, other apps, macOS or concurrent changes. The OS utility is deprecated and may disappear. Failure to launch it blocks scans. See [Apple’s explanation of dataless files](https://developer.apple.com/documentation/technotes/tn3150-getting-ready-for-data-less-files).

## Repeatable tests

Run `./Tests/run.sh` on the built app, or pass the path of an installed app as the only argument. It checks the signature, storage classification, cancellation, stale replies, upload comparisons, filtering, and the actual packaged worker. It verifies that the protected environment refuses regular-file read and write opens on a throwaway local fixture. It checks sparse files, Unicode names, hard links, links to folders, circular links, missing names and a named test attribute. The interface test runs without displaying a window or changing the frontmost application. The test data and preview are synthetic.

## Live audit, opt in only

Choose an absolute path beneath the streamed Google Drive account in your Library. Avoid a folder currently being edited. In Terminal, set `APP` to your installed DriveCheck bundle and `FOLDER` to a specific local folder path. Avoid wildcards.

```sh
python3 Tests/Audit.py "$APP" "$FOLDER"
"$APP/Contents/MacOS/DriveCheck" --scan "$FOLDER"
```

The first command compares a separate metadata census before and after the app inventories the folder. The independent reader runs under the same read and write restrictions with its own no-materialization policy. File names are compared using temporary hashes in memory. The output includes counts, logical sizes, allocated blocks, flags, missing paths and changes only. It prints no paths on a successful scan. An exit status of 2 flags a difference, incomplete comparison or changed folder. Investigate before drawing conclusions. Other activity can change results. Repeated observations cannot detect an unrelated transient transfer that leaves all metadata unchanged.

The second command prints a private aggregate report without the names. Use `--help` for other commands. Account discovery, inventory, folder and identity outputs contain private metadata. Keep these outputs local.

## Scripted comparison

`--verify FILE` accepts a bounded JSON object over a pipe only, with a string `original` for the original SHA-256 and a `drive` object containing `id`, `size` as a string and `sha256Checksum`. Include `trashed` when available. The supplied item ID must match the local Drive item ID. The original digest must come from an independent, trusted source. Never generate it by opening a placeholder. Status 0 means matching supplied evidence, 2 means a different or unverifiable result, and 1 means a blocked check or invalid input. An upload comparison does not test whether a cloud copy will remain available.
