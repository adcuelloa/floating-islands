import QtQuick

// One modular island card in the Control Center dashboard: a rounded surface
// container with an optional heading and its controls stacked inside. The
// heading also names the group for assistive technology.
Rectangle {
  id: root

  required property var theme
  property string title: ""
  property bool showTitle: false
  property bool frameless: false
  property real cardPadding: Math.round((frameless ? 2 : 11) * theme.m.scale)
  default property alias content: body.data

  readonly property real s: theme.m.scale

  implicitHeight: Math.ceil(cardColumn.implicitHeight + 2 * cardPadding)
  radius: Math.round(16 * s)
  color: frameless ? "transparent" : theme.surface
  border.width: 0

  Accessible.role: Accessible.Grouping
  Accessible.name: root.title

  Column {
    id: cardColumn

    x: root.cardPadding
    y: root.cardPadding
    width: root.width - 2 * root.cardPadding
    spacing: Math.round(8 * root.s)

    Text {
      objectName: "groupTitle"
      visible: root.showTitle && root.title !== ""
      width: parent.width
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.title
      color: root.theme.secondaryText
      font.family: root.theme.textFamily
      font.pixelSize: Math.round(11 * root.theme.fontScale)
      font.weight: Font.DemiBold
      Accessible.role: Accessible.Heading
      Accessible.name: root.title
    }

    Column {
      id: body
      width: parent.width
      spacing: Math.round(8 * root.s)
    }
  }
}
