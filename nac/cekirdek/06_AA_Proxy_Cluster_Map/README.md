# 06 — AA Proxy Cluster Map

The phone's navigation on the instrument cluster. Installation and removal are described in the [main README](../README.md).

## On the cluster

**Full view.** The phone's map across the cluster. The next maneuver, the lanes and the arrival time are on the cluster's own navigation widget on the right:

<img src="images/full-view.webp" width="100%" alt="Full view: the phone's map across the cluster, the maneuver on the right">

**Personal view.** The map in the window of the right dial, with the maneuver above it; the music on the left:

<img src="images/personal-view.webp" width="100%" alt="Personal view: the map in the right dial, the music on the left">

**Driving view.** The map in the right dial next to the driving assistance picture:

<img src="images/driving-view.webp" width="100%" alt="Driving view: the map in the right dial next to the car">

All three photos: Android Auto with Google Maps.

## What it does

- **Android Auto and CarPlay.** The map from the phone appears on the instrument cluster with both Android Auto and CarPlay.
- **Factory maneuver cards with Android Auto and CarPlay.** Next to the map, the cluster shows the factory turn-by-turn cards for the next maneuver. With CarPlay this needs the iPhone on a cable: wireless CarPlay (feature 02) shows the map without these cards. Apple Maps and Google Maps give their maneuvers to the car, Waze on CarPlay does not: with Waze there is only the map.
- **Cluster type.** During installation the feature asks which instrument cluster the car has: CIROCCO or Visteon. This choice sets how the picture fits the cluster. Both have been tested. If the map or the car marker is not where it should be, see [If the picture is not in the right place](#if-the-picture-is-not-in-the-right-place).

## Bases: ready-made looks of the picture

A base is a ready-made settings file that sets how the map is laid out on the cluster. The bases are in the folder `bases/`:

| Base | Look on the cluster |
|---|---|
| `base-cirocco` (the default) | for the CIROCCO cluster of 3008, 5008 and 508; maneuvers on the cluster's own navigation widget, the apps' own maneuver cards stay out of the picture |
| `base-visteon` | for a Visteon cluster, and for a CIROCCO that shows the whole picture (DS7): the picture takes all 480 rows; maneuvers on the cluster's own navigation widget, the apps' own maneuver cards at the top stay in the picture |
| `base1` | the apps' maneuver card at the top in the middle, under the cluster's "brow" |
| `base2` | Waze: both cards on the right, one above the other, the car marker in the middle |
| `base3` | Google Maps: a big card on the right, the car marker on the left; Waze: the maneuver card at the top, the arrival card at the bottom |

**To change the base,** run the installer again with the base's name (the file name without `.config`):
```
sh 06_AA_Proxy_Cluster_Map/install.sh base=base3
```
`base=cirocco` and `base=visteon` work too. Then reboot the NAC with the phone unplugged. If the installed settings were edited by hand, the installer keeps them next to the new ones as `config.before-base`.

## Your own layout

The settings live on the NAC in `/opt/nac-unchained/features/06-aa-cluster-map/config`. For Android Auto the main line is `PICTURE`: it tells the phone where on the cluster it must not put its cards and how large to draw everything. CarPlay has a line of its own, `CARPLAY_PICTURE` (next section).

- `inset_top`, `inset_bottom`, `inset_left`, `inset_right` — margins the apps keep their cards and the car marker out of (the cluster's brow, the dials).
- `density` — the size of everything the app draws: a larger number means larger text and icons and less map.
- `theme` — `0` as the phone decides, `1` light, `2` dark.

Two examples:

```
# Wide map, cards at the sides (base3):
PICTURE="height_margin=124 inset_top=50 inset_bottom=0 inset_left=0 inset_right=0 density=150 theme=2"

# Narrow middle part between the dials, larger look (base-cirocco):
PICTURE="inset_top=0 inset_bottom=8 inset_left=162 inset_right=162 density=130 theme=2"
```

Each base also has its own `SRC_FULL` line: the part of the phone's picture shown on the cluster. Change it together with `PICTURE`. The easiest way is to start from the base file closest to what you want.

The apps choose their layout by the width left between the side margins. Google Maps moves its big card to the right when the map is wide enough. Waze puts both cards on the right only on a very wide map.

After a change to `PICTURE`, unplug the phone and plug it in again: the phone reads the line at the start of a session. After a change to any other line, run the command below and reboot the NAC with the phone unplugged:
```
sh /opt/nac-unchained/features/06-aa-cluster-map/feature-apply.sh
```
A line with an unknown word or a number out of range is refused as a whole, and the phone then draws its full picture.

## If the picture is not in the right place

Find what you see in the table and change only that. The lines go into the `config` described above.

| What you see | What to change |
|---|---|
| The map fills only the upper part of its area | Install with `base=visteon`. Some CIROCCO clusters need it too (confirmed on a DS7). |
| Android Auto: the car marker or the arrival card is too low or hidden | `inset_bottom` in the `PICTURE` line. A larger number moves them up. |
| CarPlay: the car marker is too low or hidden | The `CARPLAY_PICTURE` line. `PICTURE` does nothing with CarPlay. |
| Visteon: the cluster draws a second arrow over the map | No setting of 06 removes it, see below. |

These numbers worked in owners' cars:

```
# Android Auto. 508: inset_bottom=60 with Google Maps, 100 with Waze. Corsa F: 80.
PICTURE="inset_top=0 inset_bottom=60 inset_left=162 inset_right=162 density=130 theme=2"

# CarPlay. Visteon, two cars:
CARPLAY_PICTURE="w=800 h=480 pw=155 ph=87 sx=160 sy=60 sw=480 sh=360"
```

**CarPlay.** `sx`, `sy`, `sw` and `sh` are the left edge, the top edge, the width and the height of the area where the iPhone keeps the car marker, inside its 800x480 picture. A smaller `sh` moves the marker up. After a change run `feature-apply.sh` and reboot, as described above. For a 508 there are no confirmed numbers yet: start with the same line and, if the marker is still too low, try `sh=320`.

**The second arrow on Visteon.** To remove it, you need to telecode your instrument cluster.

If you have found numbers that look better, please share your `config` and the model of your car.

06 replaces the older [04 — Cluster Nav From Phone](../04_Cluster_Nav_From_Phone). The two are never installed together.
