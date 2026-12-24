# 10 — Misc Stuff

Small improvements for the phone's music on the instrument cluster, each with its own switch. All of them are on after the installation. Installation and removal are described in the [main README](../README.md).

| Switch | Stock | Switched on |
|---|---|---|
| `CARPLAY_TEXT` | CarPlay: "iPod" and an empty note on the cluster | title, artist and album. The source is still named "iPod" |
| `CARPLAY_COVER` | CarPlay: no cover on the cluster | the cover is there too (only together with `CARPLAY_TEXT`) |
| `COVER_FRESH` | iPhone: the first cover since the phone was connected stays | the cover changes with the track, on the cluster and on the NAC's Music screen |
| `AA_TRACK_TEXT` | Android Auto on an old (pre-facelift) cluster: only the cover | title, artist and album too. The source is named "USB" |

**The first three need the iPhone on a cable.** In wireless CarPlay (feature 02) the iPhone gives the NAC no track data, so there is nothing to show.

## Switches

They are in `/opt/nac-unchained/features/10-misc-stuff/config` on the NAC (`1` = on, `0` = off). After a change:

```sh
sh /opt/nac-unchained/features/10-misc-stuff/feature-apply.sh
```

and reboot the NAC. To see what is on:

```sh
sh /opt/nac-unchained/features/10-misc-stuff/feature-apply.sh --status
```

## `AA_TRACK_TEXT` — Android Auto track text on an old cluster

Pre-facelift instrument clusters show only the cover for Android Auto music. With this switch they show the title, album, artist and cover:

<img src="images/aa-track-text-508.jpg" width="60%" alt="Android Auto track on the cluster of a Peugeot 508 II: cover, title, album and artist under the label USB">

- The source is called **"USB"** on the cluster: old clusters have no label and no text lines for Android Auto.
- **A new cluster shows the track with and without this switch.** There it changes the name of the source, "USB" instead of "Android Auto", and the short track line shows the artist after the title instead of the album. To get the stock look back, run these one by one:

  ```sh
  sed -i s/^AA_TRACK_TEXT=1/AA_TRACK_TEXT=0/ /opt/nac-unchained/features/10-misc-stuff/config
  ```
  ```sh
  sh /opt/nac-unchained/features/10-misc-stuff/feature-apply.sh
  ```
  ```sh
  reboot
  ```
- Tried on a Peugeot 508 II SW (2019), with the phone's Bluetooth media audio **off**. Not yet tried with it on.

## How it works

Every switch changes exactly one byte of a stock file and puts the stock byte back when it is off.

| Switch | File | What the byte does |
|---|---|---|
| `CARPLAY_TEXT` | `/usr/bin/ExportController` | the number under which the NAC announces CarPlay to the cluster: `9` → `3`, the one its track data is sent under |
| `CARPLAY_COVER` | `/usr/bin/ExportProtocol` | a cover file without an extension (an iPhone's has none) is converted for the cluster instead of being refused |
| `COVER_FRESH` | `/usr/lib/libiap.so` | the NAC takes the file with the current cover instead of `0_artwork`, which keeps the first one |
| `AA_TRACK_TEXT` | `/usr/bin/ExportProtocol` | the code of Android Auto for the cluster: `14` → `06` |

A place is recognised by the size of the file and the checksum of the 32 bytes around it. If anything else is there, nothing is written and the installer says so.

## Good to know

- **Install 06 from the same release.** An older 06 does not recognise the file that `COVER_FRESH` changes and switches the CarPlay maneuvers off. The installer warns about it.
- **You have the version from pull request 58?** Install this one over it. Your `AA_TRACK_TEXT` stays as it was.
- **You tried the branch of pull request 10?** The installer removes its features 10 and 12 and takes their place. Its feature 11 is part of 05 now: remove it with `sh 11_CarPlay_Map_Drag/uninstall.sh` of that branch, then install 05.
- **Every cover stays in the NAC's memory until the next reboot,** up to 270 KB each: the stock program does not close the picture file. Without this feature that already happens with Android Auto, and with `CARPLAY_COVER` it happens with CarPlay too.
- A real iPod and CarPlay have the same name on the cluster.

## Thanks

- [iharkh](https://github.com/iharkh): the CarPlay text and covers ([PR 10](https://github.com/Omelnyk55/nac_unchained/pull/10)).
- [Legioner23](https://github.com/Legioner23): Android Auto on old clusters ([issue 50](https://github.com/Omelnyk55/nac_unchained/issues/50)), the first version of this feature and the test on a 508 ([PR 58](https://github.com/Omelnyk55/nac_unchained/pull/58)).
