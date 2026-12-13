import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

Item {
    id: compact

    // Panel tokens built in main.qml: one per ticked provider.
    // Each token: {id, slugText, amountText, widestText, dim}.
    property var tokens: []
    property string numericFont: "monospace"
    property var alarm: []

    signal providerClicked(string pid)

    // Panel containment sizes applets from Layout.* of the representation
    // (develop.kde.org widget setup/examples), not implicitWidth alone.
    // Width is fixed by TextMetrics over each token's widest probed
    // string, so digit-count changes never resize the widget.
    // Padding: 1x smallSpacing total.
    readonly property real contentWidth: tokensRow.implicitWidth + Kirigami.Units.smallSpacing
        + (alarm.length ? Kirigami.Units.smallSpacing * 2 : 0)

    implicitWidth: contentWidth
    implicitHeight: Kirigami.Units.gridUnit
    Layout.preferredWidth: contentWidth
    Layout.minimumWidth: contentWidth

    Row {
        id: tokensRow
        anchors.centerIn: parent
        spacing: Kirigami.Units.largeSpacing

        Repeater {
            model: compact.tokens

            Item {
                id: tokenRow

                readonly property var token: modelData

                implicitWidth: amountMetrics.width
                    + (token.slugText ? slugMetrics.width + tokenRowInner.spacing : 0)
                implicitHeight: amountLabel.implicitHeight

                TextMetrics {
                    id: amountMetrics
                    font: amountLabel.font
                    text: token.widestText || ""
                }

                TextMetrics {
                    id: slugMetrics
                    font: slugLabel.font
                    text: token.slugText || ""
                }

                Row {
                    id: tokenRowInner
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Kirigami.Units.smallSpacing

                    Text {
                        id: slugLabel
                        text: tokenRow.token.slugText || ""
                        visible: (tokenRow.token.slugText || "") !== ""
                        color: Kirigami.Theme.textColor
                        opacity: 0.6
                        font.pixelSize: ((Kirigami.Units.fontSize * 5) / 4) | 0
                        font.bold: true
                        verticalAlignment: Text.AlignVCenter
                    }

                    Text {
                        id: amountLabel
                        text: tokenRow.token.amountText || "$--"
                        color: Kirigami.Theme.textColor
                        opacity: tokenRow.token.dim ? 0.55 : 1.0
                        font.family: compact.numericFont
                        font.pixelSize: ((Kirigami.Units.fontSize * 5) / 4) | 0
                        font.bold: true
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: compact.providerClicked(tokenRow.token.id)
                }
            }
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: Kirigami.Units.smallSpacing
        anchors.verticalCenter: parent.verticalCenter
        width: 6
        height: 6
        radius: 3
        color: Kirigami.Theme.negativeTextColor
        visible: compact.alarm.length > 0
    }
}
