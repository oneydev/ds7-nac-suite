// DS 7 Crossback (NAC Wave 4 / 44.07.33.32) — v2 Ultra Ince Fume Cam & Elmas Ses Cubugu
// Orijinal AUDIO_0008SkinLogic.qml (MD5: b866b50460a58190944f82a122725156) tabanlidir.
// mount --bind + nacu21-guard.service ile calisir; diskteki stok dosya degistirilmez.
// Saf QtQuick 2.0 (ekstra QML modulu gerektirmez, sifir kayma, 140 ms akici animasyon).
import QtQuick 2.0
import UiKit 1.0
import AudioApi 1.0

Screen {
    id: container

    height: Style.ambiance.fcb_header_height + ScreenInfo.dpiPx(28)
    backgroundOpacity: 0

    property string assets: "file:///opt/nac-unchained/features/21-volume-popup/"
    property int vol: AudioApi.volumeValue
    property int vstate: AudioApi.volumeState
    property bool isMuted: (vstate === AudioTypes.VolumeStateType_Mute || vol <= 0)
    property real ratio: Math.max(0, Math.min(1, vol / 30.0))

    function iconFile() {
        var name = "volume";
        switch (vstate) {
        case AudioTypes.VolumeStateType_Phone:
            name = "phone"; break;
        case AudioTypes.VolumeStateType_VR:
            name = "voice"; break;
        case AudioTypes.VolumeStateType_Mute:
            name = "mute"; break;
        case AudioTypes.VolumeStateType_NAV:
        case AudioTypes.VolumeStateType_AAP_GUIDANCE:
            name = "guidance"; break;
        case AudioTypes.VolumeStateType_RINGTONE:
            name = "ringtone"; break;
        default:
            name = (vol <= 0) ? "mute" : "volume"; break;
        }
        return assets + name + (isMuted ? "-dark.png" : "-light.png");
    }

    function sourceTitle() {
        if (isMuted) return "M U T E D";
        switch (vstate) {
        case AudioTypes.VolumeStateType_Phone:
            return "P H O N E";
        case AudioTypes.VolumeStateType_VR:
            return "V O I C E";
        case AudioTypes.VolumeStateType_NAV:
        case AudioTypes.VolumeStateType_AAP_GUIDANCE:
            return "N A V I G A T I O N";
        case AudioTypes.VolumeStateType_RINGTONE:
            return "R I N G T O N E";
        default:
            return "M E D I A";
        }
    }

    Component.onCompleted: {
        if (typeof thisScreenID !== "undefined" && thisScreenID !== null) {
            thisScreenID.enableTransparency = true;
        }
    }

    Item {
        id: ds7Shell
        width: ScreenInfo.dpiPx(580)
        height: ScreenInfo.dpiPx(88)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom

        // Yumusak golge + yari saydam fume cam + fircalanmis altin cerceve (PNG katman)
        Image {
            anchors.fill: parent
            smooth: true
            source: container.assets + (container.isMuted ? "ds7-pill-muted.png" : "ds7-pill-bg.png")
        }

        // Ic hizalama kutusu (dis 16px golge payi icinde tam 548x56 kapsul alani)
        Item {
            id: innerBar
            anchors.fill: parent
            anchors.leftMargin: ScreenInfo.dpiPx(24)
            anchors.rightMargin: ScreenInfo.dpiPx(24)
            anchors.topMargin: ScreenInfo.dpiPx(16)
            anchors.bottomMargin: ScreenInfo.dpiPx(16)

            // 1. Sol sabit genislikli ikon yuvasi (sifir kayma)
            Item {
                id: iconSlot
                width: ScreenInfo.dpiPx(54)
                height: parent.height
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                Image {
                    id: ds7Icon
                    width: ScreenInfo.dpiPx(28)
                    height: ScreenInfo.dpiPx(28)
                    anchors.centerIn: parent
                    smooth: true
                    fillMode: Image.PreserveAspectFit
                    source: container.iconFile()
                }
            }

            // 2. Sag sabit genislikli rakam yuvasi (0-30 arasi 1 px bile kaymaz)
            Item {
                id: numSlot
                width: ScreenInfo.dpiPx(62)
                height: parent.height
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    id: volLabel
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: container.isMuted ? "#99C5A059" : "#F5F2EB"
                    font.family: Style.ambiance.font_4
                    font.pixelSize: ScreenInfo.dpiPx(24)
                    maximumLineCount: 1
                    text: container.isMuted ? "0" : container.vol
                }
            }

            // 3. Orta alan: Ustte tam ortali kaynak etiketi + altta ince parlayan altin bar & elmas
            Item {
                id: centerSlot
                anchors.left: iconSlot.right
                anchors.leftMargin: ScreenInfo.dpiPx(8)
                anchors.right: numSlot.left
                anchors.rightMargin: ScreenInfo.dpiPx(8)
                anchors.top: parent.top
                anchors.bottom: parent.bottom

                Text {
                    id: sourceLabel
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: ScreenInfo.dpiPx(4)
                    horizontalAlignment: Text.AlignHCenter
                    color: container.isMuted ? "#88C5A059" : "#D8BA7A"
                    font.family: Style.ambiance.font_4
                    font.pixelSize: ScreenInfo.dpiPx(10)
                    maximumLineCount: 1
                    text: container.sourceTitle()
                }

                // Slim track (4 px height — balanced vertical alignment inside pill frame)
                Rectangle {
                    id: track
                    width: parent.width
                    height: ScreenInfo.dpiPx(4)
                    radius: height / 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: ScreenInfo.dpiPx(5)
                    color: "#36FFFFFF"

                    // Akici 140 ms yumusak kayma animasyonlu parlak altin dolgu
                    Rectangle {
                        id: fillBar
                        height: parent.height
                        radius: parent.radius
                        width: container.isMuted ? 0 : Math.max(0, Math.min(track.width, Math.round(track.width * container.ratio)))
                        color: "#E2BE74"

                        Behavior on width {
                            NumberAnimation {
                                duration: 140
                                easing.type: Easing.OutCubic
                            }
                        }

                        // Ustte ince parlak fildisi-altin isik cizgisi
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: Math.max(1, parent.height / 2)
                            radius: parent.radius
                            color: "#FFF1CE"
                            opacity: 0.65
                        }
                    }

                    // Ucta sicak altin aurali 3D elmas kristal gosterge
                    Image {
                        id: diamondKnob
                        visible: !container.isMuted
                        width: ScreenInfo.dpiPx(28)
                        height: ScreenInfo.dpiPx(28)
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(-width / 2, Math.min(track.width - width / 2, fillBar.width - width / 2))
                        smooth: true
                        source: container.assets + "ds7-diamond-knob.png"
                    }
                }
            }
        }
    }
}
