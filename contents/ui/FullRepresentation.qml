import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: full

    // Data mirrored from main.qml state.
    property real remaining: -1
    property real spent: -1
    property real limit: -1
    property real fraction: -1 // 0..1 of quota left, -1 = unknown
    property string resetAt: ""
    property string scope: ""
    property string window: ""
    property real lastCost: -1
    property int lastTokens: -1
    property string fetchedAt: ""
    property bool loading: false
    property string errorText: ""
    property var samples: []
    property string accentColor: "#808080"
    property real nowMs: Date.now() // real, not int: epoch ms overflows int32

    signal refreshRequested
    signal keyRequested

    implicitWidth: Kirigami.Units.gridUnit * 24
    implicitHeight: Kirigami.Units.gridUnit * 19

    function fmtMoney(v, digits) {
        return v >= 0 ? "$" + v.toFixed(digits === undefined ? 2 : digits) : "--";
    }

    function sampleFraction(s) {
        var lim = (s && Number(s.l) > 0) ? Number(s.l) : limit;
        if (!s || !isFinite(Number(s.r)) || lim <= 0) {
            return 0;
        }
        return Math.max(0, Math.min(1, Number(s.r) / lim));
    }

    function sampleColor(f) {
        return f < 0.20 ? "#d64541" : (f < 0.50 ? "#d99a26" : "#3da35d");
    }

    function resetDate() {
        return resetAt ? new Date(resetAt) : new Date(NaN);
    }

    function countdownText() {
        var d = resetDate();
        if (isNaN(d.getTime())) {
            return "--";
        }
        var diffMs = d.getTime() - nowMs;
        if (diffMs <= 0) {
            return "now";
        }
        // diffMs > 0 here, so floor division / modulo are exact and safe.
        var totalSec = Math.floor(diffMs / 1000);
        var h = Math.floor(totalSec / 3600);
        var m = Math.floor((totalSec % 3600) / 60);
        var s = totalSec % 60;
        return h + "h " + m + "m " + (s < 10 ? "0" : "") + s + "s";
    }

    readonly property var rows: [
        [i18n("Daily limit"), fmtMoney(limit)],
        [i18n("Spent today"), fmtMoney(spent, 4)],
        [i18n("Remaining"), fmtMoney(remaining, 4)],
        [i18n("Scope / window"), (scope || "?") + " / " + (window || "?")],
        [i18n("Resets at"), isNaN(resetDate().getTime()) ? "--" : Qt.formatDateTime(resetDate(), "yyyy-MM-dd HH:mm")],
        [i18n("Reset in"), countdownText()],
        [i18n("Probe ping cost"), lastCost >= 0 ? "$" + lastCost.toFixed(6) : "--"],
        [i18n("Probe ping tokens"), lastTokens >= 0 ? String(lastTokens) : "--"]
    ]

    Timer {
        interval: 1000
        running: full.visible
        repeat: true
        onTriggered: full.nowMs = Date.now()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing * 2
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Text {
                text: fmtMoney(remaining, 4)
                color: Kirigami.Theme.textColor
                font.pixelSize: (Kirigami.Units.fontSize * 2) | 0
                font.bold: true
            }

            Text {
                text: fraction >= 0 ? (fraction * 100).toFixed(2) + "% left" : ""
                color: full.accentColor
                font.pixelSize: ((Kirigami.Units.fontSize * 3) / 2) | 0
                font.bold: true
            }

            Item {
                Layout.fillWidth: true
            }

            Controls.BusyIndicator {
                visible: full.loading
                running: full.loading
                Layout.preferredWidth: Kirigami.Units.gridUnit * 0.75
                Layout.preferredHeight: Kirigami.Units.gridUnit * 0.75
            }
        }

        // Quota bar: visual state at a glance (green / amber / red by accentColor).
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 10
            radius: 5
            color: Qt.alpha(Kirigami.Theme.textColor, 0.15)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * (full.fraction >= 0 ? full.fraction : 0)
                radius: 5
                color: full.accentColor

                Behavior on width {
                    NumberAnimation {
                        duration: 300
                    }
                }
            }
        }

        Repeater {
            model: full.rows

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Text {
                    text: modelData[0]
                    color: Kirigami.Theme.textColor
                    opacity: 0.7
                }

                Item {
                    Layout.fillWidth: true
                }

                Text {
                    text: modelData[1]
                    color: Kirigami.Theme.textColor
                    font.bold: true
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(Kirigami.Theme.textColor, 0.25)
        }

        Text {
            text: i18n("Remaining at each refresh")
            color: Kirigami.Theme.textColor
            opacity: 0.7
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit

            Repeater {
                model: full.samples

                Rectangle {
                    width: 6
                    radius: 2
                    color: full.sampleColor(full.sampleFraction(modelData))
                    opacity: (modelData.x && full.resetAt && modelData.x !== full.resetAt) ? 0.35 : 0.85
                    Layout.alignment: Qt.AlignBottom
                    Layout.preferredHeight: Math.max(3, Kirigami.Units.gridUnit * full.sampleFraction(modelData))
                }
            }

            Text {
                text: i18n("No samples yet — refresh populates")
                color: Kirigami.Theme.textColor
                visible: full.samples.length === 0
                opacity: 0.7
            }
        }

        Text {
            Layout.fillWidth: true
            text: full.errorText
            color: "#d64541"
            wrapMode: Text.Wrap
            visible: text.length > 0
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Button {
                text: full.loading ? i18n("Refreshing...") : i18n("Refresh")
                icon.name: "view-refresh"
                enabled: !full.loading
                onClicked: full.refreshRequested()
            }

            Text {
                text: full.fetchedAt ? i18n("Checked %1", Qt.formatDateTime(new Date(full.fetchedAt), "HH:mm:ss")) : i18n("Not checked yet")
                color: Kirigami.Theme.textColor
                opacity: 0.7
            }

            Item {
                Layout.fillWidth: true
            }

            PlasmaComponents.Button {
                icon.name: "dialog-password"
                text: ""
                enabled: !full.loading
                onClicked: full.keyRequested()
            }
        }
    }
}
