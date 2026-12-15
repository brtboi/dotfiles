import QtQuick
import "../services"

// The little bar under the current tab. When `center` moves it stretches:
// the leading edge races ahead and the trailing edge catches up, so it
// grows on the way and settles back to `size` wide.
Rectangle {
    id: bar

    property real center: 0          // x of the current tab's middle
    property real size: 14

    property real lx: 0
    property real rx: 0
    property bool ready: false

    x: lx
    width: Math.max(size * 0.5, rx - lx)
    height: 3
    radius: height / 2
    color: Colors.primary

    NumberAnimation { id: leftAnim; target: bar; property: "lx"; easing.type: Easing.OutCubic }
    NumberAnimation { id: rightAnim; target: bar; property: "rx"; easing.type: Easing.OutCubic }

    function move() {
        const l = center - size / 2, r = center + size / 2;
        leftAnim.stop(); rightAnim.stop();
        if (!ready || !visible || l === lx) { lx = l; rx = r; return; }
        const goingRight = l > lx;
        leftAnim.to = l; rightAnim.to = r;
        leftAnim.duration = goingRight ? 300 : 150;
        rightAnim.duration = goingRight ? 150 : 300;
        leftAnim.start(); rightAnim.start();
    }
    onCenterChanged: move()
    onVisibleChanged: if (visible) move()
    Component.onCompleted: { ready = true; move(); }
}
