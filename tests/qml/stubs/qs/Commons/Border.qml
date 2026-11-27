pragma Singleton
import QtQuick

QtObject {
  function none() {
    return {
      color: "transparent",
      widths: { top: 0, right: 0, bottom: 0, left: 0 },
      gradient: { colors: [], angle: 0, enabled: false }
    }
  }

  function flat(color, width) {
    var w = Number(width) || 0
    return {
      color: color || "transparent",
      widths: { top: w, right: w, bottom: w, left: w },
      gradient: { colors: [], angle: 0, enabled: false }
    }
  }
}
