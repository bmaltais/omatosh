// A backdrop for the private test session: the parent compositor has no wallpaper tool, and the look ships no wallpaper.
// Shows the image named by $OMATOSH_WALLPAPER on the background layer.
import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
  PanelWindow {
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    Image {
      anchors.fill: parent
      source: "file://" + Quickshell.env("OMATOSH_WALLPAPER")
      fillMode: Image.PreserveAspectCrop
    }
  }
}
