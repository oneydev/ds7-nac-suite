// DS 7 Crossback (NAC Wave 4 / 44.07.33.32) — B.R.M. Clous de Paris Gece Bekleme Ekrani
// Orijinal HMI_StandByPanel_DS.qml (MD5: 99b1882dced64a373447a47b4fbda4bd) tabanlidir.
// mount --bind + nacu22-guard.service ile calisir; diskteki stok dosya degistirilmez.
// Ust klima cubugu (climateLoader), dokununca uyanma ve acilis splash'i %100 korunur.
import QtQuick 2.0
import UiKit 1.0

Item {
    id: root
    width: ScreenInfo.width
    height: ScreenInfo.height

    property string assets: "file:///opt/nac-unchained/features/22-standby-clock/"
    property real hourAngle: 305
    property real minuteAngle: 60
    property real secondAngle: 210

    function syncClock() {
        var now = new Date();
        var h = now.getHours();
        var m = now.getMinutes();
        var s = now.getSeconds();

        // Aracin kendi timeHandler.currentTime (orn. "22:10") varsa saat/dakikayi ondan al
        if (typeof timeHandler !== "undefined" && timeHandler !== null && timeHandler.currentTime) {
            var parts = String(timeHandler.currentTime).split(":");
            if (parts.length >= 2) {
                var ph = parseInt(parts[0], 10);
                var pm = parseInt(parts[1], 10);
                if (!isNaN(ph) && !isNaN(pm)) {
                    h = ph;
                    m = pm;
                }
            }
        }

        hourAngle = ((h % 12) + m / 60.0) * 30.0;
        minuteAngle = (m + s / 60.0) * 6.0;
        secondAngle = s * 6.0;
    }

    function formattedDay() {
        if (typeof timeHandler === "undefined" || timeHandler === null) return "";
        var raw = qsTranslate("NAVIGATION_3080", timeHandler.curentWeekDay);
        if (!raw) return "";
        var up = String(raw).toUpperCase();
        var spaced = "";
        for (var i = 0; i < up.length; i++) {
            spaced += (i > 0 ? " " : "") + up.charAt(i);
        }
        return spaced;
    }

    // Orijinal acilis karsilama ekrani (baslatma bitene kadar aynen korunur)
    Image {
        id: splashImage
        source: ScreenInfo.displayCategory === ScreenInfo.WHD ? "image://ambiance/../animation_whd/Welcome_Screen" :
                                                                ScreenInfo.displayCategory === ScreenInfo.HD ? "image://ambiance/../animation_hd/Welcome_Screen" :
                                                                                                               "image://animation/Welcome_Screen"
        asynchronous: false
        visible: hmiInternalApplicationMain.prInitializationDone ? false : true
    }

    Screen {
        id: standByscreen
        height: ScreenInfo.dpiPx(480)
        width: ScreenInfo.dpiPx(800)
        backgroundImage: hmiInternalApplicationMain.prInitializationDone ? "" : (configuration.prUniverseImagesSystemRepository + "/animation/Welcome_Screen.png")
        backgroundImageLoadAsync: false

        // Sadece bekleme ekrani gorunurken saniyede 1 kez calisir (kapaliyken %0 CPU)
        Timer {
            id: clockTick
            interval: 1000
            repeat: true
            triggeredOnStart: true
            running: standByscreen.visible && hmiInternalApplicationMain.prInitializationDone
            onTriggered: root.syncClock()
        }

        Component.onCompleted: root.syncClock()

        // Saf siyah gece zemini + Clous de Paris piramit doku + orta elmas ayirici + alt DS 7 imzasi
        Rectangle {
            anchors.fill: parent
            color: "#040406"
            visible: hmiInternalApplicationMain.prInitializationDone

            Image {
                anchors.fill: parent
                smooth: true
                fillMode: Image.PreserveAspectCrop
                source: root.assets + "standby-bg.png"
            }
        }

        // Dokununca bekleme modundan cik (orijinal davranis %100 korunur)
        MouseArea {
            anchors.fill: parent
            onClicked: standByMode.deactivateStandBy()
        }

        // Ust orta canli klima sicaklik cubugu (orijinal yapi %100 korunur)
        Item {
            id: climateBar
            height: ScreenInfo.dpiPx(55)
            width: ScreenInfo.dpiPx(320)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: 30
            objectName: "common_1302_Group_Climate"

            Item { id: climate_0002_Group_RFTA_BizoneTemp_MonozoneDist; objectName: "climate_0002_Group_RFTA_BizoneTemp_MonozoneDist" }
            Item { id: climate_0003_Group_RFT_BizoneTemp_MonozoneDist; objectName: "climate_0003_Group_RFT_BizoneTemp_MonozoneDist" }
            Item { id: climate_0004_Group_RFTAMonozone; objectName: "climate_0004_Group_RFTAMonozone" }
            Item { id: climate_0005_Group_RFTMonozone; objectName: "climate_0005_Group_RFTMonozone" }
            Item { id: climate_0006_Group_RFMonozone; objectName: "climate_0006_Group_RFMonozone" }
            Item { id: climate_0007_Group_CHMonozone; objectName: "climate_0007_Group_CHMonozone" }
            Item { id: climate_0008_Group_RFTBizone; objectName: "climate_0008_Group_RFTBizone" }

            Loader {
                id: climateLoader
                anchors.fill: parent
                source: statusLineLogic.mGroupClimateSource
                Component.onCompleted: {
                    climateLoader.item.initState("NORMAL");
                }
                Connections {
                    target: climateLoader.item.climate_1113_Button_AccessSettingPopup
                    onSgnCMDValidateSingle: {
                        standByMode.deactivateStandBy()
                    }
                }
            }
            Binding {
                target: climateLoader.item.climate_1003_Label_Z5TempAVG
                property: "prText"
                value: qsTranslate("HMI_2106", climateLoader.item.climate_1003_Label_Z5TempAVG.prText)
            }
            Binding {
                target: climateLoader.item.climate_1006_Label_Z5TempAVD
                property: "prText"
                value: qsTranslate("HMI_2106", climateLoader.item.climate_1006_Label_Z5TempAVD.prText)
            }
        }

        // Sol Yari: B.R.M. Clous de Paris Canli Analog Saat
        Item {
            id: analogBox
            visible: hmiInternalApplicationMain.prInitializationDone
            width: Math.round(parent.height * 0.56)
            height: width
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: -Math.round(parent.width * 0.255)

            Image {
                anchors.fill: parent
                smooth: true
                fillMode: Image.PreserveAspectFit
                source: root.assets + "clock-dial.png"
            }

            Image {
                anchors.fill: parent
                smooth: true
                fillMode: Image.PreserveAspectFit
                source: root.assets + "hand-hour.png"
                rotation: root.hourAngle
            }

            Image {
                anchors.fill: parent
                smooth: true
                fillMode: Image.PreserveAspectFit
                source: root.assets + "hand-min.png"
                rotation: root.minuteAngle
            }

            Image {
                anchors.fill: parent
                smooth: true
                fillMode: Image.PreserveAspectFit
                source: root.assets + "hand-sec.png"
                rotation: root.secondAngle
            }
        }

        // Sag Yari: Zarif Buyuk Fildisi Dijital Saat + Sampanya Altin Gun & Tarih
        Column {
            id: digitalBox
            visible: hmiInternalApplicationMain.prInitializationDone
            spacing: ScreenInfo.dpiPx(10)
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: Math.round(parent.width * 0.255)

            Text {
                id: idTimeText
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: timeHandler.isTimeAvalaible ? 1.0 : 0.0
                color: "#F5F2EB"
                font.pixelSize: Math.round(standByscreen.height * 0.20)
                font.family: Style.ambiance.font_3
                font.weight: Font.Light
                maximumLineCount: 1
                text: timeHandler.currentTime
            }

            Text {
                id: idDayText
                anchors.horizontalCenter: parent.horizontalCenter
                color: "#D8BA7A"
                font.pixelSize: Math.round(standByscreen.height * 0.048)
                font.family: Style.ambiance.font_3
                font.weight: Font.Light
                maximumLineCount: 1
                text: root.formattedDay()
            }

            Text {
                id: idDateText
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: timeHandler.isTimeAvalaible ? 1.0 : 0.0
                color: "#E8E3D8"
                font.pixelSize: Math.round(standByscreen.height * 0.044)
                font.family: Style.ambiance.font_3
                font.weight: Font.Light
                maximumLineCount: 1
                text: timeHandler.currentDate
            }
        }
    }
}
