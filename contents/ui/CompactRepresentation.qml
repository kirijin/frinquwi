import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

Item {
    id: compact

    // Only the money number lives on the panel. Everything else is popup-only.
    property real remaining: -1
    property real widestAmount: 0

    signal toggled

    // Panel containment sizes applets from Layout.* of the representation
    // (develop.kde.org widget setup/examples), not implicitWidth alone.
    // Width is TextMetrics-fixed on the widest probed amount
    // (max of quota_usd limit and remaining_usd), so panel size
    // never jitters as digit count changes (docs: avoid widget
    // resize on text change). Before the first probe, metrics
    // mirror the placeholder label text; no quota is assumed.
    // Padding: 1x smallSpacing total.
    readonly property real contentWidth: metrics.width + Kirigami.Units.smallSpacing

    implicitWidth: contentWidth
    implicitHeight: Kirigami.Units.gridUnit
    Layout.preferredWidth: contentWidth
    Layout.minimumWidth: contentWidth

    Text {
        id: label
        anchors.centerIn: parent
        text: compact.remaining >= 0 ? "$" + compact.remaining.toFixed(2) : "$--"
        color: Kirigami.Theme.textColor
        font.pixelSize: ((Kirigami.Units.fontSize * 5) / 4) | 0
        font.bold: true
        verticalAlignment: Text.AlignVCenter
    }

    TextMetrics {
        id: metrics
        font: label.font
        text: compact.widestAmount > 0 ? "$" + compact.widestAmount.toFixed(2) : label.text
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: compact.toggled()
    }
}
