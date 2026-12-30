<img src="docs/icon.png" width="96" alt="">

# Pocket Mover

A small Mac app that moves files from a DJI Osmo Pocket to a folder without damaging them. Open it, and it copies everything, compares every copy with the camera, removes the originals and ejects the Pocket.

<img src="docs/moving.png" width="580" alt="Pocket Mover while it compares 60 copied files with the camera">

## Why this exists

On one Mac, every way of copying large videos from an Osmo Pocket 4P over USB produced damaged files. The copies had the right names and sizes, and no app reported an error. The recordings on the camera were fine.

The setup was a MacBook Pro with an M1 Pro chip, macOS 27.3.1 (26C91) and the internal storage of an Osmo Pocket 4P. Measured on 28 December 2026 with 60 files (8.9 GB):

| Test | Undamaged |
|---|---|
| Finder copy from the Pocket | 0 of 60 files |
| Finder copy, other cable and other port | 4 of 60 files |
| Finder copy of 1.2 GB from the Mac's own disk | all files |
| One 217 MB video read from an exFAT disk image, without USB | 16 of 16 reads |
| Finder copy from an Osmo Nano on the same Mac and port | 15 of 15 files (1.1 GB) |

The same file read differently each time. The damage came in 128-byte pieces, always in the first 4 KB of a 128 KB block. How the file was read made the difference. This is the 217 MB video, read right after the camera was mounted again:

| Read method | Damaged pieces per read |
|---|---|
| Normal read through the file cache | 140 to 158 |
| 8 MB at a time, without the cache | 55 to 78 |
| 1 MB at a time, without the cache | 0 to 31 |
| 64 KB at a time, without the cache | 0 in every read |

`cp`, `ditto` and `rsync` also produced damaged copies.

**The cause is not known, but the tests point to the Pocket 4P.** An Osmo Nano on the same Mac and port was read without a single error, with every read method. The Pocket was also read about twice as fast as the Nano (900 against 430 MB/s), so the Mac could still play a part at high speed. Whether other Pocket 4P cameras do this is open: only one was tested, and we found no public report of the same problem. If you see it too, please [open an issue](../../issues) with your camera, Mac and macOS version.

### Retest after a factory reset

On 29 December 2026 the same camera was factory reset and tested again. The Mac had not been restarted since the tests above, and macOS, USB port and link speed (10 Gb/s) were the same.

| Test | Damaged |
|---|---|
| A new recording and its preview (85 MB): Finder, `cp`, `ditto`, `rsync` and the four read methods, 5 times each | 0 of 40 trials |
| 62 files of random data (4.4 GB) written to the internal storage: Finder folder copy, `cp -R` and the first three read methods, 3 times each | 0 of 15 trials |

The damage did not come back, which again points to the camera. It does not show which part of the reset mattered (the settings, a new format or a restart), or that the fault stays away. Long recordings, a nearly full camera and the SD card were not retested. If you try a reset yourself, move your recordings off the camera first.

### Check your own camera

Get the checksum of a large video, mount the camera again to clear the cache, and get the checksum a second time:

```bash
diskutil list external
shasum -a 256 "/Volumes/Pocket4P/DCIM/DJI_001/YOUR_VIDEO.MP4"
diskutil unmount disk6s1 && diskutil mount disk6s1
shasum -a 256 "/Volumes/Pocket4P/DCIM/DJI_001/YOUR_VIDEO.MP4"
```

Replace `disk6s1` with your camera's disk from the first command. Two different checksums mean that the files arrive damaged. With the Pocket above, three tries gave three different results.

Two equal checksums only count if the second read came from the camera and not from the Mac's memory. Run `iostat -Id disk6` before and after the second `shasum`: the `MB` column must grow by about the size of the video.

## Install

You need macOS 14 or later and Xcode or its command line tools.

```bash
git clone https://github.com/cjonesde/pocket-mover.git
cd pocket-mover
./install.sh --folder "/path/to/your/folder"
```

This builds the app, puts it in `~/Applications` and adds an icon to your Desktop. Leave out `--folder` to choose the folder in the app. Add `--no-desktop` to skip the icon.

macOS asks once for access to the camera, to your folder and for notifications. Allow all three.

## Use

1. Connect the camera and choose file transfer on its screen.
2. Open Pocket Mover. It starts on its own.
3. Unplug the camera when the app says so. You also get a Mac notification when everything has worked.

Turn on **Keep originals on the camera** to copy without removing anything. You can change this until the comparison is done.

Turn on **Close when done** to close the app five seconds after a successful move. It stays open if a file is still on the camera, if the camera could not be ejected or if a file disappeared before its upload. The app remembers this setting.

## How it keeps files safe

1. **Copy.** It reads the camera in 64 KB pieces without the file cache and saves to a private folder, so your cloud folder never sees a half-finished file.
2. **Compare.** It mounts the camera again, which clears the cache, and reads every file a second time. The SHA-256 checksums of the second read and of the saved copy must match. If not, it copies the file again, up to three rounds in total.
3. **Place.** It puts the file into your folder and checks it there. It never overwrites a file. If the folder or a subfolder already has the same file, it does not add a second one.
4. **Remove.** It deletes an original only after all of this, and only if the file on the camera has not changed. Files that fail stay on the camera, and the app tells you.
5. **Eject.** It ejects the internal storage and the SD card.

### Cloud folders

A cloud app can drop a file before it is uploaded. If your folder belongs to Google Drive, iCloud Drive, OneDrive or a similar service, Pocket Mover keeps a safety copy on the Mac until macOS reports the upload as done. On the same disk, safety copies take almost no extra space.

The app removes finished safety copies while it is open. If a file disappears before its upload is done, the app tells you and keeps the copy.

Turn off **Keep safety copies until uploaded** if you do not want them. The app then removes each copy as soon as the file is in your folder and gone from the camera. It still keeps a copy if the file has disappeared from your folder, because that copy may be the last one.

Copies can remain if the app closes before the upload is done or stops in the middle of a move. The next launch removes them, except those that still wait for their upload while the option is on.

## Limits

- It has been tested with an Osmo Pocket 4P and an Osmo Nano. It recognises cameras by DJI's USB vendor ID, so other DJI cameras that appear as a disk should work.
- The window shows a drawing of the connected camera: Osmo Pocket 1 to 4P, Osmo Action 1 to 6, Osmo Nano, Osmo 360 and 360 II. A newer model gets the drawing of the latest one in its series, and any other DJI camera gets a plain one. Only the names of the Pocket 4P and the Nano were checked on real cameras.
- It moves everything in the camera's `DCIM` folder, including `.LRF` previews and `.WAV` sound files.
- If the camera itself recorded a damaged file, the app copies it as it is.

## Development

```bash
swift test
POCKET_MOVER_DISK_TESTS=1 swift test
./scripts/render-assets.sh
```

The second command also tests with a temporary exFAT disk image. The third one renders the icon, every screen and every camera.

Quit Pocket Mover before you test a camera by hand. While it waits for a camera, it starts moving files as soon as one mounts.

To try the app without changing your settings or the camera's files:

```bash
"$HOME/Applications/Pocket Mover.app/Contents/MacOS/PocketMover" -destination /tmp/test -keepOriginals YES
```

## Licence

[MIT](LICENSE). This project is not affiliated with DJI.
