import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// FreeInference Quota widget for Quickshell.
// Standalone profile: run with `quickshell -c freeinference-quota`.
// To embed in an existing shell config, instantiate QuotaWidget
// inside your bar layout instead of using shell.qml's PanelWindow.
//
// Data comes from the shared core helper installed at
// ~/.local/share/freeinference-quota/fetch_quota.py:
//   --cached           read state file, no network (startup)
//   (no args)          one manual ping, writes state file
//   --store-clipboard  import API key from clipboard (wl-paste/xclip)

Item {
    id: root

    property var state: null
    property bool loading: false
    property string errorText: ""

    readonly property string helperPath: (Quickshell.env("HOME") || "") + "/.local/share/freeinference-quota/fetch_quota.py"
    readonly property real remaining: state && isFinite(Number(state.remaining_usd)) ? Number(state.remaining_usd) : -1
    readonly property real spent: state && isFinite(Number(state.spent_usd)) ? Number(state.spent_usd) : -1
    readonly property real limit: state && isFinite(Number(state.quota_usd)) ? Number(state.quota_usd) : -1
    readonly property real fraction: (limit > 0 && remaining >= 0) ? Math.min(1, Math.max(0, remaining / limit)) : -1
    readonly property string accentColor: fraction < 0 ? "#808080" : (fraction < 0.20 ? "#d64541" : (fraction < 0.50 ? "#d99a26" : "#3da35d"))
    readonly property var samples: state && state.samples ? state.samples : []
    property real nowMs: Date.now()

    function parse(text) {
        try {
            return JSON.parse(String(text).trim());
        } catch (e) {
            return null;
        }
    }

    function applyData(data) {
        if (!data || !data.ok) {
            errorText = (data && data.error) ? String(data.error) : "Quota fetch failed";
            return;
        }
        state = data;
        errorText = "";
    }

    function handle(text, isStore) {
        loading = false;
        var data = parse(text);
        if (isStore) {
            if (data && data.ok) {
                refresh();
            } else {
                errorText = (data && data.error) ? String(data.error) : "Key import failed";
            }
            return;
        }
        if (data) {
            applyData(data);
        } else {
            errorText = "Quota helper failed";
        }
    }

    function refresh() {
        if (loading) return;
        loading = true;
        errorText = "";
        refreshProc.running = true;
    }

    function storeKey() {
        if (loading) return;
        loading = true;
        errorText = "";
        storeProc.running = true;
    }

    function fmtMoney(v, digits) {
        return v >= 0 ? "$" + v.toFixed(digits === undefined ? 2 : digits) : "--";
    }

    function resetDate() {
        var r = state ? state.reset_at : "";
        return r ? new Date(r) : new Date(NaN);
    }

    function countdownText() {
        var d = resetDate();
        if (isNaN(d.getTime())) return "--";
        var diffMs = d.getTime() - nowMs;
        if (diffMs <= 0) return "now";
        var totalSec = Math.floor(diffMs / 1000);
        var h = Math.floor(totalSec / 3600);
        var m = Math.floor((totalSec % 3600) / 60);
        var s = totalSec % 60;
        return h + "h " + m + "m " + (s < 10 ? "0" : "") + s + "s";
    }

    function sampleFraction(s) {
        var lim = (s && Number(s.l) > 0) ? Number(s.l) : limit;
        if (!s || !isFinite(Number(s.r)) || lim <= 0) return 0;
        return Math.max(0, Math.min(1, Number(s.r) / lim));
    }

    function sampleColor(f) {
        return f < 0.20 ? "#d64541" : (f < 0.50 ? "#d99a26" : "#3da35d");
    }

    readonly property var rows: [
        ["Daily limit", fmtMoney(limit)],
        ["Spent today", fmtMoney(spent, 4)],
        ["Remaining", fmtMoney(remaining, 4)],
        ["Scope / window", ((state && state.scope) || "?") + " / " + ((state && state.window) || "?")],
        ["Resets at", isNaN(resetDate().getTime()) ? "--" : Qt.formatDateTime(resetDate(), "yyyy-MM-dd HH:mm")],
        ["Reset in", countdownText()],
        ["Probe ping cost", state && Number(state.cost_usd) >= 0 ? "$" + Number(state.cost_usd).toFixed(6) : "--"],
        ["Probe ping tokens", state && Number(state.total_tokens) >= 0 ? String(Math.floor(Number(state.total_tokens))) : "--"]
    ]

    Process {
        id: cachedProc
        command: ["python3", root.helperPath, "--cached"]
        stdout: StdioCollector {
            onStreamFinished: root.handle(this.text, false)
        }
    }

    Process {
        id: refreshProc
        command: ["python3", root.helperPath]
        stdout: StdioCollector {
            onStreamFinished: root.handle(this.text, false)
        }
    }

    Process {
        id: storeProc
        command: ["python3", root.helperPath, "--store-clipboard"]
        stdout: StdioCollector {
            onStreamFinished: root.handle(this.text, true)
        }
    }

    Timer {
        interval: 1000
        running: popup.visible
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    Component.onCompleted: cachedProc.running = true

    PanelWindow {
        id: barWindow
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: 36
        color: "transparent"

        Item {
            id: barItem
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: barText.implicitWidth + 24

            Text {
                id: barText
                anchors.centerIn: parent
                text: root.remaining >= 0 ? "$" + root.remaining.toFixed(2) : "$--"
                color: "white"
                font.pixelSize: 14
                font.bold: true
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: popup.visible = !popup.visible
            }
        }

        PopupWindow {
            id: popup
            anchor.item: barItem
            anchor.edges: Edges.Top | Edges.Right
            anchor.gravity: Edges.Bottom | Edges.Left
            grabFocus: true
            visible: false
            implicitWidth: 360
            implicitHeight: 420
            color: "#24242e"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.fmtMoney(root.remaining, 4)
                        color: "white"
                        font.pixelSize: 28
                        font.bold: true
                    }

                    Text {
                        text: root.fraction >= 0 ? (root.fraction * 100).toFixed(2) + "% left" : ""
                        color: root.accentColor
                        font.pixelSize: 16
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: root.loading ? "…" : ""
                        color: "white"
                        font.pixelSize: 16
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 10
                    radius: 5
                    color: "#444454"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * (root.fraction >= 0 ? root.fraction : 0)
                        radius: 5
                        color: root.accentColor
                    }
                }

                Repeater {
                    model: root.rows

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: modelData[0]
                            color: "#b8b8c8"
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: modelData[1]
                            color: "white"
                            font.bold: true
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: "#444454"
                }

                Text {
                    text: "Remaining at each refresh"
                    color: "#b8b8c8"
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36

                    Repeater {
                        model: root.samples

                        Rectangle {
                            width: 6
                            radius: 2
                            color: root.sampleColor(root.sampleFraction(modelData))
                            opacity: (modelData.x && root.state && root.state.reset_at && modelData.x !== root.state.reset_at) ? 0.35 : 0.85
                            Layout.alignment: Qt.AlignBottom
                            Layout.preferredHeight: Math.max(3, 36 * root.sampleFraction(modelData))
                        }
                    }

                    Text {
                        text: "No samples yet — refresh populates"
                        color: "#b8b8c8"
                        visible: root.samples.length === 0
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.errorText
                    color: "#d64541"
                    wrapMode: Text.Wrap
                    visible: text.length > 0
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: refreshLabel.implicitWidth + 24
                        height: 32
                        radius: 6
                        color: "#3a3a4c"
                        opacity: root.loading ? 0.5 : 1.0

                        Text {
                            id: refreshLabel
                            anchors.centerIn: parent
                            text: root.loading ? "Refreshing…" : "Refresh"
                            color: "white"
                            font.bold: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.loading
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refresh()
                        }
                    }

                    Text {
                        text: root.state && root.state.fetched_at ? "Checked " + Qt.formatDateTime(new Date(root.state.fetched_at), "HH:mm:ss") : "Not checked yet"
                        color: "#b8b8c8"
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        width: keyLabel.implicitWidth + 24
                        height: 32
                        radius: 6
                        color: "#3a3a4c"
                        opacity: root.loading ? 0.5 : 1.0

                        Text {
                            id: keyLabel
                            anchors.centerIn: parent
                            text: "Import key"
                            color: "white"
                            font.bold: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.loading
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.storeKey()
                        }
                    }
                }
            }
        }
    }
}
